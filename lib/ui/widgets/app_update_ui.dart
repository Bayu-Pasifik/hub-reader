import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/i18n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/update/app_update.dart';
import '../../state/app_update_provider.dart';
import '../../state/core_providers.dart';

/// Dialog "versi baru tersedia". [onLater] dipanggil bila pengguna menunda.
/// "Perbarui sekarang" mengunduh APK di aplikasi, memeriksa hash, lalu
/// membuka pemasang sistem; browser tetap tersedia sebagai cadangan.
Future<void> showUpdateDialog(
  BuildContext context,
  AppRelease release, {
  String? current,
  VoidCallback? onLater,
}) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UpdateDialog(release: release, current: current, onLater: onLater, host: context),
    );

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.release, required this.current, required this.onLater, required this.host});

  final AppRelease release;
  final String? current;
  final VoidCallback? onLater;
  final BuildContext host;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  final _cancel = CancelToken();
  bool _busy = false;
  double? _progress;
  String? _error;

  @override
  void dispose() {
    _cancel.cancel();
    super.dispose();
  }

  String _installMessage(String code) => switch (code) {
        'signature' => tr('Tanda tangan APK berbeda dari aplikasi terpasang. Hapus aplikasi lalu pasang ulang (cadangkan dulu).'),
        'older' => tr('APK ini tidak lebih baru dari versi terpasang.'),
        'invalid' => tr('Berkas APK tidak valid.'),
        _ => tr('Gagal membuka pemasang. Coba lewat browser.'),
      };

  Future<void> _update() async {
    setState(() {
      _busy = true;
      _error = null;
      _progress = null;
    });
    try {
      final file = await AppUpdate.download(
        widget.release,
        cancel: _cancel,
        onProgress: (got, total) {
          if (mounted && total > 0) setState(() => _progress = got / total);
        },
      );
      if (!mounted) return;
      final result = await AppUpdate.install(file);
      if (!mounted) return;
      if (result == 'ok') {
        Navigator.pop(context);
        return;
      }
      setState(() {
        _busy = false;
        _error = result == 'permission'
            ? tr('Izinkan Hub Reader memasang aplikasi di pengaturan yang terbuka, lalu ketuk Perbarui lagi.')
            : _installMessage(result);
      });
    } on DioException catch (e) {
      if (!mounted || CancelToken.isCancel(e)) return;
      setState(() {
        _busy = false;
        _error = tr('Gagal mengunduh. Periksa koneksi internet atau pakai browser.');
      });
    } on UpdateException {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = tr('Berkas unduhan rusak (hash tidak cocok). Coba lagi.');
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = tr('Gagal mengunduh. Periksa koneksi internet atau pakai browser.');
      });
    }
  }

  Future<void> _browser(Uri url) async {
    Navigator.pop(context);
    final ok = await AppUpdate.open(url);
    if (!ok && widget.host.mounted) {
      ScaffoldMessenger.of(widget.host)
          .showSnackBar(SnackBar(content: Text(tr('Tidak ada browser untuk membuka tautan'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      icon: const Icon(Icons.system_update_outlined),
      title: Text(trp('Versi {v} tersedia', {'v': widget.release.version})),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text([
            if (widget.current != null) trp('Terpasang: {v}.', {'v': widget.current}),
            tr('Diunduh dan dipasang di atas versi lama (data tetap ada).'),
          ].join('\n')),
          if (_busy) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(value: _progress),
            const SizedBox(height: 6),
            Text(
              _progress == null ? tr('Mengunduh…') : trp('Mengunduh… {p}%', {'p': (_progress! * 100).round()}),
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            if (!_busy) widget.onLater?.call();
          },
          child: Text(_busy ? tr('Batal') : tr('Nanti')),
        ),
        if (!_busy) ...[
          TextButton(onPressed: () => _browser(widget.release.page), child: Text(tr('Catatan rilis'))),
          if (_error != null)
            TextButton(onPressed: () => _browser(widget.release.apk), child: Text(tr('Buka di browser'))),
          FilledButton(onPressed: _update, child: Text(tr('Perbarui sekarang'))),
        ],
      ],
    );
  }
}

/// Cek manual dari Pengaturan; hasilnya selalu ditampilkan.
Future<void> checkForUpdatesNow(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  say(tr('Memeriksa pembaruan…'));
  final current = await ref.read(appVersionProvider.future);
  final AppRelease? release;
  try {
    release = await AppUpdate.latest();
  } on Object {
    say(tr('Gagal memeriksa pembaruan. Periksa koneksi internet.'));
    return;
  }
  await ref.read(sharedPreferencesProvider).setInt(UpdatePolicy.lastCheckKey, DateTime.now().millisecondsSinceEpoch);
  if (!context.mounted) return;
  messenger.hideCurrentSnackBar();
  if (release == null) {
    say(tr('Belum ada rilis di GitHub.'));
  } else if (current != null && AppUpdate.compare(release.version, current) <= 0) {
    say(trp('Sudah versi terbaru ({current}).', {'current': current}));
  } else {
    await showUpdateDialog(context, release, current: current);
  }
}

/// Cek otomatis saat aplikasi dibuka (maks. sekali sehari).
Future<void> autoCheckForUpdates(BuildContext? Function() contextOf, WidgetRef ref) async {
  if (!ref.read(checkUpdatesProvider)) return;
  final prefs = ref.read(sharedPreferencesProvider);
  final current = await ref.read(appVersionProvider.future);
  final release = await UpdatePolicy.autoCheck(prefs, current: current, fetch: AppUpdate.latest);
  if (release == null) return;
  final context = contextOf();
  if (context == null || !context.mounted) return;
  await showUpdateDialog(
    context,
    release,
    current: current,
    onLater: () => UpdatePolicy.skip(prefs, release),
  );
}
