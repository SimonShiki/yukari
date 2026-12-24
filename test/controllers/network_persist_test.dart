import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:yukari/controllers/network_persist.dart';
import 'package:yukari/l10n/l10n.dart';
import 'package:yukari/signals/instances.dart' as running;
import 'package:yukari/signals/networks.dart' as saved;

import '../fake_backend.dart';
import '../networks_fixture.dart';

void main() {
  final strings = lookupAppLocalizations(const Locale('en'));

  test('saves without patching or refreshing when stopped', () async {
    await seedNetworks();
    final backend = CountingBackend();
    final previous = saved.networks.peek()['n1']!;
    final next = previous.copy()..hostname = 'stopped-host';

    final ok = await persistAndHotPatchNetwork(
      id: 'n1',
      previous: previous,
      next: next,
      backend: backend,
      isRunning: () => false,
    );

    expect(ok, isTrue);
    expect((await persisted('n1')).hostname, 'stopped-host');
    expect(backend.patched, isEmpty);
    expect(backend.collects, 0);
  });

  test('reports save failure and skips patch and refresh', () async {
    await seedWithFailingWrites();
    final backend = CountingBackend();
    final previous = saved.networks.peek()['n1']!;
    final next = previous.copy()..hostname = 'save-fail';
    final messages = <String>[];

    final ok = await persistAndHotPatchNetwork(
      id: 'n1',
      previous: previous,
      next: next,
      backend: backend,
      isRunning: () => true,
      showMessage: messages.add,
    );

    expect(ok, isFalse);
    expect(backend.patched, isEmpty);
    expect(backend.collects, 0);
    expect(messages.single, startsWith(strings.controllerSave('')));
  });

  test('persists, patches, and refreshes when running', () async {
    await seedNetworks();
    final backend = CountingBackend();
    final previous = saved.networks.peek()['n1']!;
    await backend.start('n1', previous);
    await running.refreshInstances(backend);
    final collectsBefore = backend.collects;
    final next = previous.copy()..hostname = 'live-host';

    final ok = await persistAndHotPatchNetwork(
      id: 'n1',
      previous: previous,
      next: next,
      backend: backend,
      isRunning: () => true,
    );

    expect(ok, isTrue);
    expect((await persisted('n1')).hostname, 'live-host');
    expect(backend.patched, hasLength(1));
    expect(backend.collects, collectsBefore + 1);
  });

  test(
    'rolls back saved config and reports message on patch failure',
    () async {
      await seedNetworks();
      final backend = CountingBackend()..patchError = StateError('rpc boom');
      final previous = saved.networks.peek()['n1']!;
      final next = previous.copy()..hostname = 'bad-host';
      final messages = <String>[];

      final ok = await persistAndHotPatchNetwork(
        id: 'n1',
        previous: previous,
        next: next,
        backend: backend,
        isRunning: () => true,
        showMessage: messages.add,
      );

      expect(ok, isFalse);
      expect((await persisted('n1')).hostname, isNull);
      expect(backend.collects, 0);
      expect(
        messages.single,
        contains(
          strings.controllerNetworkPatch('alpha', 'Bad state: rpc boom'),
        ),
      );
    },
  );

  test(
    'suppresses messages when disposed and swallows refresh errors',
    () async {
      await seedNetworks();
      final previous = saved.networks.peek()['n1']!;
      final next = previous.copy()..hostname = 'ok-host';
      final messages = <String>[];

      final failBackend = CountingBackend()
        ..patchError = StateError('rpc boom');
      final failed = await persistAndHotPatchNetwork(
        id: 'n1',
        previous: previous,
        next: next,
        backend: failBackend,
        isRunning: () => true,
        showMessage: messages.add,
        isDisposed: () => true,
      );
      expect(failed, isFalse);
      expect(messages, isEmpty);

      final refreshFailBackend = CountingBackend(failCollect: true);
      final ok = await persistAndHotPatchNetwork(
        id: 'n1',
        previous: previous,
        next: next,
        backend: refreshFailBackend,
        isRunning: () => true,
        showMessage: messages.add,
      );
      expect(ok, isTrue);
      expect(messages, isEmpty);
      expect(refreshFailBackend.patched, hasLength(1));
    },
  );
}
