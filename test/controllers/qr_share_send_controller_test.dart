import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:qrs_dart/qrs_dart.dart';
import 'package:yukari/controllers/share/qr_share_send_controller.dart';
import 'package:yukari/share/share_bundle.dart';
import 'package:yukari/share/share_document.dart';
import 'package:yukari/share/share_host_candidates.dart';
import 'package:yukari/share/share_options.dart';
import 'package:yukari/share/share_self_peer.dart';
import 'package:yukari/share/share_targets.dart';
import 'package:yukari/signals/instances.dart' as running;
import 'package:yukari/signals/networks.dart' as saved;
import 'package:yukari_core/models/models.dart';

import '../fake_backend.dart';
import '../networks_fixture.dart';
import '../share/share_fixture.dart';

QrShareSendController controllerFor(
  List<ShareDocument> documents, {
  double refreshRate = 60,
}) {
  final controller = QrShareSendController(
    documents: documents,
    refreshRate: refreshRate,
    random: Random(7),
  );
  addTearDown(controller.dispose);
  return controller;
}

/// A sender that re-resolves [documentFor] for every set of options it is
/// asked for, with both extras on offer.
QrShareSendController optionsController(
  ShareDocument Function(ShareOptions options) documentFor, {
  ShareExtras extras = const ShareExtras(
    selfPeer: true,
    dnsConfigs: true,
    transportConfigs: true,
    stunConfigs: true,
  ),
  List<ShareOptions>? asked,
}) {
  final controller = QrShareSendController(
    documents: [documentFor(noShareOptions)],
    refreshRate: 60,
    random: Random(7),
    extras: extras,
    resolve: (options) {
      asked?.add(options);
      return (documents: [documentFor(options)], reason: null, extras: extras);
    },
  );
  addTearDown(controller.dispose);
  return controller;
}

/// The smallest fixture that still streams: twelve peers compress to 855 bytes.
ShareDocument streamingDocument() => noiseNetworkShare(peers: 12);

