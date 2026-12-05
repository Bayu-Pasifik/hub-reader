import 'dart:async';
import '../../../core/i18n/strings.dart';

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/platform/webview_bridge.dart';
import '../../../sources/source.dart';
import '../../../state/novel_providers.dart';

/// Membuka situs di WebView agar pengguna bisa melewati verifikasi
/// Cloudflare. Begitu cookie `cf_clearance` muncul dan halaman bukan lagi
/// "Just a moment...", cookie disalin ke penyimpanan sumber lalu layar
/// ditutup dengan hasil `true`.
///
/// Dengan [storagePluginId] (plugin novel `webStorageUtilized`, mis. login
/// RanobeLib) layar tidak menutup sendiri: pengguna login dulu, lalu saat
/// keluar isi `localStorage`/`sessionStorage` disalin ke plugin.
class SourceWebViewScreen extends ConsumerStatefulWidget {
  const SourceWebViewScreen({super.key, required this.url, this.storagePluginId});

  final String url;
  final String? storagePluginId;

  @override
  ConsumerState<SourceWebViewScreen> createState() => _SourceWebViewScreenState();
}

class _SourceWebViewScreenState extends ConsumerState<SourceWebViewScreen> {
  late final WebViewController _controller;
  Timer? _poll;
  int _progress = 0;
  bool _finished = false;
  String? _status;

  Uri get _uri => Uri.parse(widget.url);

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      // UA harus sama dengan Dio; cf_clearance terikat ke User-Agent.
      ..setUserAgent(HttpSource.userAgent)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        onPageFinished: (_) => _check(),
      ))
      ..loadRequest(_uri);
    // Tantangan JS kadang selesai tanpa navigasi baru; cek berkala juga.
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _check());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<bool> _stillChallenged() async {
    try {
      final title = (await _controller.getTitle()) ?? '';
      return isCloudflareChallengeTitle(title);
    } catch (_) {
      return true;
    }
  }

  bool get _keepsStorage => widget.storagePluginId != null;

  Future<void> _check() async {
    if (_finished || _keepsStorage) return;
    final cookies = await WebViewBridge.cookiesFor(_uri);
    if (cookies == null || !cookies.contains('cf_clearance')) {
      _setStatus(tr('Belum ada tanda verifikasi. Bila halaman sudah terbuka normal, ketuk Selesai.'));
      return;
    }
    if (await _stillChallenged()) {
      _setStatus(tr('Verifikasi sedang diproses, tunggu sebentar…'));
      return;
    }
    _setStatus(tr('Verifikasi berhasil terdeteksi.'));
    _complete(cookies, auto: true);
  }

  void _setStatus(String value) {
    if (mounted && !_finished && _status != value) setState(() => _status = value);
  }

  /// Simpan cookie (apa pun isinya) lalu kembali. Dipakai juga oleh tombol
  /// "Selesai" bila deteksi otomatis tidak terpicu.
  Future<void> _complete(String? cookies, {required bool auto}) async {
    if (_finished) return;
    _finished = true;
    _poll?.cancel();
    final value = cookies ?? await WebViewBridge.cookiesFor(_uri);
    HttpSource.cookies.save(_uri, value);
    final copied = await _copyWebStorage();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
        auto
            ? tr('Verifikasi berhasil, memuat ulang…')
            : copied
                ? tr('Sesi situs disimpan, memuat ulang…')
                : tr('Cookie disimpan, memuat ulang…'),
      ),
      duration: const Duration(seconds: 2),
    ));
    Navigator.of(context).pop(true);
  }

  /// Hasil `runJavaScriptReturningResult` di Android berupa JSON dari nilai
  /// JS; string ikut dikutip, jadi di-decode sekali lagi.
  static String? _jsString(Object? result) {
    if (result is! String) return null;
    try {
      final decoded = jsonDecode(result);
      return decoded is String ? decoded : result;
    } on FormatException {
      return result;
    }
  }

  /// Salin storage halaman ke plugin. true bila tersalin.
  Future<bool> _copyWebStorage() async {
    final pluginId = widget.storagePluginId;
    if (pluginId == null) return false;
    final source = ref.read(loadedNovelSourceProvider(pluginId));
    if (source == null) return false;
    try {
      final local = _jsString(await _controller.runJavaScriptReturningResult(
        'JSON.stringify(Object.assign({}, window.localStorage))',
      ));
      final session = _jsString(await _controller.runJavaScriptReturningResult(
        'JSON.stringify(Object.assign({}, window.sessionStorage))',
      ));
      source.saveWebStorage(local: local, session: session);
      return local != null || session != null;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_keepsStorage || _finished,
      onPopInvokedWithResult: (didPop, _) {
        // Tombol kembali pada mode login: simpan sesi dulu.
        if (!didPop) _complete(null, auto: false);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_keepsStorage ? tr('Login / verifikasi situs') : tr('Verifikasi situs')),
              Text(_uri.host, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => _complete(null, auto: false),
              child: Text(tr('Selesai')),
            ),
          ],
        ),
        body: Column(
          children: [
            if (_progress < 100) LinearProgressIndicator(value: _progress / 100),
            Container(
              width: double.infinity,
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                _keepsStorage
                    ? tr('Login di situs bila perlu, lalu ketuk Selesai. Sesi login disalin ke plugin.')
                    : tr(_status ?? tr('Selesaikan verifikasi bila diminta. Layar ini menutup otomatis setelah berhasil.')),
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
            Expanded(child: WebViewWidget(controller: _controller)),
          ],
        ),
      ),
    );
  }
}

/// Judul halaman tantangan Cloudflare. Judulnya mengikuti bahasa browser,
/// jadi beberapa terjemahan umum ikut dikenali.
bool isCloudflareChallengeTitle(String title) {
  final t = title.toLowerCase();
  return const [
    'just a moment',
    'attention required',
    'checking your browser',
    'verifying you are human',
    'un instant',
    'einen moment',
    'un momento',
    'um momento',
    'bir dakika',
    'один момент',
  ].any(t.contains);
}
