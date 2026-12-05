import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hub_reader/state/app_settings_provider.dart';
import 'package:hub_reader/state/core_providers.dart';
import 'package:hub_reader/ui/theme/neo_brutal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const transitions = PageTransitionsTheme();

  test('tema e-ink hitam-putih tanpa warna aksen dan tanpa riak', () {
    final t = NeoBrutal.build(accent: Colors.pink, brightness: Brightness.light, transitions: transitions, eink: true);
    expect(t.colorScheme.primary, Colors.black);
    expect(t.colorScheme.secondary, Colors.black);
    expect(t.colorScheme.tertiary, Colors.black);
    expect(t.scaffoldBackgroundColor, Colors.white);
    expect(t.splashFactory, NoSplash.splashFactory);

    final normal = NeoBrutal.build(accent: Colors.pink, brightness: Brightness.light, transitions: transitions);
    expect(normal.colorScheme.primary, isNot(Colors.black));
    expect(normal.splashFactory, isNot(NoSplash.splashFactory));
  });

  test('pengaturan e-ink disimpan dan dibaca ulang', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
    addTearDown(c.dispose);
    expect(c.read(appSettingsProvider).eink, isFalse);
    await c.read(appSettingsProvider.notifier).update((s) => s.copyWith(eink: true));
    expect(prefs.getBool('app.eink.v1'), isTrue);

    final c2 = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
    addTearDown(c2.dispose);
    expect(c2.read(appSettingsProvider).eink, isTrue);
  });
}
