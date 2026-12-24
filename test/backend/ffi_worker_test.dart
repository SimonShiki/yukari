import 'dart:ffi';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:yukari_core/backend/ffi_event_notifier.dart';
import 'package:yukari_core/backend/ffi_worker.dart';

int _currentIsolateHash() => Isolate.current.hashCode;

int _doubleValue(int value) => value * 2;

int _throwValue(int _) => throw StateError('worker boom');

void main() {
  group('FfiWorker', () {
    test('reuses a single isolate across sequential and parallel calls', () async {
      final worker = FfiWorker();
      addTearDown(worker.dispose);

      final first = await worker.run(_currentIsolateHash);
      final second = await worker.run(_currentIsolateHash);
      final parallel = await Future.wait([
        worker.run(_currentIsolateHash),
        worker.runWith(_doubleValue, 21),
      ]);

      expect(second, first);
      expect(parallel[0], first);
      expect(parallel[1], 42);
      expect(first, isNot(Isolate.current.hashCode));
    });

    test('propagates errors without killing the worker isolate', () async {
      final worker = FfiWorker();
      addTearDown(worker.dispose);

      final isolateBefore = await worker.run(_currentIsolateHash);
      await expectLater(
        worker.runWith(_throwValue, 1),
        throwsA(isA<StateError>().having((e) => e.message, 'message', 'worker boom')),
      );
      final isolateAfter = await worker.run(_currentIsolateHash);
      expect(isolateAfter, isolateBefore);
    });

    test('rejects new work after dispose', () async {
      final worker = FfiWorker();
      expect(await worker.runWith(_doubleValue, 5), 10);

      await worker.dispose();
      await worker.dispose();

      await expectLater(
        worker.runWith(_doubleValue, 5),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('FfiEventNotifier', () {
    test('attaches lazily, shares one callback, and unregisters on last cancel', () async {
      final registrations = <Pointer<NativeFunction<Void Function()>>>[];
      final notifier = FfiEventNotifier(
        registerCallback: registrations.add,
      );

      expect(notifier.isAttached, isFalse);
      expect(registrations, isEmpty);

      final subA = notifier.changes.listen((_) {});
      expect(notifier.isAttached, isTrue);
      expect(registrations, hasLength(1));
      expect(registrations.single, isNot(nullptr));

      final subB = notifier.changes.listen((_) {});
      expect(registrations, hasLength(1));

      await subA.cancel();
      expect(notifier.isAttached, isTrue);
      expect(registrations, hasLength(1));

      await subB.cancel();
      expect(notifier.isAttached, isFalse);
      expect(registrations, hasLength(2));
      expect(registrations.last, nullptr);
    });
  });
}
