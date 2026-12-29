import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:m3e_core/m3e_core.dart' show M3EFab;
import 'package:yukari/l10n/l10n.dart';
import 'package:yukari_core/models/log_entry.dart';
import 'package:yukari/pages/networks/widgets/log_entry/log_entry_list.dart';
import 'package:yukari/pages/networks/widgets/log_entry/log_entry_tile.dart';
import 'package:yukari/pages/networks/widgets/log_entry/log_summary.dart';
import 'package:yukari/pages/networks/widgets/peer_card/peer_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari/controllers/networks/network_instance_controller.dart';
import 'package:yukari/pages/networks/network_instance_page.dart';
import 'package:yukari/pages/networks/widgets/peer_card/unmatched_credential_card.dart';
import 'package:yukari/pages/share/qr_share_send_page.dart';
import 'package:yukari/share/share_document.dart';
import 'package:yukari/share/share_options.dart';
import 'package:yukari/share/share_routes.dart';
import 'package:yukari/signals/instance_logs.dart';
import 'package:yukari/signals/instances.dart';
import 'package:yukari/signals/networks.dart' as saved;
import 'package:yukari/utils/crypto_utils.dart';
import 'package:yukari_core/models/models.dart';

import '../fake_backend.dart';
import '../networks_fixture.dart';
import 'network_test_support.dart';