void main() {
  test('defaultShareFps stays in range and favors higher refresh rates', () {
    for (final rate in [59.94, 60.0, 90.0, 120.0, 144.0, 240.0]) {
      expect(
        defaultShareFps(rate),
        inInclusiveRange(minShareFps, maxShareFps),
        reason: 'rate $rate Hz',
      );
    }
    expect(defaultShareFps(120), greaterThanOrEqualTo(defaultShareFps(60)));
    expect(defaultShareFps(240), greaterThanOrEqualTo(defaultShareFps(120)));
  });

  test('defaultShareFps falls back safely without a usable rate', () {
    final baseline = defaultShareFps(60);
    for (final rate in [0.0, -60.0, double.nan, double.infinity]) {
      expect(defaultShareFps(rate), inInclusiveRange(minShareFps, maxShareFps));
      expect(defaultShareFps(rate), baseline);
    }
  });

  test('fitsOneShareCode holds everything up to the borderline preset', () {
    final borderline = QrShareDensity.balanced.maxSlice;
    expect(fitsOneShareCode(borderline), isTrue);
    expect(fitsOneShareCode(borderline + 1), isFalse);
  });

  test('the constructor publishes the first frame', () {
    final controller = controllerFor([sharedNetworkDocument()]);

    expect(controller.frame.value, isNotNull);
    expect(controller.framesSent.value, 1);
    expect(controller.blockCount.value, greaterThanOrEqualTo(1));
    expect(controller.payloadBytes.value, greaterThan(0));
    expect(controller.playing.value, isFalse);
    expect(controller.density.value, QrShareDensity.easy);
    expect(controller.fps.value, inInclusiveRange(minShareFps, maxShareFps));
  });

  test('a share that fits one code is a static one-code share', () {
    final controller = controllerFor([sharedNetworkDocument()]);

    expect(controller.staticShare, isTrue);
    expect(controller.blockCount.value, 1);
    expect(controller.session.blockCount, 1);
    expect(controller.framesSent.value, 1);
    expect(controller.playing.value, isFalse);
  });

  test('a share too big for one code still streams', () {
    final controller = controllerFor([streamingDocument()]);

    expect(controller.staticShare, isFalse);
    expect(controller.blockCount.value, greaterThan(1));
  });

  testWidgets('a static share has nothing to play', (tester) async {
    final controller = controllerFor([sharedNetworkDocument()]);
    final still = controller.frame.value!;

    controller.play();
    await tester.pump(const Duration(seconds: 1));

    expect(controller.playing.value, isFalse);
    expect(controller.framesSent.value, 1);
    expect(
      identical(controller.frame.value, still),
      isTrue,
      reason: 'the first frame already carries the whole share',
    );
  });

  test('one static frame completes a receive session', () {
    final document = sharedNetworkDocument();
    final controller = controllerFor([document]);
    final receiver = ReceiveSession();

    receiver.addScan(controller.frame.value!.payload);

    expect(receiver.isComplete, isTrue);
    final result = receiver.result!;
    expect(result.meta.contentType, shareContentType);
    expect(utf8.decode(result.data), document.encode());
  });

  test('a streaming share round-trips through a receive session', () {
    final document = streamingDocument();
    final controller = controllerFor([document]);
    final receiver = ReceiveSession();

    final limit = controller.blockCount.value * 4 + 20;
    for (var frame = 0; frame < limit && !receiver.isComplete; frame++) {
      receiver.addScan(controller.session.next().payload);
    }

    expect(receiver.isComplete, isTrue);
    final result = receiver.result!;
    expect(result.meta.contentType, shareContentType);
    expect(utf8.decode(result.data), document.encode());
  });

  test('a bundle streams every document it carries', () {
    final first = sharedNetworkDocument();
    final second = noiseNetworkShare(peers: 12);
    final controller = controllerFor([first, second]);

    expect(controller.documents.value, [first, second]);
    expect(
      controller.staticShare,
      isFalse,
      reason: 'a bundle is bigger than the one code a single share fits',
    );

    final receiver = ReceiveSession();
    final limit = controller.blockCount.value * 4 + 20;
    for (var frame = 0; frame < limit && !receiver.isComplete; frame++) {
      receiver.addScan(controller.session.next().payload);
    }

    expect(receiver.isComplete, isTrue);
    final decoded = decodeShareItems(utf8.decode(receiver.result!.data));
    expect(decoded.map((document) => document.peers.length), [2, 12]);
  });

  /// The blocks Easy, Balanced and Fast need for [document].
  List<int> blocksPerDensity(ShareDocument document) {
    final controller = controllerFor([document]);
    final easy = controller.blockCount.value;
    controller.updateDensity(QrShareDensity.balanced);
    final balanced = controller.blockCount.value;
    controller.updateDensity(QrShareDensity.fast);
    return [easy, balanced, controller.blockCount.value];
  }

  test('the presets split a streaming share into fewer, denser codes', () {
    for (final peers in [12, 20, 40]) {
      final blocks = blocksPerDensity(noiseNetworkShare(peers: peers));
      expect(blocks[0], greaterThan(blocks[1]));
      expect(blocks[1], greaterThanOrEqualTo(blocks[2]));
      expect(blocks[2], greaterThanOrEqualTo(1));
    }
  });

  test('a static share ignores the stream controls', () {
    final controller = controllerFor([sharedNetworkDocument()]);

    controller.updateDensity(QrShareDensity.fast);
    expect(controller.density.value, QrShareDensity.easy);
    expect(controller.blockCount.value, 1);

    final initialFps = controller.fps.value;
    final differentFps = initialFps == maxShareFps ? minShareFps : maxShareFps;
    controller.updateFps(differentFps);
    expect(controller.fps.value, initialFps);
  });

  test('updateFps clamps to the allowed frame rate range', () {
    final controller = controllerFor([streamingDocument()]);

    controller.updateFps(1000);
    expect(controller.fps.value, maxShareFps);
    controller.updateFps(-4);
    expect(controller.fps.value, minShareFps);
    controller.updateFps(12);
    expect(controller.fps.value, 12);
  });

  testWidgets('updateDensity restarts the transfer with a new block size', (
    tester,
  ) async {
    final controller = controllerFor([streamingDocument()]);
    final easyBlocks = controller.blockCount.value;
    expect(easyBlocks, greaterThan(1));

    controller.play();
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.framesSent.value, greaterThan(1));

    controller.updateDensity(QrShareDensity.fast);

    expect(controller.density.value, QrShareDensity.fast);
    expect(controller.blockCount.value, lessThanOrEqualTo(easyBlocks));
    expect(controller.blockCount.value, greaterThanOrEqualTo(1));
    expect(
      controller.framesSent.value,
      1,
      reason: 'the preview frame is the first',
    );
    expect(
      controller.playing.value,
      isTrue,
      reason: 'the restart keeps playing',
    );

    final receiver = ReceiveSession();
    final limit = controller.blockCount.value * 4 + 20;
    for (var frame = 0; frame < limit && !receiver.isComplete; frame++) {
      receiver.addScan(controller.session.next().payload);
    }
    expect(receiver.isComplete, isTrue);
    expect(utf8.decode(receiver.result!.data), streamingDocument().encode());

    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.framesSent.value, greaterThan(1));
    controller.pause();
  });

  testWidgets('a paused stream publishes no frame', (tester) async {
    final controller = controllerFor([streamingDocument()]);
    controller.play();
    await tester.pump(const Duration(milliseconds: 100));
    controller.pause();
    final sent = controller.framesSent.value;

    await tester.pump(const Duration(seconds: 1));

    expect(controller.framesSent.value, sent);
  });

  testWidgets('dispose cancels the frame loop', (tester) async {
    final controller = QrShareSendController(
      documents: [streamingDocument()],
      refreshRate: 60,
      random: Random(7),
    );
    controller.play();
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.framesSent.value, greaterThan(1));

    controller.dispose();
    // A frame timer that survived dispose would still be pending when the
    // binding checks for timers at the end of the widget test, failing it.
    await tester.pump(const Duration(seconds: 1));
  });

  test('exportGif pauses the stream and encodes every frame', () async {
    final controller = controllerFor([streamingDocument()]);
    controller.play();
    expect(controller.playing.value, isTrue);

    final progress = <(int, int)>[];
    final bytes = await controller.exportGif(
      onProgress: (done, total) => progress.add((done, total)),
    );

    expect(
      controller.playing.value,
      isFalse,
      reason: 'the export owns the isolate while it runs',
    );
    expect(controller.gifFrameCount, greaterThan(controller.blockCount.value));
    expect(bytes, isNotNull);
    expect(ascii.decode(bytes!.sublist(0, 6)), startsWith('GIF8'));
    expect(controller.exported.value, controller.gifFrameCount);
    expect(progress, isNotEmpty);
    expect(progress.last, (controller.gifFrameCount, controller.gifFrameCount));
    expect(controller.exporting.peek(), isFalse);
  });

  test('a static share exports its one code as an animated GIF', () async {
    final controller = controllerFor([sharedNetworkDocument()]);
    expect(controller.gifFrameCount, greaterThan(controller.blockCount.value));

    final bytes = await controller.exportGif();

    expect(ascii.decode(bytes!.sublist(0, 6)), startsWith('GIF8'));
    expect(controller.exported.value, controller.gifFrameCount);
    expect(controller.exporting.peek(), isFalse);
    expect(controller.playing.value, isFalse);
  });

  test('cancelExport aborts the running GIF export', () async {
    final controller = controllerFor([sharedNetworkDocument()]);

    final export = controller.exportGif();
    controller.cancelExport();

    expect(await export, isNull);
    expect(controller.exporting.peek(), isFalse);
  });

  test('a sender without a resolver offers no option and ignores toggles', () {
    final controller = controllerFor([streamingDocument()]);
    final payload = controller.payloadBytes.value;

    expect(controller.extras.selfPeer, isFalse);
    expect(controller.extras.dnsConfigs, isFalse);

    controller.setSelfPeerMode(SelfPeerMode.append);
    controller.setIncludeDns(true);

    expect(controller.selfPeerMode.value, SelfPeerMode.off);
    expect(controller.includeDns.value, isFalse);
    expect(
      controller.documents.value.single.encode(),
      streamingDocument().encode(),
    );
    expect(controller.payloadBytes.value, payload);
  });

  testWidgets('a toggle rebuilds the share and keeps the stream playing', (
    tester,
  ) async {
    final asked = <ShareOptions>[];
    final controller = optionsController(
      (options) => noiseNetworkShare(
        peers: options.selfPeerMode != SelfPeerMode.off ? 40 : 12,
      ),
      asked: asked,
    );
    controller.play();
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.framesSent.value, greaterThan(1));
    final payload = controller.payloadBytes.value;
    final blocks = controller.blockCount.value;

    controller.setSelfPeerMode(SelfPeerMode.append);
    await tester.pump();

    expect(asked.single.selfPeerMode, SelfPeerMode.append);
    expect(controller.selfPeerMode.value, SelfPeerMode.append);
    expect(controller.documents.value.single.peers, hasLength(40));
    expect(controller.payloadBytes.value, isNot(payload));
    expect(controller.blockCount.value, isNot(blocks));
    expect(
      controller.framesSent.value,
      1,
      reason: 'the restart publishes the new preview frame first',
    );
    expect(controller.playing.value, isTrue);

    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.framesSent.value, greaterThan(1));
    controller.pause();
  });

  testWidgets('a toggle that makes the share one code stops playback', (
    tester,
  ) async {
    final controller = optionsController(
      (options) => options.includeTransport
          ? sharedNetworkDocument()
          : noiseNetworkShare(peers: 12),
    );
    controller.play();
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.playing.value, isTrue);

    controller.setIncludeTransport(true);
    await tester.pump();

    expect(controller.staticShare, isTrue);
    expect(controller.blockCount.value, 1);
    expect(
      controller.playing.value,
      isFalse,
      reason: 'a one-code share has no stream left to play',
    );
    await tester.pump(const Duration(seconds: 1));
    expect(controller.framesSent.value, 1);
  });

  test('a toggle during a GIF export is ignored', () {
    final controller = optionsController((options) => sharedNetworkDocument());
    controller.exporting.value = true;

    controller.setSelfPeerMode(SelfPeerMode.append);

    expect(controller.selfPeerMode.value, SelfPeerMode.off);
    expect(
      controller.documents.value.single.encode(),
      sharedNetworkDocument().encode(),
    );

    controller.exporting.value = false;
    controller.setSelfPeerMode(SelfPeerMode.append);
    expect(controller.selfPeerMode.value, SelfPeerMode.append);
  });

  test('an unavailable option never asks the resolver', () {
    final asked = <ShareOptions>[];
    final controller = optionsController(
      (options) => sharedNetworkDocument(),
      extras: noShareExtras,
      asked: asked,
    );

    controller.setSelfPeerMode(SelfPeerMode.append);
    controller.setIncludeDns(true);
    controller.setIncludeTransport(true);
    controller.setIncludeStun(true);

    expect(asked, isEmpty);
    expect(controller.selfPeerMode.value, SelfPeerMode.off);
    expect(controller.includeDns.value, isFalse);
    expect(controller.includeTransport.value, isFalse);
    expect(controller.includeStun.value, isFalse);
  });

  test('a resolution with nothing left keeps the share on screen', () {
    final asked = <ShareOptions>[];
    final controller = QrShareSendController(
      documents: [streamingDocument()],
      refreshRate: 60,
      random: Random(7),
      extras: const ShareExtras(selfPeer: true),
      resolve: (options) {
        asked.add(options);
        return (
          documents: const <ShareDocument>[],
          reason: ShareUnavailableReason.networkMissing,
          extras: noShareExtras,
        );
      },
    );
    addTearDown(controller.dispose);

    controller.setSelfPeerMode(SelfPeerMode.append);

    expect(asked, hasLength(1));
    expect(controller.selfPeerMode.value, SelfPeerMode.off);
    expect(
      controller.documents.value.single.encode(),
      streamingDocument().encode(),
    );
  });

  test(
    'detectPublicAddress probes once and appends public IPv4 candidate',
    () async {
      final controller = QrShareSendController(
        documents: [streamingDocument()],
        refreshRate: 60,
        random: Random(7),
        loadLocalHosts: () async => const [],
        probePublicHost: () async =>
            (host: '203.0.113.5', kind: HostCandidateKind.publicIpv4),
      );
      addTearDown(controller.dispose);

      await controller.detectPublicAddress();

      expect(controller.probingPublicHost.value, isFalse);
      expect(controller.hostCandidates.value, [
        (host: '203.0.113.5', kind: HostCandidateKind.publicIpv4),
      ]);
    },
  );

  test(
    'exportGif rejects re-entry and blocks density/fps/play changes mid-export',
    () async {
      final controller = controllerFor([streamingDocument()]);
      final initialFps = controller.fps.value;
      final first = controller.exportGif();
      expect(controller.exporting.value, isTrue);

      expect(await controller.exportGif(), isNull);
      controller.updateDensity(QrShareDensity.fast);
      controller.updateFps(
        initialFps == maxShareFps ? minShareFps : maxShareFps,
      );
      controller.play();
      expect(controller.density.value, QrShareDensity.easy);
      expect(controller.fps.value, initialFps);
      expect(controller.playing.value, isFalse);

      controller.cancelExport();
      await first;
    },
  );

  test(
    'invalid selfHost in directOnly clears stale QR and preserves toggles',
    () {
      final asked = <ShareOptions>[];
      final controller = QrShareSendController(
        documents: const [],
        refreshRate: 60,
        extras: const ShareExtras(
          selfPeer: true,
          selfPeerNeedsHost: true,
          selfPeerRequired: true,
          dnsConfigs: true,
        ),
        resolve: (options) {
          asked.add(options);
          final host = options.selfHost?.trim() ?? '';
          if (host.isEmpty || host == '127.0.0.1') {
            return (
              documents: const <ShareDocument>[],
              reason: null,
              extras: ShareExtras(
                selfPeer: true,
                selfPeerNeedsHost: true,
                selfPeerRequired: true,
                selfHostInvalid: host.isNotEmpty,
                dnsConfigs: true,
                preview: ShareDocument(
                  kind: ShareKind.network,
                  name: 'host-only',
                  peers: const [],
                ),
              ),
            );
          }
          return (
            documents: [sharedNetworkDocument()],
            reason: null,
            extras: const ShareExtras(
              selfPeer: true,
              selfPeerNeedsHost: true,
              selfPeerRequired: true,
              dnsConfigs: true,
            ),
          );
        },
      );
      addTearDown(controller.dispose);

      controller.setSelfHost('192.168.1.10');
      expect(controller.frame.value, isNotNull);
      expect(controller.selfHostInvalid.value, isFalse);

      controller.setSelfHost('127.0.0.1');
      expect(controller.documents.value, isEmpty);
      expect(controller.frame.value, isNull);
      expect(controller.selfHostInvalid.value, isTrue);

      // Other option toggles remain functional while host is invalid.
      controller.setIncludeDns(true);
      expect(controller.includeDns.value, isTrue);
    },
  );

  test('setSelfPeerMode(off) clears full peer exclusions from append mode', () {
    final doc = sharedNetworkDocument();
    final extras = ShareExtras(
      selfPeer: true,
      selectablePeers: [
        for (final p in doc.peers) Node(name: p.address, url: p.url),
      ],
    );
    final controller = QrShareSendController(
      documents: [doc],
      refreshRate: 60,
      extras: extras,
      resolve: (options) {
        if (options.selfPeerMode == SelfPeerMode.off &&
            options.excludedPeerIndices.length >=
                extras.selectablePeers.length) {
          return (
            documents: const <ShareDocument>[],
            reason: ShareUnavailableReason.unsupported,
            extras: extras,
          );
        }
        return (documents: [doc], reason: null, extras: extras);
      },
    );
    addTearDown(controller.dispose);

    controller.setSelfPeerMode(SelfPeerMode.append);
    controller.togglePeerIncluded(0, false);
    controller.togglePeerIncluded(1, false);
    expect(controller.excludedPeerIndices.value, {0, 1});

    controller.setSelfPeerMode(SelfPeerMode.off);
    expect(controller.selfPeerMode.value, SelfPeerMode.off);
    expect(controller.excludedPeerIndices.value, isEmpty);
  });

  test(
    'constructor resolves public keys even if local host listing fails',
    () async {
      final controller = QrShareSendController(
        documents: [streamingDocument()],
        refreshRate: 60,
        extras: const ShareExtras(
          selfPeer: true,
          selfPeerNeedsHost: true,
          selfPublicKeyAvailable: true,
        ),
        loadLocalHosts: () async => throw StateError('no netif'),
        resolvePublicKeys: () async => {'n1': 'derived-key'},
        resolve: (options) => (
          documents: [
            ShareDocument(
              kind: ShareKind.network,
              name: 'alpha',
              peers: [
                SharedPeer(
                  url: Uri.parse('tcp://198.51.100.7:11010'),
                  publicKey: options.resolvedSelfPublicKeys['n1'],
                ),
              ],
            ),
          ],
          reason: null,
          extras: const ShareExtras(
            selfPeer: true,
            selfPeerNeedsHost: true,
            selfPublicKeyAvailable: true,
          ),
        ),
      );
      addTearDown(controller.dispose);

      controller.setSelfPeerMode(SelfPeerMode.append);
      await Future<void>.delayed(Duration.zero);

      expect(
        controller.documents.value.single.peers.single.publicKey,
        'derived-key',
      );
    },
  );

  group('guest mode', () {
    final fixedNow = DateTime.utc(2026, 12, 23, 12, 0);
    final nowUnix = fixedNow.millisecondsSinceEpoch ~/ 1000;

    Network secureNet() => Network()
      ..networkName = 'mesh'
      ..networkSecret = 'admin-secret'
      ..listeners = ['tcp://198.51.100.7:11010']
      ..secureMode = SecureMode(
        enabled: true,
        localPrivateKey: base64.encode(List<int>.filled(32, 31)),
        localPublicKey: base64.encode(List<int>.filled(32, 32)),
      );

    test(
      'switching to guest mode clears stream and does not pollute store',
      () async {
        await seedWith({'n1': secureNet()});
        final target = resolveShareTarget(ShareKind.network, 'n1');
        final controller = QrShareSendController(
          documents: target.documents,
          refreshRate: 60,
          extras: target.extras,
          networkId: 'n1',
          clock: () => fixedNow,
          resolve: (options) =>
              resolveShareTarget(ShareKind.network, 'n1', options: options),
        );
        addTearDown(controller.dispose);

        expect(controller.documents.value.single.hasSecret, isTrue);
        controller.setShareMode(ShareMode.guest);

        expect(controller.shareMode.value, ShareMode.guest);
        expect(controller.awaitingGuestIssue.value, isTrue);
        expect(controller.documents.value, isEmpty);
        expect(controller.frame.value, isNull);
        expect(controller.selfPeerMode.value, SelfPeerMode.directOnly);
        expect(controller.includeSelfPublicKey.value, isTrue);
        controller.setIncludeSelfPublicKey(false);
        expect(controller.includeSelfPublicKey.value, isTrue);
        expect((await persisted('n1')).managedCredentials, isEmpty);

        // Switching back restores member share without polluting credentials.
        controller.setShareMode(ShareMode.member);
        expect(controller.documents.value.single.hasSecret, isTrue);
        expect((await persisted('n1')).managedCredentials, isEmpty);
      },
    );

    test('enableSecureMode persists generated X25519 key pair', () async {
      final net = Network()
        ..networkName = 'plain'
        ..listeners = ['tcp://198.51.100.7:11010'];
      await seedWith({'n1': net});
      final target = resolveShareTarget(ShareKind.network, 'n1');
      final controller = QrShareSendController(
        documents: target.documents,
        refreshRate: 60,
        extras: target.extras,
        networkId: 'n1',
        initialMode: ShareMode.guest,
        resolve: (options) =>
            resolveShareTarget(ShareKind.network, 'n1', options: options),
      );
      addTearDown(controller.dispose);

      expect(controller.secureModeEnabled.value, isFalse);
      expect(await controller.enableSecureMode(), isTrue);
      expect(controller.secureModeEnabled.value, isTrue);
      final updated = await persisted('n1');
      expect(updated.secureMode?.enabled, isTrue);
      expect(
        base64.decode(updated.secureMode!.localPrivateKey!),
        hasLength(32),
      );
      expect(base64.decode(updated.secureMode!.localPublicKey!), hasLength(32));
    });

    test('issueGuestCredential persists, hot-patches, and rolls back on failure', () async {
      await seedWith({'n1': secureNet()});
      final backend = FakeBackend(
        collected: () => {
          'n1': {'running': true},
        },
      );
      await running.refreshInstances(backend);

      final target = resolveShareTarget(ShareKind.network, 'n1');
      final messages = <String>[];
      final controller = QrShareSendController(
        documents: target.documents,
        refreshRate: 60,
        extras: target.extras,
        networkId: 'n1',
        initialMode: ShareMode.guest,
        backend: backend,
        showMessage: messages.add,
        clock: () => fixedNow,
        resolve: (options) =>
            resolveShareTarget(ShareKind.network, 'n1', options: options),
      );
      addTearDown(controller.dispose);

      controller
        ..setGuestCredentialId('guest-alice')
        ..setGuestDuration(const Duration(hours: 2))
        ..setGuestReusable(false)
        ..setGuestAllowRelay(true)
        ..setGuestAllowedProxyCidrsText('192.168.1.0/24')
        ..setGuestGroupsText('visitors');

      // Patch failure rolls back persisted credential.
      backend.patchError = StateError('patch boom');
      expect(await controller.issueGuestCredential(), isFalse);
      expect((await persisted('n1')).managedCredentials, isEmpty);
      expect(controller.issuedCredential.value, isNull);
      expect(messages.single, contains('patch boom'));

      // Retry succeeds, persists, hot-patches, and starts secret-free guest QR.
      backend.patchError = null;
      expect(await controller.issueGuestCredential(), isTrue);
      final stored = (await persisted('n1')).managedCredentials.single;
      expect(stored.id, 'guest-alice');
      expect(stored.expiryUnix, nowUnix + 7200);
      expect(stored.reusable, isFalse);
      expect(stored.allowRelay, isTrue);
      expect(stored.allowedProxyCidrs, ['192.168.1.0/24']);
      expect(stored.groups, ['visitors']);
      expect(backend.patched.last.patch, contains('managed_credentials'));
      final doc = controller.documents.value.single;
      expect(doc.secret, isNull);
      expect(doc.guest?.id, 'guest-alice');
      expect(controller.frame.value, isNotNull);
    });

    test(
      're-showing existing credential does not mutate managedCredentials',
      () async {
        final existing = ManagedCredential(
          id: 'existing-1',
          secret: base64.encode(List<int>.filled(32, 41)),
          expiryUnix: nowUnix + 3600,
        );
        await seedWith({
          'n1': secureNet()..managedCredentials = [existing],
        });
        final backend = FakeBackend();
        final target = resolveShareTarget(ShareKind.network, 'n1');
        final controller = QrShareSendController(
          documents: target.documents,
          refreshRate: 60,
          extras: target.extras,
          networkId: 'n1',
          initialGuestCredential: existing,
          backend: backend,
          clock: () => fixedNow,
          resolve: (options) =>
              resolveShareTarget(ShareKind.network, 'n1', options: options),
        );
        addTearDown(controller.dispose);

        expect(controller.isReShowingExistingCredential, isTrue);
        expect(controller.documents.value.single.secret, isNull);
        expect(controller.documents.value.single.guest?.id, 'existing-1');
        expect(controller.frame.value, isNotNull);
        expect(backend.patched, isEmpty);
        expect(saved.networks.peek()['n1']!.managedCredentials, hasLength(1));
      },
    );

    test(
      'issueGuestCredential re-reads saved network after awaiting public key',
      () async {
        await seedWith({'n1': secureNet()});
        final target = resolveShareTarget(ShareKind.network, 'n1');
        final controller = QrShareSendController(
          documents: target.documents,
          refreshRate: 60,
          extras: target.extras,
          networkId: 'n1',
          initialMode: ShareMode.guest,
          backend: FakeBackend(),
          clock: () => fixedNow,
          resolvePublicKey: () async {
            final concurrent = saved.networks.peek()['n1']!.copy()
              ..hostname = 'updated-concurrently';
            await saved.updateNetwork('n1', concurrent);
            return base64.encode(List<int>.filled(32, 9));
          },
          resolve: (options) =>
              resolveShareTarget(ShareKind.network, 'n1', options: options),
        );
        addTearDown(controller.dispose);

        controller.setGuestCredentialId('guest-concurrent');
        expect(await controller.issueGuestCredential(), isTrue);
        final updated = await persisted('n1');
        expect(updated.hostname, 'updated-concurrently');
        expect(updated.managedCredentials.map((c) => c.id), [
          'guest-concurrent',
        ]);
      },
    );

    test('issueGuestCredential aborts if the same credential ID appears during await', () async {
      await seedWith({'n1': secureNet()});
      final target = resolveShareTarget(ShareKind.network, 'n1');
      final controller = QrShareSendController(
        documents: target.documents,
        refreshRate: 60,
        extras: target.extras,
        networkId: 'n1',
        initialMode: ShareMode.guest,
        backend: FakeBackend(),
        clock: () => fixedNow,
        resolvePublicKey: () async {
          final concurrent = saved.networks.peek()['n1']!.copy()
            ..managedCredentials.add(
              ManagedCredential(
                id: 'guest-race',
                secret: base64.encode(List<int>.filled(32, 55)),
                expiryUnix: nowUnix + 3600,
              ),
            );
          await saved.updateNetwork('n1', concurrent);
          return base64.encode(List<int>.filled(32, 9));
        },
        resolve: (options) =>
            resolveShareTarget(ShareKind.network, 'n1', options: options),
      );
      addTearDown(controller.dispose);

      controller.setGuestCredentialId('guest-race');
      expect(await controller.issueGuestCredential(), isFalse);
      expect((await persisted('n1')).managedCredentials, hasLength(1));
      expect(controller.issuedCredential.value, isNull);
    });
  });
}
