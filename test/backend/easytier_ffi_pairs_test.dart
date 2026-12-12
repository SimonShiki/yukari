import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukari_core/bindings/easytier_ffi_native.dart';
import 'package:yukari_core/bindings/generated/easytier.g.dart' as native;

/// A list-style call over [count] pairs that clamps its answer to the
/// capacity, the way EasyTier's does; [calls] records each capacity it was
/// asked for.
int Function(Pointer<native.KeyValuePair>, int) clampingList(
  int count,
  List<int> calls,
) {
  Pointer<Char> owned(String value) =>
      value.toNativeUtf8(allocator: calloc).cast();

  return (pairs, capacity) {
    calls.add(capacity);
    final written = count < capacity ? count : capacity;
    for (var i = 0; i < written; i++) {
      pairs[i]
        ..key = owned('network-$i')
        ..value = owned('{"id":$i}');
    }
    return written;
  };
}

void main() {
  test('reads every pair when they fit the first buffer', () {
    final calls = <int>[];

    final pairs = readPairs(
      clampingList(3, calls),
      'list_instance',
      release: calloc.free,
    );

    expect(pairs, {
      'network-0': '{"id":0}',
      'network-1': '{"id":1}',
      'network-2': '{"id":2}',
    });
    expect(calls, [16]);
  });

  test('grows past a full buffer instead of dropping pairs', () {
    final calls = <int>[];

    var released = 0;
    final pairs = readPairs(
      clampingList(40, calls),
      'list_instance',
      release: (pointer) {
        released++;
        calloc.free(pointer);
      },
    );

    expect(pairs, hasLength(40));
    expect(pairs['network-39'], '{"id":39}');
    expect(calls, [16, 32, 64]);
    expect(released, 2 * (16 + 32 + 40));
  });

  test('a count that exactly fills a buffer is confirmed by a larger one', () {
    final calls = <int>[];

    final pairs = readPairs(
      clampingList(16, calls),
      'list_instance',
      release: calloc.free,
    );

    expect(pairs, hasLength(16));
    expect(calls, [16, 32]);
  });
}
