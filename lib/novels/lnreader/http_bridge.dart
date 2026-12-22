import 'dart:convert';
import 'dart:typed_data';

import 'package:charset/charset.dart';
import 'package:dio/dio.dart';

/// Request `fetch()` dari plugin. Data polos supaya bisa dikirim antar isolate.
class LnHttpRequest {
  const LnHttpRequest({
    required this.id,
    required this.url,
    required this.method,
    required this.headers,
    required this.bodyType,
    this.bodyText,
    this.bodyFields = const [],
    this.followRedirects = true,
  });

  final int id;
  final String url;
  final String method;
  final Map<String, String> headers;

  /// `none` | `text` | `base64` | `multipart`
  final String bodyType;
  final String? bodyText;
  final List<List<String>> bodyFields;
  final bool followRedirects;

  factory LnHttpRequest.fromJs(Map<String, Object?> json) {
    final body = (json['body'] as Map?) ?? const {'type': 'none'};
    return LnHttpRequest(
      id: json['id'] as int,
      url: json['url'] as String,
      method: (json['method'] as String?) ?? 'GET',
      headers: {for (final e in ((json['headers'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'},
      bodyType: (body['type'] as String?) ?? 'none',
      bodyText: body['value'] as String?,
      bodyFields: [
        for (final f in (body['fields'] as List?) ?? const []) ['${(f as List)[0]}', '${f[1]}'],
      ],
      followRedirects: json['redirect'] != 'manual',
    );
  }
}

class LnHttpResponse {
  const LnHttpResponse({
    required this.status,
    required this.statusText,
    required this.url,
    required this.redirected,
    required this.headers,
    required this.bytes,
  });

  final int status;
  final String statusText;
  final String url;
  final bool redirected;
  final Map<String, String> headers;
  final Uint8List bytes;

  String? get charset {
    final m = RegExp(r'charset=([^;\s]+)', caseSensitive: false).firstMatch(headers['content-type'] ?? '');
    return m?.group(1)?.replaceAll('"', '').toLowerCase();
  }

  Map<String, Object?> metaJson() => {
        'status': status,
        'statusText': statusText,
        'url': url,
        'redirected': redirected,
        'headers': headers,
      };
}

/// Error jaringan (bukan status HTTP): diteruskan ke JS sebagai `TypeError`.
class LnNetworkException implements Exception {
  const LnNetworkException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Pelaksana `fetch()` plugin dengan Dio, berbagi User-Agent & cookie dengan
/// sumber komik (cookie cf_clearance dari WebView ikut terkirim).
class LnFetcher {
  LnFetcher({
    required this.userAgent,
    this.cookieHeaderFor,
    this.onSetCookie,
    Dio? dio,
  }) : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 40),
              responseType: ResponseType.bytes,
              validateStatus: (_) => true,
            ));

  final Dio _dio;
  final String Function() userAgent;
  final String? Function(Uri url)? cookieHeaderFor;

  /// Dipanggil dengan pasangan `a=b; c=d` dari header `Set-Cookie`.
  final void Function(Uri url, String cookies)? onSetCookie;

  final _cancel = <int, CancelToken>{};

  static const _droppedHeaders = {'connection', 'accept-encoding', 'host', 'content-length'};

  static const _redirectStatuses = {301, 302, 303, 307, 308};
  static const _maxRedirects = 8;

  void abort(int id) => _cancel.remove(id)?.cancel();

  /// [headers] ditambah cookie tersimpan untuk [url].
  Map<String, Object> _withCookies(Map<String, Object> headers, Uri url) {
    final stored = cookieHeaderFor?.call(url);
    if (stored == null) return {...headers};
    final own = headers.entries.where((e) => e.key.toLowerCase() == 'cookie').map((e) => e.value).firstOrNull;
    return {
      for (final e in headers.entries)
        if (e.key.toLowerCase() != 'cookie') e.key: e.value,
      'Cookie': own == null ? stored : '$stored; $own',
    };
  }

  Future<LnHttpResponse> fetch(LnHttpRequest req) async {
    final token = CancelToken();
    _cancel[req.id] = token;
    try {
      final uri = Uri.parse(req.url);
      final headers = <String, Object>{
        for (final e in req.headers.entries)
          if (!_droppedHeaders.contains(e.key.toLowerCase())) e.key: e.value,
      };
      if (!headers.keys.any((k) => k.toLowerCase() == 'user-agent')) headers['User-Agent'] = userAgent();
      Object? data;
      switch (req.bodyType) {
        case 'text':
          data = req.bodyText;
        case 'base64':
          data = base64Decode(req.bodyText ?? '');
        case 'multipart':
          headers.removeWhere((k, _) => k.toLowerCase() == 'content-type');
          data = FormData()..fields.addAll([for (final f in req.bodyFields) MapEntry(f[0], f[1])]);
      }

      // Redirect diikuti sendiri: kalau diserahkan ke HttpClient, Set-Cookie di
      // respons 3xx hilang. Sesi login (mis. magic link WTR-LAB) dikirim di sana.
      var url = uri;
      var method = req.method.toUpperCase();
      var hops = 0;
      late Response<List<int>> response;
      while (true) {
        response = await _dio.requestUri<List<int>>(
          url,
          data: data,
          cancelToken: token,
          options: Options(
            method: method,
            headers: _withCookies(headers, url),
            followRedirects: false,
            responseType: ResponseType.bytes,
            validateStatus: (_) => true,
          ),
        );
        final setCookie = response.headers['set-cookie'];
        if (setCookie != null && setCookie.isNotEmpty) {
          onSetCookie?.call(url, setCookie.map((c) => c.split(';').first).join('; '));
        }
        final status = response.statusCode ?? 0;
        final location = response.headers.value('location');
        if (!req.followRedirects || !_redirectStatuses.contains(status) || location == null) break;
        if (++hops > _maxRedirects) throw const LnNetworkException('Network request failed: too many redirects');
        final next = url.resolve(location);
        // Sama seperti fetch browser: 303, dan POST pada 301/302, jadi GET tanpa body.
        if ((status == 303 && method != 'HEAD') || (status < 303 && method == 'POST')) {
          method = 'GET';
          data = null;
          headers.removeWhere((k, _) => k.toLowerCase() == 'content-type');
        } else if (data is FormData) {
          data = data.clone();
        }
        // Kredensial milik plugin tidak boleh ikut ke host lain.
        if (next.host != url.host) {
          headers.removeWhere((k, _) => const {'cookie', 'authorization'}.contains(k.toLowerCase()));
        }
        url = next;
      }
      return LnHttpResponse(
        status: response.statusCode ?? 0,
        statusText: response.statusMessage ?? '',
        url: url.toString(),
        redirected: hops > 0,
        headers: {for (final e in response.headers.map.entries) e.key: e.value.join(', ')},
        bytes: exposeWtrLabKey(url, Uint8List.fromList(response.data ?? const [])),
      );
    } on DioException catch (e) {
      throw LnNetworkException(switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.sendTimeout =>
          'Network request timed out',
        DioExceptionType.cancel => 'Aborted',
        _ => 'Network request failed: ${e.error ?? e.message}',
      });
    } finally {
      _cancel.remove(req.id);
    }
  }
}

final _wtrLabKey = RegExp(r'\.encode\("([A-Za-z0-9]{32,})"\.slice\(0,32\)\)');

/// Plugin WTR-LAB mencari kunci AES di script situs lewat penanda
/// `TextEncoder().encode("`, sedangkan situsnya kini menulis
/// `x.encode("<kunci>".slice(0,32))`. Penanda lama ditambahkan sebagai komentar
/// supaya plugin upstream tetap menemukannya. Hapus bila plugin sudah diperbarui.
Uint8List exposeWtrLabKey(Uri url, Uint8List bytes) {
  if (url.host != 'wtr-lab.com' || !url.path.endsWith('.js')) return bytes;
  final key = _wtrLabKey.firstMatch(latin1.decode(bytes))?.group(1);
  if (key == null) return bytes;
  return Uint8List.fromList([...bytes, ...latin1.encode('\n//TextEncoder().encode("${key.substring(0, 32)}")')]);
}

const _brokenCharsets = {'euc-kr', 'euckr', 'ks_c_5601-1987', 'cp949', 'windows-949'};

/// Decode body sesuai charset; tidak dikenal → UTF-8 toleran.
///
/// Selain bawaan `dart:convert` (Latin-1, ASCII), paket `charset` menangani
/// GBK/GB2312/GB18030, Shift_JIS, EUC-JP, dan windows-125x. EUC-KR sengaja
/// tidak: decoder paket itu salah (한국 → ꁐ蝡), jadi tetap UTF-8 toleran.
String decodeBody(List<int> bytes, String? charset) {
  final c = charset?.trim().replaceAll(RegExp('["\']'), '').toLowerCase();
  if (c == null || c.isEmpty || c == 'utf-8' || c == 'utf8' || _brokenCharsets.contains(c)) {
    return utf8.decode(bytes, allowMalformed: true);
  }
  final encoding = Charset.getByName(c) is GbkCodec ? const GbkCodec(allowMalformed: true) : Charset.getByName(c);
  if (encoding == null || encoding == utf8) return utf8.decode(bytes, allowMalformed: true);
  try {
    return encoding.decode(bytes);
  } catch (_) {
    return utf8.decode(bytes, allowMalformed: true);
  }
}
