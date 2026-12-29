import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals.dart';
import 'package:yukari/controllers/networks/acl_stats_controller.dart';
import 'package:yukari/controllers/networks/network_instance_controller.dart';
import 'package:yukari/pages/networks/acl/acl_conn_track_section.dart';
import 'package:yukari/pages/networks/acl/acl_rule_hit_badge.dart';
import 'package:yukari/pages/networks/acl/acl_stats_chains_section.dart';
import 'package:yukari/pages/networks/acl/acl_stats_overview_strip.dart';
import 'package:yukari/pages/networks/acl/acl_stats_page.dart';
import 'package:yukari/pages/networks/network_instance_page.dart';
import 'package:yukari/signals/instances.dart' as running;
import 'package:yukari/utils/acl_stats_matcher.dart';
import 'package:yukari_core/models/models.dart';

import '../fake_backend.dart';
import '../networks_fixture.dart';
import 'network_test_support.dart';

class _CountingAclBackend extends FakeBackend {
  _CountingAclBackend({super.collected});

  int statsCalls = 0;
  Completer<AclStats?>? pending;

  @override
  Future<AclStats?> getAclStats(String id) async {
    statsCalls++;
    if (pending case final completer?) return completer.future;
    return super.getAclStats(id);
  }
}

AclConfig _sampleAcl() => AclConfig(
  chains: [
    AclChain(
      name: 'inbound_guard',
      chainType: AclChainType.inbound,
      defaultAction: AclAction.drop,
      rules: [
        AclRule(
          name: 'allow_ssh',
          priority: 200,
          protocol: AclProtocol.tcp,
          ports: ['22'],
          action: AclAction.allow,
          stateful: true,
        ),
        AclRule(
          name: 'drop_guest',
          priority: 100,
          sourceGroups: ['guest'],
          action: AclAction.drop,
        ),
      ],
    ),
  ],
);