void main() {
  useDeterministicCursor();

  const version = '{"time":"2024-01-01T00:00:03Z","event":"ConnectionError"}';
  const peer = '{"time":"2024-01-01T00:00:02Z","event":{"PeerAdded":"2"}}';
  const tun = '{"time":"2024-01-01T00:00:01Z","event":"TunDeviceError"}';
  const listener =
      '{"time":"2024-01-01T00:00:00Z","event":{"ListenerAdded":"tcp://0.0.0.0:11010"}}';

  Future<NetworkInstanceController> pumpInstance(
    WidgetTester tester, {
    InstanceTab initialTab = InstanceTab.peers,
    Signal<InstanceTab>? tab,
    Map<String, Object?>? collected,
    bool running = true,
  }) async {
    final controller = NetworkInstanceController(
      id: 'n1',
      initialTab: initialTab,
      tab: tab,
      backend: FakeBackend(
        collected: () => running ? {'n1': collected ?? _instance} : {},
      ),
    );
    addTearDown(controller.dispose);
    await pumpApp(
      tester,
      NetworkInstancePage(
        id: 'n1',
        initialTab: initialTab,
        tab: tab,
        controller: controller,
      ),
    );
    await tester.runAsync(controller.refresh);
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('lists this device first, then the peers', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpInstance(tester);

    expect(find.text('me'), findsOneWidget);
    expect(find.text('peer-b'), findsOneWidget);
    expect(
      tester.getRect(find.text('me')).top,
      lessThan(tester.getRect(find.text('peer-b')).top),
    );
    // Both virtual address families are selectable.
    expect(find.widgetWithText(SelectableText, '10.144.0.1'), findsOneWidget);
    expect(find.widgetWithText(SelectableText, '10.144.0.2'), findsOneWidget);
    expect(find.widgetWithText(SelectableText, 'fd00::2'), findsOneWidget);
    // One badge per protocol, and the identity and security tags.
    expect(find.text('TCP'), findsOneWidget);
    expect(find.text(strings.peerCredential), findsOneWidget);
    expect(find.text(strings.peerKeyVerified), findsOneWidget);
  });

  testWidgets('peer rows stay stable until their instance data changes', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    final payload = jsonDecode(jsonEncode(_instance)) as Map<String, Object?>;
    final controller = await pumpInstance(tester, collected: payload);
    final row = find.widgetWithText(PeerCard, 'peer-b');
    final first = tester.widget<PeerCard>(row);
    final cards = controller.peerCards.peek();

    await tester.runAsync(controller.refresh);
    await tester.pumpAndSettle();
    expect(controller.peerCards.peek(), same(cards));
    expect(tester.widget<PeerCard>(row), same(first));

    await tester.runAsync(
      () => refreshInstances(
        FakeBackend(collected: () => {'n1': payload, 'n2': _instance}),
      ),
    );
    await tester.pumpAndSettle();
    expect(controller.peerCards.peek(), same(cards));

    final pair =
        (payload['peer_route_pairs'] as List<Object?>).single
            as Map<String, Object?>;
    (pair['route'] as Map<String, Object?>)['hostname'] = 'renamed-peer';
    await tester.runAsync(controller.refresh);
    await tester.pumpAndSettle();
    expect(find.text('peer-b'), findsNothing);
    expect(find.text('renamed-peer'), findsOneWidget);
    expect(controller.peerCards.peek(), isNot(same(cards)));
  });

  testWidgets('hides Edit FAB on Logs tab and offers AppBar Edit action', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    var edits = 0;
    final controller = NetworkInstanceController(
      id: 'n1',
      backend: FakeBackend(collected: () => {'n1': _instance}),
    );
    addTearDown(controller.dispose);
    await pumpApp(
      tester,
      NetworkInstancePage(
        id: 'n1',
        controller: controller,
        onEdit: () => edits++,
      ),
    );
    await tester.runAsync(controller.refresh);
    await tester.pumpAndSettle();

    expect(find.byType(M3EFab), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byTooltip(strings.commonEdit),
      ),
      findsNothing,
    );

    await tester.tap(find.text(strings.networkLogs));
    await tester.pumpAndSettle();

    expect(find.byType(M3EFab), findsNothing);
    final appBarEdit = find.descendant(
      of: find.byType(AppBar),
      matching: find.byTooltip(strings.commonEdit),
    );
    expect(appBarEdit, findsOneWidget);

    await tester.tap(appBarEdit);
    await tester.pump();
    expect(edits, 1);
  });

  testWidgets('a network that is not running says so', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpInstance(tester, running: false);

    expect(find.text(strings.networkNotRunning), findsOneWidget);
  });

  testWidgets('a peer shows one chip per protocol, however many connections', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    final payload = jsonDecode(jsonEncode(_instance)) as Map<String, Object?>;
    final pair =
        (payload['peer_route_pairs'] as List<Object?>).single
            as Map<String, Object?>;
    final peer = pair['peer'] as Map<String, Object?>;
    final connection =
        (peer['conns'] as List<Object?>).single as Map<String, Object?>;
    peer['conns'] = <Map<String, Object?>>[
      for (var index = 0; index < 3; index++)
        {
          ...connection,
          'tunnel': {'tunnel_type': 'tcp'},
        },
      {
        ...connection,
        'tunnel': {'tunnel_type': 'quic'},
      },
    ];
    await pumpInstance(tester, collected: payload);

    expect(find.text('TCP'), findsOneWidget);
    expect(find.text('QUIC'), findsOneWidget);

    final colors = Theme.of(tester.element(find.text('TCP'))).colorScheme;
    final chip = tester.widget<Badge>(
      find.ancestor(of: find.text('TCP'), matching: find.byType(Badge)),
    );
    expect(chip.backgroundColor, colors.secondaryContainer);
    expect(chip.textColor, colors.onSecondaryContainer);
  });

  testWidgets('a truncated hostname can be revealed, a short one cannot', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    final longHost = 'host-${'x' * 80}';
    final myself = {
      ...(_instance['my_node_info']! as Map<String, Object?>),
      'hostname': longHost,
    };
    await pumpInstance(
      tester,
      collected: {..._instance, 'my_node_info': myself},
    );

    expect(find.byTooltip(longHost), findsOneWidget);
    expect(find.byTooltip('peer-b'), findsNothing);
  });

  testWidgets('a truncated summary can be revealed, a short one cannot', (
    tester,
  ) async {
    const long =
        '{"time":"2024-01-01T00:00:04Z","event":{"PeerConnAdded":{"peer_id":"7",'
        '"tunnel":{"remote_addr":{"url":"tcp://a-rather-long-hostname-for-'
        'wrapping.example.com:11010"},"tunnel_type":"tcp"}}}}';
    await tester.runAsync(seedNetworks);
    seedInstanceLogs('n1', [LogEntry.parse(long), LogEntry.parse(peer)]);
    addTearDown(() => clearInstanceLogs('n1'));
    await pumpInstance(tester, initialTab: InstanceTab.logs);

    expect(
      find.byTooltip(formatLogSummary(LogEntry.parse(long), strings)),
      findsOneWidget,
    );
    expect(
      find.byTooltip(formatLogSummary(LogEntry.parse(peer), strings)),
      findsNothing,
    );
  });

  testWidgets('an instance without peers has its own empty state', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpInstance(tester, collected: const {'running': true});

    expect(find.text(strings.networkNoPeers), findsOneWidget);
  });

  testWidgets('a deleted network shows the not-found state', (tester) async {
    await tester.runAsync(seedNetworks);
    final controller = NetworkInstanceController(
      id: 'gone',
      backend: FakeBackend(),
    );
    addTearDown(controller.dispose);
    await pumpApp(
      tester,
      NetworkInstancePage(id: 'gone', controller: controller),
    );

    expect(find.text(strings.networkMissing), findsWidgets);
    expect(find.text(strings.commonGoBack), findsOneWidget);
  });

  testWidgets('deleting the open network shows the not-found state', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpInstance(tester);
    expect(find.text(strings.networkMissing), findsNothing);

    await tester.runAsync(() => saved.deleteNetwork('n1'));
    await tester.pumpAndSettle();

    expect(find.text(strings.networkMissing), findsWidgets);
    expect(find.byType(TabBar), findsNothing);
  });

  testWidgets('the requested tab opens with the localized summaries', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    seedInstanceLogs('n1', [
      LogEntry.parse(version),
      LogEntry.parse(peer),
      LogEntry.parse(tun),
      LogEntry.parse(listener),
    ]);
    addTearDown(() => clearInstanceLogs('n1'));
    await pumpInstance(tester, initialTab: InstanceTab.logs);

    expect(find.text(strings.logPeerAdded('2')), findsOneWidget);
    expect(find.text(strings.logTunDeviceError('none')), findsOneWidget);
    expect(find.text('me'), findsNothing);
  });

  testWidgets('the chips filter by category and wrap on a narrow screen', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    seedInstanceLogs('n1', [
      LogEntry.parse(version),
      LogEntry.parse(peer),
      LogEntry.parse(tun),
      LogEntry.parse(listener),
    ]);
    addTearDown(() => clearInstanceLogs('n1'));
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpInstance(tester, initialTab: InstanceTab.logs);

    expect(find.text('${strings.networkFilterAll} 4'), findsOneWidget);
    expect(find.text('${strings.networkFilterErrors} 2'), findsOneWidget);
    expect(find.text('${strings.networkPeers} 1'), findsOneWidget);
    // Wrapped onto more than one row.
    expect(
      tester.getRect(find.text('${strings.networkFilterAll} 4')).top,
      lessThan(
        tester.getRect(find.text('${strings.networkFilterConnections} 1')).top,
      ),
    );

    await tester.tap(find.text('${strings.networkFilterErrors} 2'));
    await tester.pumpAndSettle();

    expect(find.text(strings.logTunDeviceError('none')), findsOneWidget);
    expect(find.text(strings.logPeerAdded('2')), findsNothing);
  });

  testWidgets('an entry expands into its details', (tester) async {
    await tester.runAsync(seedNetworks);
    seedInstanceLogs('n1', [LogEntry.parse(peer)]);
    addTearDown(() => clearInstanceLogs('n1'));
    await pumpInstance(tester, initialTab: InstanceTab.logs);

    expect(find.byTooltip(strings.logCopyJson), findsNothing);
    final chip = find.widgetWithText(
      FilterChip,
      '${strings.networkFilterAll} 1',
    );
    final chipBefore = tester.widget<FilterChip>(chip);

    await tester.tap(find.text(strings.logPeerAdded('2')));
    await tester.pumpAndSettle();

    expect(find.text('event'), findsOneWidget);
    // Opening one entry rebuilds the list, not the chips above it.
    expect(
      identical(tester.widget<FilterChip>(chip), chipBefore),
      isTrue,
      reason: 'expanding an entry rebuilt the filter chips',
    );
    expect(find.byTooltip(strings.logCopyJson), findsOneWidget);
    expect(find.text('PeerAdded'), findsOneWidget);
  });

  testWidgets('the route tab and the tab controller stay in sync both ways', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    seedInstanceLogs('n1', [LogEntry.parse(peer)]);
    addTearDown(() => clearInstanceLogs('n1'));
    final tab = signal(InstanceTab.logs);
    addTearDown(tab.dispose);
    await pumpInstance(tester, tab: tab);

    expect(find.text(strings.logPeerAdded('2')), findsOneWidget);

    await tester.tap(find.text(strings.networkPeers));
    await tester.pumpAndSettle();
    expect(tab.value, InstanceTab.peers);
    expect(find.text(strings.logPeerAdded('2')), findsNothing);

    tab.value = InstanceTab.logs;
    await tester.pumpAndSettle();
    expect(find.text(strings.logPeerAdded('2')), findsOneWidget);
  });

  testWidgets('the not-found Go Back button opens the networks list', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    final controller = NetworkInstanceController(
      id: 'gone',
      backend: FakeBackend(),
    );
    addTearDown(controller.dispose);
    final router = GoRouter(
      initialLocation: '/instance',
      routes: [
        GoRoute(
          path: '/instance',
          builder: (context, state) =>
              NetworkInstancePage(id: 'gone', controller: controller),
        ),
        GoRoute(
          path: '/networks',
          builder: (context, state) =>
              const Scaffold(body: Text('networks list')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(strings.commonGoBack));
    await tester.pumpAndSettle();

    expect(find.text('networks list'), findsOneWidget);
  });

  testWidgets('a route tab signal drives the page it builds', (tester) async {
    await tester.runAsync(seedNetworks);
    final tab = signal(InstanceTab.logs);
    addTearDown(tab.dispose);

    // This page builds its own controller, which talks to the app's real
    // backend: pump bounded frames instead of waiting for it.
    await pumpApp(
      tester,
      NetworkInstancePage(id: 'n1', tab: tab),
      settle: false,
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(strings.networkNoEvents), findsOneWidget);

    await tester.tap(find.text(strings.networkPeers));
    await tester.pump(const Duration(milliseconds: 300));

    expect(tab.value, InstanceTab.peers);
  });

  testWidgets('shows the collected instance details', (tester) async {
    await tester.runAsync(seedNetworks);
    final collected = await tester.runAsync(() async {
      final raw = await File('test/fixtures/collected_instance.json')
          .readAsString();
      return jsonDecode(raw) as Map<String, Object?>;
    });
    await pumpInstance(tester, collected: collected);

    // This device first, then the peer, with their connection badges.
    expect(find.text('host-b'), findsOneWidget);
    expect(find.text('host-a'), findsOneWidget);
    expect(find.text(strings.peerLocal), findsOneWidget);
    expect(find.text('P2P'), findsOneWidget);

    // Both virtual addresses are selectable, and the peer's latency is in ms.
    expect(find.widgetWithText(SelectableText, '10.144.0.2'), findsOneWidget);
    expect(find.widgetWithText(SelectableText, '10.144.0.1'), findsOneWidget);
    expect(find.text('0 ms'), findsOneWidget);

    final heights = [
      for (var index = 0; index < 2; index++)
        tester.getSize(find.byType(PeerCard).at(index)).height,
    ];
    expect(heights.first, heights.last);
    expect(heights.first, greaterThan(0));
  });

  testWidgets('the identity tags explain themselves on tap', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpInstance(
      tester,
      collected: {
        ..._instance,
        'peer_route_pairs': [
          {
            'route': {
              'peer_id': 2,
              'hostname': 'peer-b',
              'next_hop_peer_id': 3,
              'stun_info': {'udp_nat_type': 'PortRestricted'},
            },
            'peer': {
              'conns': [
                {
                  'peer_identity_type': 'SharedNode',
                  'secure_auth_level': 'NetworkSecretConfirmed',
                  'tunnel': {'tunnel_type': 'tcp'},
                  'stats': {'latency_us': '5000'},
                },
              ],
            },
          },
        ],
      },
    );

    expect(find.byTooltip(strings.peerSharedNodeDescription), findsOneWidget);
    expect(
      find.byTooltip(strings.peerSecretVerifiedDescription),
      findsOneWidget,
    );
    // Tapping the tag explains it, rather than only wiring a Tooltip up.
    expect(find.text(strings.peerSecretVerifiedDescription), findsNothing);

    await tester.tap(find.text(strings.peerSecretVerified));
    await tester.pumpAndSettle();

    expect(find.text(strings.peerSecretVerifiedDescription), findsOneWidget);
  });

  testWidgets('a new entry arrives at the top, and back-to-top returns there', (
    tester,
  ) async {
    // One summary is long enough to wrap, so the tiles differ in height.
    const long =
        '{"time":"2024-01-01T00:00:04Z","event":{"PeerConnAdded":{"peer_id":"7",'
        '"tunnel":{"remote_addr":{"url":"tcp://a-rather-long-hostname-for-wrapping'
        '.example.com:11010"},"tunnel_type":"tcp"}}}}';
    await tester.runAsync(seedNetworks);
    final versions = List.generate(30, (i) => LogEntry.parse(version));
    final initialLogs = [
      LogEntry.parse(peer),
      LogEntry.parse(long),
      ...versions,
    ];
    // Newest first: the peer joins after the thirty connections.
    seedInstanceLogs('n1', initialLogs);
    addTearDown(() => clearInstanceLogs('n1'));
    await pumpInstance(tester, initialTab: InstanceTab.logs);

    final connection = strings.logConnectionError('none', 'none', 'none');
    expect(
      tester.getRect(find.text(strings.logPeerAdded('2'))).top,
      lessThan(tester.getRect(find.text(connection).first).top),
    );

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    final viewed = find.text(connection).first;
    final before = tester.getRect(viewed);

    seedInstanceLogs('n1', [
      LogEntry.parse(
        '{"time":"2024-01-01T00:00:09Z","event":{"PeerAdded":"9"}}',
      ),
      ...initialLogs,
    ]);
    await tester.pumpAndSettle();

    // Newer entries are laid out above the viewed one, so it does not move.
    expect(tester.getRect(viewed), before);
    expect(find.text(strings.logPeerAdded('9')), findsNothing);

    await tester.tap(find.byTooltip(strings.logBackToTop));
    await tester.pumpAndSettle();

    expect(
      tester.getRect(find.text(strings.logPeerAdded('9'))).top,
      lessThan(tester.getRect(find.text(connection).first).top),
    );

    // The very top, with entries of different heights.
    final position = tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          ),
        )
        .position;
    expect(position.pixels, position.minScrollExtent);
  });

  testWidgets('edit fab invokes onEdit callback when provided', (tester) async {
    await tester.runAsync(seedNetworks);
    var edited = 0;
    final controller = NetworkInstanceController(
      id: 'n1',
      backend: FakeBackend(collected: () => {'n1': _instance}),
    );
    addTearDown(controller.dispose);
    await pumpApp(
      tester,
      NetworkInstancePage(
        id: 'n1',
        controller: controller,
        onEdit: () => edited++,
      ),
    );
    await tester.runAsync(controller.refresh);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(strings.commonEdit));
    await tester.pumpAndSettle();

    expect(edited, 1);
  });

  testWidgets('surfaces error_msg on a failed instance', (tester) async {
    await tester.runAsync(seedNetworks);
    await pumpInstance(
      tester,
      collected: {
        'running': false,
        'error_msg': 'Address already in use (os error 98)',
      },
    );

    expect(find.text(strings.cardFailed), findsOneWidget);
    expect(find.text('Address already in use (os error 98)'), findsOneWidget);
  });

  testWidgets('hides unmatched credentials section when network has none', (
    tester,
  ) async {
    await tester.runAsync(seedNetworks);
    await pumpInstance(tester);

    expect(find.text(strings.credentialUnmatchedSection), findsNothing);
    expect(find.byType(UnmatchedCredentialCard), findsNothing);
  });

  testWidgets(
    'shows matched lease menu and pending/expired credential section flows',
    (tester) async {
      final fixedNow = DateTime.utc(2026, 12, 23, 12, 0);
      final nowUnix = fixedNow.millisecondsSinceEpoch ~/ 1000;
      final onlineSecret = base64.encode(List<int>.filled(32, 81));
      final onlinePub = (await tester.runAsync(
        () => derivePublicKey(onlineSecret),
      ))!;
      final pendingSecret = base64.encode(List<int>.filled(32, 82));
      final expiredSecret = base64.encode(List<int>.filled(32, 83));

      await tester.runAsync(
        () => seedWith({
          'n1': Network()
            ..networkName = 'alpha'
            ..managedCredentials = [
              ManagedCredential(
                id: 'online-guest',
                secret: onlineSecret,
                expiryUnix: nowUnix + 2 * 3600,
              ),
              ManagedCredential(
                id: 'pending-guest',
                secret: pendingSecret,
                expiryUnix: nowUnix + 45 * 60,
                reusable: false,
                allowRelay: true,
                groups: ['visitors'],
              ),
              ManagedCredential(
                id: 'expired-guest',
                secret: expiredSecret,
                expiryUnix: nowUnix - 120,
              ),
            ],
        }),
      );

      final collected = {
        'running': true,
        'my_node_info': {
          'peer_id': 1,
          'hostname': 'me',
          'version': '2.7.0',
          'stun_info': {'udp_nat_type': 'FullCone'},
          'virtual_ipv4': {
            'address': {'addr': (10 << 24) | (144 << 16) | 1},
          },
        },
        'peer_route_pairs': [
          {
            'route': {
              'peer_id': 2,
              'hostname': 'peer-guest',
              'next_hop_peer_id': 2,
            },
            'peer': {
              'conns': [
                {
                  'peer_identity_type': 'Credential',
                  'secure_auth_level': 'PeerVerified',
                  'noise_remote_static_pubkey': onlinePub,
                  'tunnel': {'tunnel_type': 'tcp'},
                },
              ],
            },
          },
        ],
      };

      final controller = NetworkInstanceController(
        id: 'n1',
        backend: FakeBackend(collected: () => {'n1': collected}),
        clock: () => fixedNow,
      );
      addTearDown(controller.dispose);
      await pumpApp(
        tester,
        NetworkInstancePage(id: 'n1', controller: controller),
      );
      await tester.runAsync(controller.refresh);
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();

      expect(
        find.text(strings.peerLeaseRemaining('online-guest', '2h')),
        findsOneWidget,
      );
      expect(find.text(strings.credentialUnmatchedSection), findsOneWidget);
      expect(find.byType(UnmatchedCredentialCard), findsNWidgets(2));
      expect(find.text(strings.credentialStatusPending), findsOneWidget);
      expect(find.text(strings.credentialStatusExpired), findsOneWidget);

      Future<void> confirmAndWait(Finder button) async {
        await saving(tester, () async {
          await tester.tap(button);
          final deadline = DateTime.now().add(const Duration(seconds: 5));
          await pumpEventQueue();
          while (controller.updatingCredentials.peek() &&
              DateTime.now().isBefore(deadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 1));
          }
        });
      }

      // Renew online guest with +1h preset.
      await tester.tap(find.byTooltip(strings.cardMoreOptions('online-guest')));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => tester.tap(find.text(strings.credentialRenew)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.credentialRenewPreset1h).first);
      await tester.pumpAndSettle();
      await confirmAndWait(find.text(strings.credentialRenewConfirm));
      expect(controller.updatingCredentials.value, isFalse);
      expect(
        find.text(strings.peerLeaseRemaining('online-guest', '3h')),
        findsOneWidget,
      );

      // Edit permissions on pending guest.
      await tapVisible(
        tester,
        find.byTooltip(strings.cardMoreOptions('pending-guest')),
      );
      await tester.runAsync(
        () => tester.tap(find.text(strings.credentialEditPermissions)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(field(strings.credentialGroups), 'team\ndev');
      await tester.enterText(
        field(strings.credentialAllowedProxyCidrs),
        '192.168.1.0/24',
      );
      await confirmAndWait(find.text(strings.commonSave));
      final pending = (await persisted('n1')).managedCredentials
          .firstWhere((c) => c.id == 'pending-guest');
      expect(pending.groups, ['team', 'dev']);
      expect(pending.allowedProxyCidrs, ['192.168.1.0/24']);

      // Renew expired guest with custom duration (2 days).
      await tapVisible(
        tester,
        find.byTooltip(strings.cardMoreOptions('expired-guest')),
      );
      await tester.runAsync(
        () => tester.tap(find.text(strings.credentialRenew)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.credentialRenewCustom).first);
      await tester.pumpAndSettle();
      await tester.enterText(field(strings.credentialRenewCustomAmount), '2');
      await tester.tap(find.text(strings.credentialRenewUnitDays).first);
      await tester.pumpAndSettle();
      await confirmAndWait(find.text(strings.credentialRenewConfirm));
      final renewedExpired = (await persisted('n1')).managedCredentials
          .firstWhere((c) => c.id == 'expired-guest');
      expect(renewedExpired.expiryUnix, nowUnix + 2 * 86400);

      // Remove both unmatched credentials; bottom section disappears.
      for (final id in ['pending-guest', 'expired-guest']) {
        await tapVisible(tester, find.byTooltip(strings.cardMoreOptions(id)));
        await tester.runAsync(
          () => tester.tap(find.text(strings.credentialRevoke)),
        );
        await tester.pumpAndSettle();
        await confirmAndWait(
          find.widgetWithText(FilledButton, strings.credentialRevoke),
        );
      }

      expect(find.text(strings.credentialUnmatchedSection), findsNothing);
      expect(find.byType(UnmatchedCredentialCard), findsNothing);
    },
  );

  testWidgets(
    'app bar has no guest QR action; credential menu routes to existing guest QR',
    (tester) async {
      final secret = base64.encode(List<int>.filled(32, 91));
      final pub = (await tester.runAsync(() => derivePublicKey(secret)))!;
      final nowUnix = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      await tester.runAsync(
        () => seedWith({
          'n1': Network()
            ..networkName = 'alpha'
            ..listeners = ['tcp://198.51.100.7:11010']
            ..secureMode = SecureMode(
              enabled: true,
              localPrivateKey: base64.encode(List<int>.filled(32, 93)),
              localPublicKey: base64.encode(List<int>.filled(32, 92)),
            )
            ..managedCredentials = [
              ManagedCredential(
                id: 'guest-menu-qr',
                secret: secret,
                expiryUnix: nowUnix + 3600,
              ),
            ],
        }),
      );

      final collected = {
        'running': true,
        'my_node_info': {
          'peer_id': 1,
          'hostname': 'me',
          'version': '2.7.0',
          'stun_info': {'udp_nat_type': 'FullCone'},
          'virtual_ipv4': {
            'address': {'addr': (10 << 24) | (144 << 16) | 1},
          },
        },
        'peer_route_pairs': [
          {
            'route': {
              'peer_id': 2,
              'hostname': 'peer-guest',
              'next_hop_peer_id': 2,
            },
            'peer': {
              'conns': [
                {
                  'peer_identity_type': 'Credential',
                  'secure_auth_level': 'PeerVerified',
                  'noise_remote_static_pubkey': pub,
                  'tunnel': {'tunnel_type': 'tcp'},
                },
              ],
            },
          },
        ],
      };

      final controller = NetworkInstanceController(
        id: 'n1',
        backend: FakeBackend(collected: () => {'n1': collected}),
      );
      addTearDown(controller.dispose);
      final router = GoRouter(
        initialLocation: '/instance',
        routes: [
          GoRoute(
            path: '/instance',
            builder: (context, state) =>
                NetworkInstancePage(id: 'n1', controller: controller),
          ),
          GoRoute(
            path: shareSendRoutePattern,
            builder: (context, state) => QrShareSendPage(
              kind: ShareKind.network,
              ids: shareSendIds(state.pathParameters['id']),
              initialMode: state.uri.queryParameters['mode'] == 'guest'
                  ? ShareMode.guest
                  : ShareMode.member,
              initialCredentialId: state.uri.queryParameters['credential'],
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      );
      await tester.runAsync(controller.refresh);
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();

      // AppBar stays clean with no duplicate QR action even when secureMode is on.
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip(strings.cardShareQr),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip(strings.credentialShowQr),
        ),
        findsNothing,
      );

      // Credential context menu routes straight to the existing guest QR.
      await tester.tap(
        find.byTooltip(strings.cardMoreOptions('guest-menu-qr')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.credentialShowQr));
      await tester.pumpAndSettle();

      expect(find.byType(QrShareSendPage), findsOneWidget);
      expect(
        find.text(strings.shareGuestExistingBanner('guest-menu-qr')),
        findsOneWidget,
      );
      expect((await persisted('n1')).managedCredentials, hasLength(1));
    },
  );

  testWidgets(
    '2s peer metric updates skip outer scroll view and unmatched credentials, and updatingCredentials skips non-lease peer cards',
    (tester) async {
      final fixedNow = DateTime.utc(2026, 1, 1, 12);
      final onlineSecret = generatePrivateKey();
      final pendingSecret = generatePrivateKey();
      final onlinePub = (await tester.runAsync(
        () => derivePublicKey(onlineSecret),
      ))!;
      final net = seededNetwork()
        ..managedCredentials = [
          ManagedCredential(
            id: 'online-guest',
            secret: onlineSecret,
            expiryUnix:
                fixedNow.add(const Duration(hours: 2)).millisecondsSinceEpoch ~/
                1000,
          ),
          ManagedCredential(
            id: 'pending-guest',
            secret: pendingSecret,
            expiryUnix:
                fixedNow.add(const Duration(hours: 4)).millisecondsSinceEpoch ~/
                1000,
          ),
        ];
      await tester.runAsync(() => seedWith({'n1': net}));

      var latencyUs = '5000';
      var rxBytes = 100;
      var failCollect = false;
      Completer<void>? patchStarted;
      Completer<void>? patchGate;
      final backend = _BlockingPatchBackend(
        onPatch: () {
          patchStarted?.complete();
          return patchGate?.future ?? Future<void>.value();
        },
        collected: () {
          if (failCollect) throw StateError('transient refresh failure');
          return {
            'running': true,
            'my_node_info': {
              'peer_id': 1,
              'hostname': 'me',
              'virtual_ipv4': {
                'address': {'addr': (10 << 24) | (144 << 16) | 1},
              },
            },
            'peer_route_pairs': [
              {
                'route': {
                  'peer_id': 2,
                  'hostname': 'peer-plain',
                  'next_hop_peer_id': 2,
                },
                'peer': {
                  'conns': [
                    {
                      'tunnel': {'tunnel_type': 'tcp'},
                      'stats': {'latency_us': latencyUs, 'rx_bytes': rxBytes},
                    },
                  ],
                },
              },
              {
                'route': {
                  'peer_id': 3,
                  'hostname': 'peer-guest',
                  'next_hop_peer_id': 3,
                },
                'peer': {
                  'conns': [
                    {
                      'peer_identity_type': 'Credential',
                      'secure_auth_level': 'PeerVerified',
                      'noise_remote_static_pubkey': onlinePub,
                      'tunnel': {'tunnel_type': 'tcp'},
                    },
                  ],
                },
              },
            ],
          };
        },
      );
      final controller = NetworkInstanceController(
        id: 'n1',
        backend: backend,
        clock: () => fixedNow,
      );
      addTearDown(controller.dispose);
      await pumpApp(
        tester,
        NetworkInstancePage(id: 'n1', controller: controller),
      );
      await tester.runAsync(controller.refresh);
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();

      final scrollBefore = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      final unmatchedBefore = controller.unmatchedCredentials.peek();
      final unmatchedHeaderBefore = tester.widget<Text>(
        find.text(strings.credentialUnmatchedSection),
      );
      final unmatchedCardBefore = tester.widget<UnmatchedCredentialCard>(
        find.byType(UnmatchedCredentialCard),
      );

      // Simulate a 2s peer metric update with unmatched credentials unchanged.
      latencyUs = '12000';
      rxBytes = 5000;
      await tester.runAsync(controller.refresh);
      await tester.pump();

      expect(find.text('12 ms'), findsOneWidget);
      expect(
        identical(
          tester.widget<CustomScrollView>(find.byType(CustomScrollView)),
          scrollBefore,
        ),
        isTrue,
      );
      expect(
        identical(controller.unmatchedCredentials.peek(), unmatchedBefore),
        isTrue,
      );
      expect(
        identical(
          tester.widget<Text>(find.text(strings.credentialUnmatchedSection)),
          unmatchedHeaderBefore,
        ),
        isTrue,
      );
      expect(
        identical(
          tester.widget<UnmatchedCredentialCard>(
            find.byType(UnmatchedCredentialCard),
          ),
          unmatchedCardBefore,
        ),
        isTrue,
      );

      // Hold a credential update in flight inside runAsync so Completer
      // continuations stay in the real zone. Snapshotting once patchConfig
      // starts and letting the follow-up refresh fail isolates the
      // updatingCredentials true -> false toggle from saved-network churn.
      late Future<bool> renewFuture;
      await tester.runAsync(() async {
        patchStarted = Completer<void>();
        patchGate = Completer<void>();
        renewFuture = controller.renewCredential(
          'online-guest',
          const Duration(hours: 1),
        );
        await patchStarted!.future.timeout(const Duration(seconds: 2));
        await pumpEventQueue();
      });
      await tester.pump();

      expect(controller.updatingCredentials.peek(), isTrue);
      final selfCardBusy = tester.widget<PeerCard>(
        find.widgetWithText(PeerCard, 'me'),
      );
      final plainPeerCardBusy = tester.widget<PeerCard>(
        find.widgetWithText(PeerCard, 'peer-plain'),
      );
      final leasePeerCardBusy = tester.widget<PeerCard>(
        find.widgetWithText(PeerCard, 'peer-guest'),
      );
      final unmatchedCardBusy = tester.widget<UnmatchedCredentialCard>(
        find.byType(UnmatchedCredentialCard),
      );
      expect(leasePeerCardBusy.leaseActionsBusy, isTrue);
      expect(unmatchedCardBusy.busy, isTrue);

      failCollect = true;
      await tester.runAsync(() async {
        patchGate!.complete();
        await renewFuture;
        await pumpEventQueue();
      });
      await tester.pump();

      expect(controller.updatingCredentials.peek(), isFalse);
      expect(
        identical(
          tester.widget<CustomScrollView>(find.byType(CustomScrollView)),
          scrollBefore,
        ),
        isTrue,
      );
      expect(
        identical(
          tester.widget<PeerCard>(find.widgetWithText(PeerCard, 'me')),
          selfCardBusy,
        ),
        isTrue,
      );
      expect(
        identical(
          tester.widget<PeerCard>(find.widgetWithText(PeerCard, 'peer-plain')),
          plainPeerCardBusy,
        ),
        isTrue,
      );
      expect(
        identical(
          tester.widget<PeerCard>(find.widgetWithText(PeerCard, 'peer-guest')),
          leasePeerCardBusy,
        ),
        isFalse,
      );
      expect(
        identical(
          tester.widget<UnmatchedCredentialCard>(
            find.byType(UnmatchedCredentialCard),
          ),
          unmatchedCardBusy,
        ),
        isFalse,
      );
      expect(
        tester
            .widget<PeerCard>(find.widgetWithText(PeerCard, 'peer-guest'))
            .leaseActionsBusy,
        isFalse,
      );
      expect(
        tester
            .widget<UnmatchedCredentialCard>(
              find.byType(UnmatchedCredentialCard),
            )
            .busy,
        isFalse,
      );
    },
  );

  testWidgets(
    'toggling one log entry rebuilds only that tile and not LogEntryList or siblings',
    (tester) async {
      await tester.runAsync(seedNetworks);
      seedInstanceLogs('n1', [LogEntry.parse(version), LogEntry.parse(peer)]);
      addTearDown(() => clearInstanceLogs('n1'));
      final controller = await pumpInstance(
        tester,
        initialTab: InstanceTab.logs,
      );

      final listBefore = tester.widget<LogEntryList>(find.byType(LogEntryList));
      final tilesBefore = tester
          .widgetList<LogEntryTile>(find.byType(LogEntryTile))
          .toList();
      expect(tilesBefore, hasLength(2));

      final firstEntry = tilesBefore[0].entry;
      controller.toggleExpanded(firstEntry);
      await tester.pump();

      final listAfter = tester.widget<LogEntryList>(find.byType(LogEntryList));
      final tilesAfter = tester
          .widgetList<LogEntryTile>(find.byType(LogEntryTile))
          .toList();
      expect(identical(listAfter, listBefore), isTrue);
      expect(identical(tilesAfter[0], tilesBefore[0]), isFalse);
      expect(tilesAfter[0].expanded, isTrue);
      expect(identical(tilesAfter[1], tilesBefore[1]), isTrue);

      // Direct signal write also updates only the targeted tile.
      controller.expanded.value = {firstEntry.raw, tilesAfter[1].entry.raw};
      await tester.pump();
      final tilesDirect = tester
          .widgetList<LogEntryTile>(find.byType(LogEntryTile))
          .toList();
      expect(
        identical(
          tester.widget<LogEntryList>(find.byType(LogEntryList)),
          listBefore,
        ),
        isTrue,
      );
      expect(identical(tilesDirect[0], tilesAfter[0]), isTrue);
      expect(identical(tilesDirect[1], tilesAfter[1]), isFalse);
      expect(tilesDirect[1].expanded, isTrue);
    },
  );
}

