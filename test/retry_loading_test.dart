import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Retry dari layar error harus menampilkan loading, bukan tetap di layar error
/// sampai request selesai (keluhan: aplikasi terlihat freeze setelah tekan Coba lagi).
void main() {
  test('invalidate dari state error: when() default tetap error, dengan skipLoadingOnRefresh: !hasError jadi loading', () async {
    final gate = Completer<int>();
    var fail = true;
    final provider = FutureProvider<int>((ref) async {
      if (fail) throw StateError('gagal');
      return gate.future;
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await expectLater(container.read(provider.future), throwsStateError);
    expect(container.read(provider).hasError, isTrue);

    fail = false;
    container.invalidate(provider);
    final state = container.read(provider);

    String render(bool fixed) => state.when(
          skipLoadingOnRefresh: fixed ? !state.hasError : true,
          loading: () => 'loading',
          error: (_, __) => 'error',
          data: (_) => 'data',
        );

    expect(render(false), 'error', reason: 'perilaku lama: layar error bertahan selagi memuat ulang');
    expect(render(true), 'loading', reason: 'perilaku baru: loading ditampilkan');

    gate.complete(1);
    await container.read(provider.future);
    expect(container.read(provider).when(loading: () => 'loading', error: (_, __) => 'error', data: (_) => 'data'), 'data');
  });

  test('refresh saat sudah ada data tetap menampilkan data (pull-to-refresh tidak berkedip)', () async {
    final gate = Completer<int>();
    var first = true;
    final provider = FutureProvider<int>((ref) async {
      if (first) return 1;
      return gate.future;
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(provider.future);

    first = false;
    container.invalidate(provider);
    final state = container.read(provider);
    expect(
      state.when(skipLoadingOnRefresh: !state.hasError, loading: () => 'loading', error: (_, __) => 'error', data: (_) => 'data'),
      'data',
    );
    gate.complete(2);
  });
}
