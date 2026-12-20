import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hub_reader/core/update/app_update.dart';
import 'package:hub_reader/data/local/backup.dart';
import 'package:hub_reader/state/app_update_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('tag comes from the releases/latest redirect', () {
    expect(AppUpdate.tagFromLocation('https://github.com/Bayu-Pasifik/hub-reader/releases/tag/v1.2.0'), 'v1.2.0');
    expect(AppUpdate.tagFromLocation('/Bayu-Pasifik/hub-reader/releases/tag/v1.2.0/'), 'v1.2.0');
    // Belum ada rilis: GitHub mengalihkan ke daftar rilis.
    expect(AppUpdate.tagFromLocation('https://github.com/Bayu-Pasifik/hub-reader/releases'), isNull);
    expect(AppUpdate.tagFromLocation(null), isNull);
  });

  test('release URLs match the CI asset name', () {
    final r = AppUpdate.releaseFor('v1.2.0');
    expect(r.version, '1.2.0');
    expect(
        r.apk.toString(), 'https://github.com/Bayu-Pasifik/hub-reader/releases/download/v1.2.0/hub-reader-1.2.0.apk');
    expect(r.page.toString(), 'https://github.com/Bayu-Pasifik/hub-reader/releases/tag/v1.2.0');
  });

  test('rilis setelah 1.3.0 memakai APK per ABI, rilis lama tetap universal', () {
    String name(String tag, String? abi) => AppUpdate.releaseFor(tag, abi: abi).apk.pathSegments.last;
    expect(name('v1.3.1', 'arm64-v8a'), 'hub-reader-1.3.1-arm64-v8a.apk');
    expect(name('v1.4.0', 'armeabi-v7a'), 'hub-reader-1.4.0-armeabi-v7a.apk');
    expect(name('v1.3.1', 'x86_64'), 'hub-reader-1.3.1-x86_64.apk');
    expect(name('v1.3.0', 'arm64-v8a'), 'hub-reader-1.3.0.apk'); // rilis universal lama
    expect(name('v1.3.1', null), 'hub-reader-1.3.1.apk'); // ABI tak terbaca
    expect(name('v1.3.1', 'riscv64'), 'hub-reader-1.3.1.apk'); // ABI tanpa APK sendiri
  });

  test('version compare', () {
    expect(AppUpdate.compare('1.0.1', '1.0.0'), greaterThan(0));
    expect(AppUpdate.compare('1.10.0', '1.9.9'), greaterThan(0));
    expect(AppUpdate.compare('v1.2', '1.2.0'), 0);
    expect(AppUpdate.compare('1.0.0+5', '1.0.0'), 0);
    expect(AppUpdate.compare('1.0.0', '2.0.0-beta'), lessThan(0));
  });

  group('auto check', () {
    late SharedPreferences prefs;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });
    final now = DateTime(2026, 11, 13, 12);
    Future<AppRelease?> v(String tag) async => AppUpdate.releaseFor(tag);

    test('offers a newer release once per day', () async {
      var calls = 0;
      Future<AppRelease?> fetch() {
        calls++;
        return v('v1.1.0');
      }

      final first = await UpdatePolicy.autoCheck(prefs, current: '1.0.0', fetch: fetch, now: now);
      expect(first?.version, '1.1.0');
      final again = await UpdatePolicy.autoCheck(
        prefs,
        current: '1.0.0',
        fetch: fetch,
        now: now.add(const Duration(hours: 3)),
      );
      expect(again, isNull);
      expect(calls, 1);
      final nextDay = await UpdatePolicy.autoCheck(
        prefs,
        current: '1.0.0',
        fetch: fetch,
        now: now.add(const Duration(hours: 25)),
      );
      expect(nextDay?.version, '1.1.0');
    });

    test('same or older release is not offered', () async {
      expect(await UpdatePolicy.autoCheck(prefs, current: '1.1.0', fetch: () => v('v1.1.0'), now: now), isNull);
    });

    test('"later" hides that version until a newer one ships', () async {
      await UpdatePolicy.skip(prefs, AppUpdate.releaseFor('v1.1.0'));
      expect(await UpdatePolicy.autoCheck(prefs, current: '1.0.0', fetch: () => v('v1.1.0'), now: now), isNull);
      final later = now.add(const Duration(days: 2));
      expect((await UpdatePolicy.autoCheck(prefs, current: '1.0.0', fetch: () => v('v1.2.0'), now: later))?.version,
          '1.2.0');
    });

    test('network errors are swallowed and retried next launch', () async {
      final r = await UpdatePolicy.autoCheck(
        prefs,
        current: '1.0.0',
        fetch: () => Future.error(Exception('offline')),
        now: now,
      );
      expect(r, isNull);
      expect(prefs.getInt(UpdatePolicy.lastCheckKey), isNull);
    });

    test('update schedule is not part of backups', () async {
      await prefs.setInt(UpdatePolicy.lastCheckKey, 1);
      await prefs.setString(UpdatePolicy.skippedKey, '1.1.0');
      await prefs.setBool('app.check_updates.v1', false);
      final backup = await AppBackup.create(prefs, includeSecrets: false);
      final keys = backup.toString();
      expect(keys, isNot(contains(UpdatePolicy.lastCheckKey)));
      expect(keys, isNot(contains(UpdatePolicy.skippedKey)));
      expect(keys, contains('app.check_updates.v1'));
    });
  });

  group('unduhan pembaruan', () {
    test('checksum URL berdampingan dengan APK', () {
      final r = AppUpdate.releaseFor('v3.7.0', abi: 'arm64-v8a');
      expect(r.checksum.toString(), '${r.apk}.sha256');
    });

    test('parseChecksum membaca format sha256sum', () {
      const h = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
      expect(AppUpdate.parseChecksum('$h  hub-reader-3.7.0-arm64-v8a.apk\n'), h);
      expect(AppUpdate.parseChecksum(h.toUpperCase()), h);
      expect(AppUpdate.parseChecksum('<html>404</html>'), isNull);
    });

    test('sha256Of cocok dengan nilai standar', () async {
      final dir = await Directory.systemTemp.createTemp('upd');
      addTearDown(() => dir.delete(recursive: true));
      final f = File('${dir.path}/a.bin')..writeAsBytesSync('abc'.codeUnits);
      expect(await AppUpdate.sha256Of(f), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    });

    test('download menolak berkas yang hash-nya tidak cocok', () async {
      final dir = await Directory.systemTemp.createTemp('upd');
      addTearDown(() => dir.delete(recursive: true));
      final release = AppUpdate.releaseFor('v3.7.0', abi: 'arm64-v8a');
      final dio = Dio()
        ..httpClientAdapter = _FakeAdapter({
          release.checksum.toString(): '${'0' * 64}  x.apk',
          release.apk.toString(): 'abc',
        });
      await expectLater(AppUpdate.download(release, dio: dio, dir: dir), throwsA(isA<UpdateException>()));
      expect(dir.listSync(), isEmpty);
    });

    test('download dibatalkan bila hash gagal diambil atau isinya bukan hash', () async {
      final dir = await Directory.systemTemp.createTemp('upd');
      addTearDown(() => dir.delete(recursive: true));
      final release = AppUpdate.releaseFor('v3.7.0', abi: 'arm64-v8a');
      final portal = Dio()
        ..httpClientAdapter = _FakeAdapter({release.checksum.toString(): '<html>login</html>', release.apk.toString(): 'abc'});
      await expectLater(AppUpdate.download(release, dio: portal, dir: dir), throwsA(isA<UpdateException>()));
      final offline = Dio()
        ..interceptors.add(InterceptorsWrapper(
          onRequest: (options, handler) => handler.reject(DioException.connectionError(requestOptions: options, reason: 'putus')),
        ));
      await expectLater(AppUpdate.download(release, dio: offline, dir: dir), throwsA(isA<DioException>()));
      expect(dir.listSync(), isEmpty);
    });

    test('download berhasil bila hash cocok dan tetap jalan tanpa berkas hash', () async {
      final dir = await Directory.systemTemp.createTemp('upd');
      addTearDown(() => dir.delete(recursive: true));
      final release = AppUpdate.releaseFor('v3.7.0', abi: 'arm64-v8a');
      const good = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
      final ok = Dio()
        ..httpClientAdapter = _FakeAdapter({release.checksum.toString(): '$good  x', release.apk.toString(): 'abc'});
      expect((await AppUpdate.download(release, dio: ok, dir: dir)).existsSync(), isTrue);
      final noHash = Dio()..httpClientAdapter = _FakeAdapter({release.apk.toString(): 'abc'});
      expect((await AppUpdate.download(release, dio: noHash, dir: dir)).existsSync(), isTrue);
    });
  });
}

/// Adapter Dio palsu: URL tak dikenal dijawab 404.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.bodies);
  final Map<String, String> bodies;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final body = bodies[options.uri.toString()];
    if (body == null) return ResponseBody.fromString('nf', 404);
    return ResponseBody.fromString(body, 200, headers: {
      Headers.contentLengthHeader: ['${body.length}'],
    });
  }

  @override
  void close({bool force = false}) {}
}
