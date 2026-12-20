import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pointycastle/export.dart' show SHA256Digest;

/// Rilis terbaru di GitHub.
class AppRelease {
  const AppRelease({required this.version, required this.tag, required this.page, required this.apk});

  /// Versi tanpa awalan "v", mis. "1.2.0".
  final String version;
  final String tag;
  final Uri page;

  /// APK yang dilampirkan CI untuk ABI perangkat ini (`hub-reader-<versi>-<abi>.apk`),
  /// atau APK universal (`hub-reader-<versi>.apk`) untuk rilis lama.
  final Uri apk;

  /// Berkas hash SHA-256 di samping APK (`<apk>.sha256`).
  Uri get checksum => apk.replace(path: '${apk.path}.sha256');
}

/// Unduhan pembaruan gagal diverifikasi (mis. `checksum`).
class UpdateException implements Exception {
  const UpdateException(this.code);
  final String code;
  @override
  String toString() => 'UpdateException($code)';
}

/// Cek pembaruan dari GitHub Releases.
///
/// Tidak memakai REST API (batas 60 request/jam per IP, sering habis di
/// jaringan bersama). `releases/latest` di github.com dialihkan ke
/// `releases/tag/<tag>`; tag dibaca dari header Location.
abstract final class AppUpdate {
  static const repo = 'Bayu-Pasifik/hub-reader';
  static const _channel = MethodChannel('hub_reader/links');

  static final _tagPath = RegExp(r'/releases/tag/([^/?#]+)/?$');

  /// Tag dari header Location; null bila belum ada rilis (dialihkan ke
  /// daftar rilis).
  static String? tagFromLocation(String? location) {
    if (location == null) return null;
    final match = _tagPath.firstMatch(Uri.tryParse(location)?.path ?? '');
    return match == null ? null : Uri.decodeComponent(match.group(1)!);
  }

  /// Rilis sampai versi ini hanya punya satu APK universal
  /// (`hub-reader-<versi>.apk`); rilis sesudahnya dipecah per ABI.
  static const lastUniversalVersion = '1.3.0';

  /// ABI yang punya APK sendiri di rilis (nama berkas: `hub-reader-<versi>-<abi>.apk`).
  static const splitAbis = {'arm64-v8a', 'armeabi-v7a', 'x86_64'};

  static AppRelease releaseFor(String tag, {String? abi}) {
    final version = tag.startsWith(RegExp('[vV]')) ? tag.substring(1) : tag;
    final split = abi != null && splitAbis.contains(abi) && compare(version, lastUniversalVersion) > 0;
    return AppRelease(
      version: version,
      tag: tag,
      page: Uri.parse('https://github.com/$repo/releases/tag/${Uri.encodeComponent(tag)}'),
      apk: Uri.parse(
        'https://github.com/$repo/releases/download/${Uri.encodeComponent(tag)}/'
        '${split ? 'hub-reader-$version-$abi.apk' : 'hub-reader-$version.apk'}',
      ),
    );
  }

