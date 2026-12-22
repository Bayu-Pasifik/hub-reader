import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hub_reader/novels/lnreader/http_bridge.dart';
import 'package:hub_reader/sources/cookie_store.dart';

void main() {
  test('Set-Cookie di respons redirect tersimpan dan ikut ke hop berikutnya', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) {
      final response = request.response;
      if (request.uri.path == '/verify') {
        response
          ..statusCode = HttpStatus.found
          ..headers.add('set-cookie', 'session=abc; Path=/; HttpOnly')
          ..headers.set('location', '/home');
      } else {
        response.write('${request.method} ${request.headers.value('cookie')}');
      }
      response.close();
    });

    final jar = SourceCookieStore();
    final fetcher = LnFetcher(userAgent: () => 'test', cookieHeaderFor: jar.cookieHeaderFor, onSetCookie: jar.save);
    final base = 'http://127.0.0.1:${server.port}';

    final res = await fetcher.fetch(LnHttpRequest.fromJs({'id': 1, 'url': '$base/verify', 'method': 'POST'}));

    expect(String.fromCharCodes(res.bytes), 'GET session=abc');
    expect(res.url, '$base/home');
    expect(res.redirected, isTrue);
    expect(jar.cookieHeaderFor(Uri.parse(base)), 'session=abc');
  });

  test('kunci WTR-LAB bentuk baru diberi penanda yang dikenali plugin', () {
    const key = 'abcdefghijklmnopqrstuvwxyz012345';
    final script = latin1.encode('let e=D.encode("${key}extra".slice(0,32));');
    final patched = latin1.decode(exposeWtrLabKey(Uri.parse('https://wtr-lab.com/_next/a.js'), script));

    // Cara plugin mengambil kunci.
    final i = patched.indexOf('TextEncoder().encode("');
    expect(patched.substring(i + 22, i + 54), key);
    expect(exposeWtrLabKey(Uri.parse('https://example.com/a.js'), script), script);
  });
}
