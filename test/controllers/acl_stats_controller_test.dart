import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:yukari/controllers/networks/acl_stats_controller.dart';
import 'package:yukari/l10n/l10n.dart';
import 'package:yukari/utils/acl_stats_matcher.dart';
import 'package:yukari_core/models/models.dart';

import '../fake_backend.dart';
import '../networks_fixture.dart';
import '../pages/network_test_support.dart';

class _FlakyAclBackend extends FakeBackend {
  Object? error;
  int calls = 0;

  @override
  Future<AclStats?> getAclStats(String id) async {
    calls++;
    if (error case final err?) throw err;
    return super.getAclStats(id);
  }
}

void main() {
  test('formatAclHitCount formats packets and bytes with byte_units', () {
    expect(formatAclHitCount(0, 0, strings), '0 pkts · 0 B');
    expect(formatAclHitCount(12, 2048, strings), '12 pkts · 2.0 KB');
  });

  test('matchRuleStat supports exact, unnamed, and fallback matching', () {
    final exactRule = AclRule(
      name: 'allow_web',
      priority: 200,
      protocol: AclProtocol.tcp,
      ports: ['443', '80'],
      sourceGroups: ['guest'],
      action: AclAction.allow,
      stateful: true,
    );
    final unnamedRule = AclRule(
      priority: 100,
      protocol: AclProtocol.icmp,
      action: AclAction.allow,
    );
    final renamedCopy = AclRule(
      name: 'allow_ssh',
      priority: 300,
      protocol: AclProtocol.tcp,
      ports: ['22'],
      action: AclAction.allow,
    );
    final whitelistRule = AclRule(
      name: 'tcp_whitelist',
      priority: 1000,
      protocol: AclProtocol.tcp,
      ports: ['8080'],
      action: AclAction.allow,
    );

    final stats = [
      AclRuleStat(
        rule: exactRule.copyWith(ports: ['80', '443']),
        packetCount: 10,
        byteCount: 1024,
      ),
      AclRuleStat(rule: unnamedRule, packetCount: 3, byteCount: 256),
      AclRuleStat(
        rule: renamedCopy.copyWith(description: 'runtime normalized'),
        packetCount: 7,
        byteCount: 512,
      ),
      AclRuleStat(rule: whitelistRule, packetCount: 2, byteCount: 128),
    ];

    expect(matchRuleStat(exactRule, stats)?.packetCount, 10);
    expect(matchRuleStat(unnamedRule, stats)?.packetCount, 3);
    expect(matchRuleStat(renamedCopy, stats)?.packetCount, 7);

    final acl = AclConfig(
      chains: [
        AclChain(
          name: 'in1',
          chainType: AclChainType.inbound,
          rules: [exactRule, unnamedRule, renamedCopy],
        ),
      ],
    );
    final unmatched = unmatchedRuleStats(acl, stats);
    expect(unmatched.map((e) => e.rule.name), ['tcp_whitelist']);
  });

  test('AclStatsController polls while active, handles errors/unavailable, and clears on stop', () async {
    final net = Network()..networkName = 'mesh';
    await seedWith({'n1': net});
    final backend = _FlakyAclBackend();
    final runningInstances = signal<Map<String, Instance>>({
      'n1': Instance.fromJsonAndNetwork({'running': true}, net),
    });
    final controller = AclStatsController(
      id: 'n1',
      backend: backend,
      runningInstances: runningInstances,
      refreshInterval: const Duration(milliseconds: 30),
    );
    addTearDown(controller.dispose);

    expect(controller.connTrackExpanded.value, isFalse);
    controller.toggleConnTrack();
    expect(controller.connTrackExpanded.value, isTrue);

    backend.aclStats['n1'] = AclStats(
      rules: [
        AclRuleStat(
          rule: AclRule(name: 'r1', priority: 100, action: AclAction.allow),
          packetCount: 5,
          byteCount: 500,
        ),
      ],
      connTrack: [
        const AclConnTrackEntry(
          srcAddr: '10.0.0.2:1234',
          dstAddr: '10.0.0.1:443',
          protocol: AclProtocol.tcp,
          state: 'Established',
          packetCount: 5,
          byteCount: 500,
        ),
      ],
    );

    controller.setActive(true);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(backend.calls, greaterThanOrEqualTo(2));
    expect(controller.totalRuleHits.value, 5);
    expect(controller.totalRuleBytes.value, 500);
    expect(controller.connTrackCount.value, 1);
    expect(controller.errorMessage.value, isNull);

    // Pause stops periodic polling.
    controller.setActive(false);
    final callsAtPause = backend.calls;
    await Future<void>.delayed(const Duration(milliseconds: 70));
    expect(backend.calls, callsAtPause);

    // Error state preserves previous stats and sets errorMessage, then recovers.
    backend.error = StateError('rpc failed');
    await controller.refresh(manual: true);
    expect(controller.errorMessage.value, contains('rpc failed'));
    expect(controller.totalRuleHits.value, 5);

    backend.error = null;
    await controller.refresh(manual: true);
    expect(controller.errorMessage.value, isNull);

    // Null stats from backend clears stats for unavailable state.
    backend.aclStats.remove('n1');
    await controller.refresh(manual: true);
    expect(controller.stats.value, isNull);

    // Stopping instance clears stats immediately.
    backend.aclStats['n1'] = const AclStats();
    await controller.refresh(manual: true);
    expect(controller.stats.value, isNotNull);
    runningInstances.value = const {};
    expect(controller.stats.value, isNull);
    expect(controller.errorMessage.value, isNull);
  });

  test('zh strings format rule hits cleanly', () {
    final zh = lookupAppLocalizations(const Locale('zh'));
    expect(formatAclHitCount(4, 1536, zh), '4 包 · 1.5 KB');
  });
}