  /// ABI utama perangkat (mis. `arm64-v8a`), atau null bila tidak terbaca.
  static Future<String?> deviceAbi() async {
    try {
      return await _channel.invokeMethod<String>('abi');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Bandingkan versi "1.2.3" (bagian build "+4" dan pra-rilis "-beta"
  /// diabaikan). Negatif bila [a] lebih lama.
  static int compare(String a, String b) {
    List<int> parts(String v) => v
        .replaceFirst(RegExp('^[vV]'), '')
        .split(RegExp('[+-]'))
        .first
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList();
    final x = parts(a), y = parts(b);
    for (var i = 0; i < (x.length > y.length ? x.length : y.length); i++) {
      final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
      if (d != 0) return d;
    }
    return 0;
  }

  /// Rilis terbaru, atau null bila repo belum punya rilis.
  static Future<AppRelease?> latest({Dio? dio}) async {
    final client = dio ??
        Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
        ));
    final res = await client.get<void>(
      'https://github.com/$repo/releases/latest',
      options: Options(
        followRedirects: false,
        validateStatus: (s) => s != null && s < 400,
        responseType: ResponseType.stream,
      ),
    );
    final tag = tagFromLocation(res.headers.value('location'));
    return tag == null ? null : releaseFor(tag, abi: await deviceAbi());
  }

  /// versionName dari Android (sama dengan `version:` di pubspec).
  static Future<String?> currentVersion() async {
    try {
      return await _channel.invokeMethod<String>('appVersion');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }


  /// Folder unduhan APK pembaruan: `<cache>/updates` (dipetakan FileProvider di Android).
  static Future<Directory> updatesDir() async {
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}updates');
    await dir.create(recursive: true);
    return dir;
  }

  /// Hapus APK pembaruan lama supaya cache tidak menumpuk.
  static Future<void> cleanup() async {
    try {
      final dir = await updatesDir();
      await for (final e in dir.list()) {
        if (e is File) await e.delete();
      }
    } on Object {
      // Tidak kritis.
    }
  }

  /// SHA-256 berkas (heksa huruf kecil), dibaca bertahap.
  static Future<String> sha256Of(File file) async {
    final digest = SHA256Digest();
    await for (final chunk in file.openRead()) {
      digest.update(Uint8List.fromList(chunk), 0, chunk.length);
    }
    final out = Uint8List(digest.digestSize);
    digest.doFinal(out, 0);
    return out.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Hash dari berkas `.sha256` (`<hash>  <nama>`), atau null bila tidak valid.
  static String? parseChecksum(String text) {
    final m = RegExp(r'\b([0-9a-fA-F]{64})\b').firstMatch(text);
    return m?.group(1)?.toLowerCase();
  }

  /// Unduh APK rilis ke folder cache dan cocokkan SHA-256 (bila rilis
  /// menyertakan berkas `.sha256`; rilis lama tidak punya (404), jadi dilewati).
  /// Kegagalan lain saat mengambil hash membatalkan unduhan ([DioException]).
  /// Melempar [UpdateException] bila berkas rusak atau isi hash tidak valid.
  static Future<File> download(
    AppRelease release, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancel,
    Dio? dio,
    Directory? dir,
  }) async {
    final client = dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 15)));
    final folder = dir ?? await updatesDir();
    final file = File('${folder.path}${Platform.pathSeparator}${release.apk.pathSegments.last}');
    String? expected;
    try {
      final res = await client.getUri<String>(
        release.checksum,
        options: Options(responseType: ResponseType.plain, receiveTimeout: const Duration(seconds: 10)),
      );
      expected = parseChecksum(res.data ?? '');
      // Balasan tanpa hash (mis. halaman login Wi-Fi) bukan berarti "tanpa hash".
      if (expected == null) throw const UpdateException('checksum');
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) rethrow;
      expected = null; // Rilis lama: tidak ada berkas hash.
    }
    await client.downloadUri(
      release.apk,
      file.path,
      cancelToken: cancel,
      onReceiveProgress: onProgress,
      options: Options(receiveTimeout: const Duration(minutes: 5)),
    );
    if (expected != null && await sha256Of(file) != expected) {
      await file.delete();
      throw const UpdateException('checksum');
    }
    return file;
  }

  /// Serahkan APK ke pemasang sistem. Hasil: `ok`, `permission` (izin
  /// "pasang aplikasi tak dikenal" belum ada), `signature` (tanda tangan beda),
  /// `older`, `invalid`, atau `error`.
  static Future<String> install(File file) async {
    try {
      return await _channel.invokeMethod<String>('installApk', file.path) ?? 'error';
    } on MissingPluginException {
      return 'error';
    } on PlatformException {
      return 'error';
    }
  }

  /// Buka URL https di browser. false bila tidak ada aplikasi yang bisa.
  static Future<bool> open(Uri url) async {
    try {
      return await _channel.invokeMethod<bool>('openUrl', url.toString()) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
