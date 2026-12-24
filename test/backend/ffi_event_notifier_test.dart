import 'dart:ffi';

import 'package:flutter_test/flutter_test.dart';
import 'package:yukari_core/backend/ffi_event_notifier.dart';

void main() {
  test(
    'attaches lazily, shares one callback, and unregisters on last cancel',
    () async {
      final registrations = <Pointer<NativeFunction<Void Function()>>>[];
      final notifier = FfiEventNotifier(registerCallback: registrations.add);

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
    },
  );
}