class _BlockingPatchBackend extends FakeBackend {
  _BlockingPatchBackend({
    required this.onPatch,
    required Map<String, Object?> Function() collected,
  }) : super(collected: () => {'n1': collected()});

  final Future<void> Function() onPatch;

  @override
  Future<void> patchConfig(String id, Network previous, Network next) async {
    await onPatch();
    await super.patchConfig(id, previous, next);
  }
}

/// The EasyTier information of one running instance with one peer.
final Map<String, Object?> _instance = {
  'running': true,
  'my_node_info': {
    'peer_id': 1,
    'hostname': 'me',
    'version': '2.7.0',
    'stun_info': {'udp_nat_type': 'FullCone'},
    'virtual_ipv4': {
      'address': {'addr': (10 << 24) | (144 << 16) | 1},
    },
  },
  'peer_route_pairs': [
    {
      'route': {
        'peer_id': 2,
        'hostname': 'peer-b',
        'next_hop_peer_id': 2,
        'ipv4_addr': {
          'address': {'addr': (10 << 24) | (144 << 16) | 2},
        },
        'ipv6_addr': 'fd00::2/64',
        'stun_info': {'udp_nat_type': 'PortRestricted'},
      },
      'peer': {
        'conns': [
          {
            'peer_identity_type': 'Credential',
            'secure_auth_level': 'PeerVerified',
            'tunnel': {'tunnel_type': 'tcp'},
            'stats': {'latency_us': '5000'},
          },
        ],
      },
    },
  ],
};
