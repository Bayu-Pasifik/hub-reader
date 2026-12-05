import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../core/i18n/strings.dart';

/// Isi widget layar utama "Lanjut baca" (lihat ContinueWidgetProvider.kt).
abstract final class HomeWidgetSync {
  static const _androidName = 'ContinueWidgetProvider';

  /// Perbarui widget dengan bacaan terakhir; [link] adalah tautan hubreader://
  /// ke bab itu. Semua null = kosongkan (mis. riwayat dihapus).
  static Future<void> update({String? title, String? subtitle, String? link}) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _saveLabels();
      await HomeWidget.saveWidgetData<String>('continue_title', title);
      await HomeWidget.saveWidgetData<String>('continue_subtitle', subtitle);
      await HomeWidget.saveWidgetData<String>('continue_link', link);
      await HomeWidget.updateWidget(androidName: _androidName);
    } on Object {
      // widget opsional
    }
  }

  /// Teks tetap widget mengikuti bahasa aplikasi (bukan bahasa sistem).
  static const _updatesName = 'UpdatesWidgetProvider';

  /// Widget "Pembaruan": [count] bab baru yang belum dilihat (0 = kosong).
  static Future<void> updateUpdates(int count) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await HomeWidget.saveWidgetData<String>('updates_label', tr('PEMBARUAN'));
      await HomeWidget.saveWidgetData<String>(
        'updates_title',
        count > 0 ? trp('{n} bab baru', {'n': count}) : tr('Belum ada bab baru'),
      );
      await HomeWidget.saveWidgetData<String>('updates_subtitle', tr('Ketuk untuk membuka Pembaruan'));
      await HomeWidget.updateWidget(androidName: _updatesName);
    } on Object {
      // widget opsional
    }
  }

  static Future<void> _saveLabels() async {
    await HomeWidget.saveWidgetData<String>('widget_label', tr('LANJUT BACA'));
    await HomeWidget.saveWidgetData<String>('widget_empty_title', tr('Belum ada bacaan'));
    await HomeWidget.saveWidgetData<String>('widget_empty_subtitle', tr('Buka Hub Reader untuk mulai'));
  }

  /// Perbarui hanya teks tetap (mis. setelah bahasa berganti).
  static Future<void> refreshLabels() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _saveLabels();
      await HomeWidget.updateWidget(androidName: _androidName);
    } on Object {
      // widget opsional
    }
  }
}