void main() {
  useDeterministicCursor();

  testWidgets(
    'NetworkInstancePage hides shield action when network has no ACL',
    (tester) async {
      await tester.runAsync(() => seedWith({'n1': seededNetwork()}));
      final controller = NetworkInstanceController(
        id: 'n1',
        backend: FakeBackend(
          collected: () => {
            'n1': {'running': true},
          },
        ),
      );
      addTearDown(controller.dispose);

      await pumpApp(
        tester,
        NetworkInstancePage(id: 'n1', controller: controller, onEdit: () {}),
      );
      await tester.runAsync(controller.refresh);
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.shield_outlined), findsNothing);
      expect(find.byType(M3EFab), findsOneWidget);
      expect(find.byType(M3EFabMenu), findsNothing);
    },
  );

  testWidgets(
    'NetworkInstancePage hides shield action when ACL network is stopped',
    (tester) async {
      await tester.runAsync(
        () => seedWith({'n1': seededNetwork()..acl = _sampleAcl()}),
      );
      final controller = NetworkInstanceController(
        id: 'n1',
        backend: FakeBackend(collected: () => {}),
      );
      addTearDown(controller.dispose);

      await pumpApp(
        tester,
        NetworkInstancePage(id: 'n1', controller: controller, onEdit: () {}),
      );
      await tester.runAsync(controller.refresh);
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.shield_outlined), findsNothing);
    },
  );

  testWidgets(
    'shield action opens AclStatsPage, shows hits/conn_track, refreshes, and navigates to edit',
    (tester) async {
      final acl = _sampleAcl();
      await tester.runAsync(() => seedWith({'n1': seededNetwork()..acl = acl}));

      final backend = _CountingAclBackend(
        collected: () => {
          'n1': {'running': true},
        },
      );
      backend.aclStats['n1'] = AclStats(
        rules: [
          AclRuleStat(
            rule: acl.chains.single.rules[0],
            packetCount: 15,
            byteCount: 3072,
          ),
          AclRuleStat(
            rule: acl.chains.single.rules[1],
            packetCount: 0,
            byteCount: 0,
          ),
          AclRuleStat(
            rule: AclRule(
              name: 'tcp_whitelist',
              priority: 1000,
              protocol: AclProtocol.tcp,
              ports: ['443'],
              action: AclAction.allow,
            ),
            packetCount: 4,
            byteCount: 512,
          ),
        ],
        connTrack: [
          const AclConnTrackEntry(
            srcAddr: '10.144.0.2:51234',
            dstAddr: '10.144.0.1:22',
            protocol: AclProtocol.tcp,
            state: 'Established',
            packetCount: 15,
            byteCount: 3072,
          ),
        ],
      );

      var edited = 0;
      final controller = NetworkInstanceController(
        id: 'n1',
        backend: backend,
        refreshInterval: const Duration(hours: 1),
      );
      addTearDown(controller.dispose);
      addTearDown(running.initInstances);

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

      // Shield icon visible in AppBar; FAB stays a single edit M3EFab.
      expect(find.byIcon(Icons.shield_outlined), findsOneWidget);
      expect(find.byType(M3EFab), findsOneWidget);
      expect(find.byType(M3EFabMenu), findsNothing);

      await tester.tap(find.byTooltip(strings.aclStatsAction));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      expect(find.byType(AclStatsPage), findsOneWidget);
      expect(find.text('inbound_guard'), findsOneWidget);
      expect(find.text('15 pkts · 3.0 KB'), findsOneWidget);
      expect(find.text('0 pkts · 0 B'), findsOneWidget);
      expect(find.text(strings.aclStatsOtherRules), findsOneWidget);
      expect(find.text('4 pkts · 512 B'), findsOneWidget);
      expect(find.text('19'), findsOneWidget);
      expect(find.text('3.5 KB'), findsOneWidget);

      // Expand connection tracking.
      expect(find.text('10.144.0.2:51234 → 10.144.0.1:22'), findsNothing);
      await tapVisible(tester, find.text(strings.aclStatsConnTrackTitle));
      expect(find.text('10.144.0.2:51234 → 10.144.0.1:22'), findsOneWidget);
      expect(find.text(strings.aclStatsConnStateEstablished), findsOneWidget);

      // Manual refresh updates counts.
      final beforeCalls = backend.statsCalls;
      backend.aclStats['n1'] = AclStats(
        rules: [
          AclRuleStat(
            rule: acl.chains.single.rules[0],
            packetCount: 25,
            byteCount: 5120,
          ),
        ],
        connTrack: backend.aclStats['n1']!.connTrack,
      );
      await tester.tap(find.byTooltip(strings.aclStatsRefresh));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(backend.statsCalls, greaterThan(beforeCalls));
      expect(find.text('25 pkts · 5.0 KB'), findsOneWidget);

      // Edit action pops AclStatsPage and invokes onEdit.
      await tester.tap(find.byTooltip(strings.commonEdit));
      await tester.pumpAndSettle();
      expect(find.byType(AclStatsPage), findsNothing);
      expect(edited, 1);
    },
  );

  testWidgets(
    'periodic stats poll updates only changed hit badges and metrics',
    (tester) async {
      final acl = _sampleAcl();
      final net = seededNetwork()..acl = acl;
      await tester.runAsync(() => seedWith({'n1': net}));

      final backend = _CountingAclBackend();
      backend.aclStats['n1'] = AclStats(
        rules: [
          AclRuleStat(
            rule: acl.chains.single.rules[0],
            packetCount: 15,
            byteCount: 3072,
          ),
          AclRuleStat(
            rule: acl.chains.single.rules[1],
            packetCount: 4,
            byteCount: 512,
          ),
        ],
        connTrack: const [
          AclConnTrackEntry(
            srcAddr: '10.144.0.2:51234',
            dstAddr: '10.144.0.1:22',
            protocol: AclProtocol.tcp,
            state: 'Established',
            packetCount: 15,
            byteCount: 3072,
          ),
        ],
      );
      final runningInstances = signal<Map<String, Instance>>({
        'n1': Instance.fromJsonAndNetwork({'running': true}, net),
      });
      final controller = AclStatsController(
        id: 'n1',
        backend: backend,
        runningInstances: runningInstances,
        refreshInterval: const Duration(hours: 1),
      );
      addTearDown(controller.dispose);

      await pumpApp(
        tester,
        AclStatsPage(id: 'n1', controller: controller),
        settle: false,
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      final scrollBefore = tester.widget<SingleChildScrollView>(
        find.byType(SingleChildScrollView),
      );
      final stripBefore = tester.widget<AclStatsOverviewStrip>(
        find.byType(AclStatsOverviewStrip),
      );
      final chainsBefore = tester.widget<AclStatsChainsSection>(
        find.byType(AclStatsChainsSection),
      );
      final connTrackBefore = tester.widget<AclConnTrackSection>(
        find.byType(AclConnTrackSection),
      );
      final activeCountBefore = tester.widget<Text>(
        find.descendant(
          of: find.byType(AclStatsOverviewStrip),
          matching: find.text('1'),
        ),
      );
      final chainTitleBefore = tester.widget<Text>(find.text('inbound_guard'));
      final ruleSummaryBefore = tester.widget<Text>(
        find.text('To :22 · Stateful'),
      );

      // Non-manual poll increments only rule 0; connTrack count stays 1.
      backend.aclStats['n1'] = AclStats(
        rules: [
          AclRuleStat(
            rule: acl.chains.single.rules[0],
            packetCount: 25,
            byteCount: 5120,
          ),
          AclRuleStat(
            rule: acl.chains.single.rules[1],
            packetCount: 4,
            byteCount: 512,
          ),
        ],
        connTrack: backend.aclStats['n1']!.connTrack,
      );
      await tester.runAsync(controller.refresh);
      await tester.pump();

      expect(find.text('25 pkts · 5.0 KB'), findsOneWidget);
      expect(find.text('29'), findsOneWidget);
      expect(find.text('5.5 KB'), findsOneWidget);

      expect(
        identical(
          scrollBefore,
          tester.widget<SingleChildScrollView>(
            find.byType(SingleChildScrollView),
          ),
        ),
        isTrue,
        reason: 'poll must not rebuild the outer SingleChildScrollView',
      );
      expect(
        identical(
          stripBefore,
          tester.widget<AclStatsOverviewStrip>(
            find.byType(AclStatsOverviewStrip),
          ),
        ),
        isTrue,
      );
      expect(
        identical(
          chainsBefore,
          tester.widget<AclStatsChainsSection>(
            find.byType(AclStatsChainsSection),
          ),
        ),
        isTrue,
      );
      expect(
        identical(
          connTrackBefore,
          tester.widget<AclConnTrackSection>(find.byType(AclConnTrackSection)),
        ),
        isTrue,
      );
      expect(
        identical(
          activeCountBefore,
          tester.widget<Text>(
            find.descendant(
              of: find.byType(AclStatsOverviewStrip),
              matching: find.text('1'),
            ),
          ),
        ),
        isTrue,
        reason: 'unchanged active connection metric must not rebuild',
      );
      expect(
        identical(
          chainTitleBefore,
          tester.widget<Text>(find.text('inbound_guard')),
        ),
        isTrue,
      );
      expect(
        identical(
          ruleSummaryBefore,
          tester.widget<Text>(find.text('To :22 · Stateful')),
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'restarting instance shows loading indicator instead of unavailable state',
    (tester) async {
      final acl = _sampleAcl();
      final net = seededNetwork()..acl = acl;
      await tester.runAsync(() => seedWith({'n1': net}));

      final backend = _CountingAclBackend();
      backend.aclStats['n1'] = const AclStats();
      final runningInstances = signal<Map<String, Instance>>({
        'n1': Instance.fromJsonAndNetwork({'running': true}, net),
      });
      final controller = AclStatsController(
        id: 'n1',
        backend: backend,
        runningInstances: runningInstances,
        refreshInterval: const Duration(hours: 1),
      );
      addTearDown(controller.dispose);

      await pumpApp(
        tester,
        AclStatsPage(id: 'n1', controller: controller),
        settle: false,
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.text('inbound_guard'), findsOneWidget);

      runningInstances.value = const {};
      await tester.pump();
      expect(find.text(strings.networkNotRunning), findsOneWidget);

      final completer = Completer<AclStats?>();
      backend.pending = completer;
      runningInstances.value = {
        'n1': Instance.fromJsonAndNetwork({'running': true}, net),
      };
      await tester.pump();
      expect(find.byType(M3ELoadingIndicator), findsOneWidget);
      expect(find.text(strings.aclStatsUnavailableTitle), findsNothing);

      completer.complete(const AclStats());
      backend.pending = null;
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.text('inbound_guard'), findsOneWidget);
    },
  );

  testWidgets(
    'identical poll triggers zero rebuilds and single-rule increment skips sibling badges, unmatched section, and expanded connTrack',
    (tester) async {
      final acl = _sampleAcl();
      final net = seededNetwork()..acl = acl;
      await tester.runAsync(() => seedWith({'n1': net}));

      final unmatchedRule = AclRule(
        name: 'tcp_whitelist',
        priority: 1000,
        protocol: AclProtocol.tcp,
        ports: ['443'],
        action: AclAction.allow,
      );
      final connEntries = const [
        AclConnTrackEntry(
          srcAddr: '10.144.0.2:51234',
          dstAddr: '10.144.0.1:22',
          protocol: AclProtocol.tcp,
          state: 'Established',
          packetCount: 19,
          byteCount: 4096,
        ),
      ];
      final backend = _CountingAclBackend();
      AclStats makeStats(int rule0Packets, int rule0Bytes) => AclStats(
        rules: [
          AclRuleStat(
            rule: acl.chains.single.rules[0].copy(),
            packetCount: rule0Packets,
            byteCount: rule0Bytes,
          ),
          AclRuleStat(
            rule: acl.chains.single.rules[1].copy(),
            packetCount: 4,
            byteCount: 512,
          ),
          AclRuleStat(
            rule: unmatchedRule.copy(),
            packetCount: 7,
            byteCount: 1024,
          ),
        ],
        connTrack: List<AclConnTrackEntry>.of(connEntries),
      );
      backend.aclStats['n1'] = makeStats(15, 3072);

      final runningInstances = signal<Map<String, Instance>>({
        'n1': Instance.fromJsonAndNetwork({'running': true}, net),
      });
      final controller = AclStatsController(
        id: 'n1',
        backend: backend,
        runningInstances: runningInstances,
        refreshInterval: const Duration(hours: 1),
      );
      controller.toggleConnTrack();
      addTearDown(controller.dispose);

      await pumpApp(
        tester,
        AclStatsPage(id: 'n1', controller: controller),
        settle: false,
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      var statsEmits = 0;
      final stop = effect(() {
        controller.stats.value;
        statsEmits++;
      });
      addTearDown(stop);
      statsEmits = 0;

      final badge0Before = tester.widget<Badge>(
        find.ancestor(
          of: find.text('15 pkts · 3.0 KB'),
          matching: find.byType(Badge),
        ),
      );
      final badge1Before = tester.widget<Badge>(
        find.ancestor(
          of: find.text('4 pkts · 512 B'),
          matching: find.byType(Badge),
        ),
      );
      final unmatchedBadgeBefore = tester.widget<Badge>(
        find.ancestor(
          of: find.text('7 pkts · 1.0 KB'),
          matching: find.byType(Badge),
        ),
      );
      final connTrackListBefore = tester.widget<M3ESegmentedList>(
        find.descendant(
          of: find.byType(AclConnTrackSection),
          matching: find.byType(M3ESegmentedList),
        ),
      );
      final activeCountBefore = tester.widget<Text>(
        find.descendant(
          of: find.byType(AclStatsOverviewStrip),
          matching: find.text('1'),
        ),
      );

      // Identical poll skips emitting stats entirely.
      backend.aclStats['n1'] = makeStats(15, 3072);
      await tester.runAsync(controller.refresh);
      await tester.pump();

      expect(statsEmits, 0);
      expect(
        identical(
          tester.widget<Badge>(
            find.ancestor(
              of: find.text('15 pkts · 3.0 KB'),
              matching: find.byType(Badge),
            ),
          ),
          badge0Before,
        ),
        isTrue,
      );
      expect(
        identical(
          tester.widget<Badge>(
            find.ancestor(
              of: find.text('4 pkts · 512 B'),
              matching: find.byType(Badge),
            ),
          ),
          badge1Before,
        ),
        isTrue,
      );
      expect(
        identical(
          tester.widget<M3ESegmentedList>(
            find.descendant(
              of: find.byType(AclConnTrackSection),
              matching: find.byType(M3ESegmentedList),
            ),
          ),
          connTrackListBefore,
        ),
        isTrue,
      );

      // Incrementing only rule 0 rebuilds only rule 0's badge and totals.
      backend.aclStats['n1'] = makeStats(25, 5120);
      await tester.runAsync(controller.refresh);
      await tester.pump();

      expect(statsEmits, 1);
      expect(find.text('25 pkts · 5.0 KB'), findsOneWidget);
      expect(find.text('36'), findsOneWidget);
      expect(find.text('6.5 KB'), findsOneWidget);
      expect(
        identical(
          tester.widget<Badge>(
            find.ancestor(
              of: find.text('4 pkts · 512 B'),
              matching: find.byType(Badge),
            ),
          ),
          badge1Before,
        ),
        isTrue,
      );
      expect(
        identical(
          tester.widget<Badge>(
            find.ancestor(
              of: find.text('7 pkts · 1.0 KB'),
              matching: find.byType(Badge),
            ),
          ),
          unmatchedBadgeBefore,
        ),
        isTrue,
      );
      expect(
        identical(
          tester.widget<M3ESegmentedList>(
            find.descendant(
              of: find.byType(AclConnTrackSection),
              matching: find.byType(M3ESegmentedList),
            ),
          ),
          connTrackListBefore,
        ),
        isTrue,
      );
      expect(
        identical(
          tester.widget<Text>(
            find.descendant(
              of: find.byType(AclStatsOverviewStrip),
              matching: find.text('1'),
            ),
          ),
          activeCountBefore,
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'AclRuleHitBadge.matched skips rebuilding unchanged sibling rule',
    (tester) async {
      final ruleA = AclRule(
        name: 'rule_a',
        priority: 200,
        protocol: AclProtocol.tcp,
        ports: ['22'],
        action: AclAction.allow,
      );
      final ruleB = AclRule(
        name: 'rule_b',
        priority: 100,
        protocol: AclProtocol.udp,
        ports: ['53'],
        action: AclAction.allow,
      );
      final chains = [
        AclChain(
          name: 'inbound',
          chainType: AclChainType.inbound,
          rules: [ruleA, ruleB],
        ),
      ];
      final ruleStats = signal<List<AclRuleStat>>([
        AclRuleStat(rule: ruleA.copy(), packetCount: 1, byteCount: 100),
        AclRuleStat(rule: ruleB.copy(), packetCount: 2, byteCount: 200),
      ]);
      final matched = computed(
        () => matchAclRuleStats(chains, ruleStats.value),
      );
      Computed<AclRuleHitCount?> slot(int i) => computed(
        () => switch (matched.value.statAt(0, i)) {
          final s? => (packetCount: s.packetCount, byteCount: s.byteCount),
          null => null,
        },
      )..peek();
      final (hitA, hitB) = (slot(0), slot(1));
      addTearDown(() {
        hitA.dispose();
        hitB.dispose();
        matched.dispose();
        ruleStats.dispose();
      });
      Badge badge(String text) => tester.widget<Badge>(
        find.ancestor(of: find.text(text), matching: find.byType(Badge)),
      );

      await pumpApp(
        tester,
        Scaffold(
          body: Column(
            children: [
              AclRuleHitBadge.matched(hitCount: hitA),
              AclRuleHitBadge.matched(hitCount: hitB),
            ],
          ),
        ),
      );
      final badgeBBefore = badge('2 pkts · 200 B');

      ruleStats.value = [
        AclRuleStat(rule: ruleA.copy(), packetCount: 9, byteCount: 900),
        AclRuleStat(rule: ruleB.copy(), packetCount: 2, byteCount: 200),
      ];
      await tester.pump();
      expect(find.text('9 pkts · 900 B'), findsOneWidget);
      expect(identical(badge('2 pkts · 200 B'), badgeBBefore), isTrue);
    },
  );
}
