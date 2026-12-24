import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yukari/signals/instance_logs.dart';
import 'package:yukari_core/models/models.dart';

import '../fake_backend.dart';

void main() {
  setUp(() => clearInstanceLogs('n1'));

  test('drains events monotonically by seq without duplicating', () async {
    final backend = FakeBackend();
    addTearDown(backend.dispose);

    backend.pushEvent('n1', {'PeerAdded': 1});
    backend.pushEvent('n1', {'PeerAdded': 2});
    await drainInstanceLogs('n1', backend);
    final first = instanceLogs('n1').value;
    expect(first.map((e) => e.seq), [2, 1]);

    backend.pushEvent('n1', {'PeerAdded': 3});
    backend.pushEvent('n1', {'PeerAdded': 4});
    await drainInstanceLogs('n1', backend);
    final second = instanceLogs('n1').value;

    expect(second.map((e) => e.seq), [4, 3, 2, 1]);
    expect(identical(second[2], first[0]), isTrue);
  });

  test('keeps list identity when nothing new arrived', () async {
    final backend = FakeBackend();
    addTearDown(backend.dispose);

    backend.pushEvent('n1', {'PeerAdded': 1});
    await drainInstanceLogs('n1', backend);
    final before = instanceLogs('n1').value;

    await drainInstanceLogs('n1', backend);
    expect(identical(instanceLogs('n1').value, before), isTrue);
  });

  test('paginates when buffered events exceed limit', () async {
    final backend = FakeBackend();
    addTearDown(backend.dispose);

    for (var i = 1; i <= 7; i++) {
      backend.pushEvent('n1', {'PeerAdded': i});
    }

    await drainInstanceLogs('n1', backend, limit: 3);
    expect(instanceLogs('n1').value.map((e) => e.seq), [7, 6, 5, 4, 3, 2, 1]);
  });

  test(
    'resets cursor and history when latestSeq regresses after restart',
    () async {
      final backend = FakeBackend();
      addTearDown(backend.dispose);

      backend.pushEvent('n1', {'PeerAdded': 1});
      backend.pushEvent('n1', {'PeerAdded': 2});
      backend.pushEvent('n1', {'PeerAdded': 3});
      await drainInstanceLogs('n1', backend);
      expect(instanceLogs('n1').value.map((e) => e.seq), [3, 2, 1]);

      backend.resetEvents('n1');
      backend.pushEvent('n1', {'PeerAdded': 99});
      await drainInstanceLogs('n1', backend);
      final logs = instanceLogs('n1').value;
      expect(logs, hasLength(1));
      expect(logs.single.seq, 1);
      expect(logs.single.payload, 99);
    },
  );

  test('caps history at maxLogEntries', () async {
    final backend = FakeBackend();
    addTearDown(backend.dispose);

    for (var n = 0; n < maxLogEntries + 5; n++) {
      backend.pushEvent('n1', {'PeerAdded': n});
    }
    await drainInstanceLogs('n1', backend, limit: 500);
    final logs = instanceLogs('n1').value;
    expect(logs, hasLength(maxLogEntries));
    expect(logs.first.seq, maxLogEntries + 5);
    expect(logs.last.seq, 6);
  });

  test(
    'clearInstanceLogs resets cursor and cancels stale in-flight drain',
    () async {
      final backend = _DelayedDrainBackend();
      addTearDown(backend.dispose);
      backend.pushEvent('n1', {'PeerAdded': 1});

      final pending = drainInstanceLogs('n1', backend);
      clearInstanceLogs('n1');
      backend.release();
      await pending;

      expect(instanceLogs('n1').value, isEmpty);

      await drainInstanceLogs('n1', backend);
      expect(instanceLogs('n1').value.map((e) => e.seq), [1]);
    },
  );

  test('missing instance preserves currently visible logs', () async {
    final backend = FakeBackend();
    addTearDown(backend.dispose);
    backend.pushEvent('n1', 'TunDeviceReady');
    await drainInstanceLogs('n1', backend);
    final before = instanceLogs('n1').value;

    await backend.stop(['n1']);
    await drainInstanceLogs('n1', backend);
    expect(identical(instanceLogs('n1').value, before), isTrue);
  });
}

final class _DelayedDrainBackend extends FakeBackend {
  final _gate = Completer<void>();

  void release() {
    if (!_gate.isCompleted) _gate.complete();
  }

  @override
  Future<InstanceEventBatch?> drainInstanceEvents(
    String id, {
    int afterSeq = 0,
    int limit = 200,
  }) async {
    final result = await super.drainInstanceEvents(
      id,
      afterSeq: afterSeq,
      limit: limit,
    );
    await _gate.future;
    return result;
  }
}
