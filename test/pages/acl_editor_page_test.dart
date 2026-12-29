import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3e_core/m3e_core.dart'
    show M3EFab, M3EListItem, M3EReorderableSegmentedList;
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals.dart';
import 'package:yukari/controllers/networks/acl_editor_controller.dart';
import 'package:yukari/controllers/networks/acl_stats_controller.dart';
import 'package:yukari/controllers/networks/network_editor_controller.dart';
import 'package:yukari/pages/networks/acl/acl_chain_card.dart';
import 'package:yukari/pages/networks/acl/acl_chains_tab.dart';
import 'package:yukari/pages/networks/acl/acl_editor_page.dart';
import 'package:yukari/pages/networks/acl/acl_rule_dialog.dart';
import 'package:yukari/pages/networks/acl/acl_rule_summary.dart';
import 'package:yukari/pages/networks/acl/acl_rule_tile.dart';
import 'package:yukari/pages/networks/network_editor_page.dart';
import 'package:yukari/pages/networks/widgets/peer_card/credential_edit_dialog.dart';
import 'package:yukari/pages/share/qr_share_send_page.dart';
import 'package:yukari/share/share_document.dart';
import 'package:yukari/share/share_options.dart';
import 'package:yukari/signals/instances.dart' as running;
import 'package:yukari/signals/networks.dart' as saved;
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';

import '../fake_backend.dart';
import '../networks_fixture.dart';
import 'network_test_support.dart';

AclConfig _sampleAcl() => AclConfig(
  group: AclGroupInfo(
    declares: [
      AclGroupIdentity(groupName: 'guest', groupSecret: 'g-sec'),
      AclGroupIdentity(groupName: 'ops', groupSecret: 'o-sec'),
    ],
  ),
);

const _sampleImportToml = '''
[[acl.acl_v1.chains]]
name = "imported_chain"
chain_type = "Forward"
enabled = true
default_action = "Drop"

[[acl.acl_v1.chains.rules]]
name = "allow_dns"
priority = 1000
enabled = true
protocol = "UDP"
ports = ["53"]
action = "Allow"
''';

void main() {
  useDeterministicCursor();

  test('formatAclRuleSummary includes only non-empty match conditions', () {
    expect(
      formatAclRuleSummary(AclRule(), strings),
      strings.aclSummaryAllTraffic,
    );
    expect(
      formatAclRuleSummary(
        AclRule(
          sourceGroups: ['guest'],
          ports: ['80', '443'],
          stateful: true,
          rateLimit: 100,
          burstLimit: 200,
        ),
        strings,
      ),
      'From group:guest → To :80,443 · Stateful · 100 PPS (burst 200)',
    );
  });

  testWidgets(
    'AdvancedAccessSection opens AclEditorPage, applies template, edits rules, and triggers hot-apply bar',
    (tester) async {
      await tester.runAsync(() => seedWith({'n1': seededNetwork()}));
      await tester.runAsync(
        () => running.refreshInstances(
          FakeBackend(
            collected: () => {
              'n1': {'running': true},
            },
          ),
        ),
      );
      addTearDown(running.initInstances);

      final editor = NetworkEditorController(
        id: 'n1',
        showMessage: (_) {},
        backend: signal<NetworkBackend>(FakeBackend()),
      );
      addTearDown(editor.dispose);

      await pumpApp(tester, NetworkEditorPage(id: 'n1', controller: editor));
      await switchTab(tester, strings.networkAdvanced);
      await expandSection(tester, strings.advancedAccessControl);

      expect(find.text(strings.advancedAclUnconfigured), findsOneWidget);

      await tapVisible(tester, find.text(strings.advancedAcl));
      expect(find.byType(AclEditorPage), findsOneWidget);

      // Apply guest isolation template from empty state.
      await tester.tap(find.text(strings.aclMenuFromTemplate));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.aclTemplateGuestTitle));
      await tester.pumpAndSettle();

      expect(find.text('guest_isolation'), findsOneWidget);
      expect(
        find.text('From group:guest → To :80,443 · Stateful'),
        findsOneWidget,
      );

      // Add a rule via dialog (verifies stateful default & More options validation).
      await tapVisible(tester, find.text(strings.aclAddRule));
      final dstPorts = find.widgetWithText(
        TextFormField,
        strings.aclRuleDestinationPorts,
      );
      await tester.ensureVisible(dstPorts);
      await tester.enterText(dstPorts, '9000-8000');
      await tester.tap(find.text(strings.commonSave));
      await tester.pumpAndSettle();
      expect(
        find.text(strings.validationPortRange('9000-8000')),
        findsOneWidget,
      );

      await tester.enterText(dstPorts, '8080');
      await tapVisible(tester, find.text(strings.aclRuleMoreOptions));

      final rateField = find.widgetWithText(
        TextFormField,
        strings.aclRuleRateLimit,
      );
      await tester.ensureVisible(rateField);
      await tester.enterText(rateField, '50');
      await tester.tap(find.text(strings.commonSave));
      await tester.pumpAndSettle();
      expect(find.text(strings.aclRuleBurstRequired), findsOneWidget);

      final burstField = find.widgetWithText(
        TextFormField,
        strings.aclRuleBurstLimit,
      );
      await tester.ensureVisible(burstField);
      await tester.enterText(burstField, '10');
      await tester.tap(find.text(strings.commonSave));
      await tester.pumpAndSettle();

      expect(
        find.text('To :8080 · Stateful · 50 PPS (burst 10)'),
        findsOneWidget,
      );

      // Navigate back and confirm summary + hot-apply toolbar updated.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.text(strings.advancedAclSummary(1, 3, 1)), findsOneWidget);
      expect(find.text(strings.networkApply), findsOneWidget);
    },
  );

  testWidgets(
    'Groups tab declares group with generated secret and links chips to Rule dialog',
    (tester) async {
      final aclController = AclEditorController(
        secretGenerator: () => 'generated-secret-xyz',
      );
      addTearDown(aclController.dispose);

      await pumpApp(
        tester,
        AclEditorPage(networkName: 'mesh', controller: aclController),
      );

      // Switch to Groups tab and declare 'ops'.
      await switchTab(tester, strings.aclTabGroups);
      await tester.tap(find.byTooltip(strings.aclAddGroup));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, strings.aclGroupName),
        'ops',
      );
      await tester.tap(find.byTooltip(strings.aclGroupSecretGenerate));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.commonSave));
      await tester.pumpAndSettle();

      expect(aclController.declares.value.single.groupName, 'ops');
      expect(
        aclController.declares.value.single.groupSecret,
        'generated-secret-xyz',
      );

      // Toggle local membership chip.
      await tester.tap(find.widgetWithText(FilterChip, 'ops'));
      await tester.pumpAndSettle();
      expect(aclController.members.value, ['ops']);

      // Add a chain and verify 'ops' appears as a FilterChip inside Rule dialog.
      await switchTab(tester, strings.aclTabChains);
      await tester.tap(find.text(strings.aclAddChain).first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, strings.aclChainName),
        'in_ops',
      );
      await tester.tap(find.text(strings.commonSave));
      await tester.pumpAndSettle();

      await tapVisible(tester, find.text(strings.aclAddRule));
      expect(find.widgetWithText(FilterChip, 'ops'), findsNWidgets(2));
      expect(find.byType(AlertDialog), findsOneWidget);
    },
  );

  testWidgets(
    'deleting a referenced group asks for confirmation and preserves rule refs',
    (tester) async {
      final aclController = AclEditorController(
        initial: AclConfig(
          group: AclGroupInfo(
            declares: [
              AclGroupIdentity(groupName: 'guest', groupSecret: 'g-sec'),
              AclGroupIdentity(groupName: 'unused', groupSecret: 'u-sec'),
            ],
            members: ['guest'],
          ),
          chains: [
            AclChain(
              name: 'inbound',
              chainType: AclChainType.inbound,
              rules: [
                AclRule(
                  name: 'drop_guest',
                  sourceGroups: ['guest'],
                  action: AclAction.drop,
                ),
              ],
            ),
          ],
        ),
      );
      addTearDown(aclController.dispose);

      await pumpApp(
        tester,
        AclEditorPage(networkName: 'mesh', controller: aclController),
      );
      await switchTab(tester, strings.aclTabGroups);

      // Deleting referenced group warns; cancel keeps it.
      await tester.tap(find.byTooltip(strings.aclDeleteGroup).first);
      await tester.pumpAndSettle();
      expect(find.text(strings.aclDeleteGroupTitle('guest')), findsOneWidget);
      expect(
        find.text(strings.aclDeleteGroupReferencedDescription(1)),
        findsOneWidget,
      );
      await tester.tap(find.text(strings.commonCancel));
      await tester.pumpAndSettle();
      expect(aclController.declaredGroupNames.value, ['guest', 'unused']);

      // Confirm removes declaration & membership while keeping rule sourceGroups.
      await tester.tap(find.byTooltip(strings.aclDeleteGroup).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.aclDeleteGroup));
      await tester.pumpAndSettle();
      expect(aclController.declaredGroupNames.value, ['unused']);
      expect(aclController.members.value, isEmpty);
      expect(aclController.chains.value.single.rules.single.sourceGroups, [
        'guest',
      ]);

      // Deleting unreferenced group skips confirmation dialog.
      await tester.tap(find.byTooltip(strings.aclDeleteGroup));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(aclController.declaredGroupNames.value, isEmpty);
    },
  );

  testWidgets(
    'Rule dialog defaults stateful=true for Allow and updates on action switch',
    (tester) async {
      AclRule? savedRule;
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                savedRule = await showAclRuleDialog(
                  context,
                  defaultPriority: 1000,
                  declaredGroups: const ['guest'],
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final statefulSwitch = tester.widget<Switch>(find.byType(Switch));
      expect(statefulSwitch.value, isTrue);

      await tester.tap(find.text(strings.aclActionDrop).first);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

      await tapVisible(tester, find.widgetWithText(FilterChip, 'guest').first);
      await tester.tap(find.text(strings.commonSave));
      await tester.pumpAndSettle();

      expect(savedRule, isNotNull);
      expect(savedRule!.action, AclAction.drop);
      expect(savedRule!.stateful, isFalse);
      expect(savedRule!.sourceGroups, ['guest']);
    },
  );

  testWidgets('VPN portal client dialog displays declared ACL group chips', (
    tester,
  ) async {
    await tester.runAsync(
      () => seedWith({'n1': seededNetwork()..acl = _sampleAcl()}),
    );
    final editor = NetworkEditorController(id: 'n1', showMessage: (_) {});
    addTearDown(editor.dispose);

    await pumpApp(tester, NetworkEditorPage(id: 'n1', controller: editor));
    await switchTab(tester, strings.networkAdvanced);
    await expandSection(tester, strings.advancedVpnPortal);
    await tapSaving(tester, find.text(strings.advancedEnableVpnPortal));
    await tapVisible(tester, find.text(strings.advancedVpnPortalAddClient));

    await tester.enterText(
      find.widgetWithText(TextFormField, strings.advancedVpnPortalClientName),
      'phone',
    );
    await tester.enterText(
      find.widgetWithText(
        TextFormField,
        strings.advancedVpnPortalClientVirtualIp,
      ),
      '10.14.14.2/24',
    );
    await tapVisible(tester, find.widgetWithText(FilterChip, 'guest'));

    await tester.tap(find.text(strings.commonSave));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() async {
      await editor.flush();
      await saved.settled();
    });
    await tester.pumpAndSettle();

    expect(editor.vpnPortalClients.value.single.groups, ['guest']);
  });

  testWidgets('credential edit dialog displays declared ACL group chips', (
    tester,
  ) async {
    ManagedCredential? editedCred;
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              editedCred = await showCredentialEditDialog(
                context,
                credential: ManagedCredential(
                  id: 'c1',
                  secret: 'sec',
                  expiryUnix: 1900000000,
                ),
                suggestedGroups: const ['guest', 'ops'],
              );
            },
            child: const Text('edit-cred'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('edit-cred'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'ops'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.commonSave));
    await tester.pumpAndSettle();

    expect(editedCred!.groups, ['ops']);
  });

  testWidgets(
    'guest QR send page includes toggled ACL group chips when issuing',
    (tester) async {
      final net =
          seededNetwork(
              nodes: [
                Node(
                  name: 'peer',
                  url: Uri.parse('tcp://relay.example.com:11010'),
                ),
              ],
            )
            ..acl = _sampleAcl()
            ..listeners = ['tcp://198.51.100.7:11010']
            ..secureMode = SecureMode(
              enabled: true,
              localPrivateKey: base64Encode(List<int>.filled(32, 3)),
              localPublicKey: base64Encode(List<int>.filled(32, 9)),
            );
      await tester.runAsync(() => seedWith({'n1': net}));

      await pumpApp(
        tester,
        QrShareSendPage(
          kind: ShareKind.network,
          ids: const ['n1'],
          initialMode: ShareMode.guest,
          backend: FakeBackend(),
        ),
      );
      await tapVisible(tester, find.widgetWithText(FilterChip, 'guest'));
      await tester.ensureVisible(find.text(strings.shareGuestIssueAndGenerate));
      await tester.pumpAndSettle();
      await saving(tester, () async {
        await tester.tap(find.text(strings.shareGuestIssueAndGenerate));
        final deadline = DateTime.now().add(const Duration(seconds: 5));
        while (saved.networks.peek()['n1']!.managedCredentials.isEmpty &&
            DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });

      expect(saved.networks.peek()['n1']!.managedCredentials.single.groups, [
        'guest',
      ]);
    },
  );

  testWidgets(
    'chain card reorders rules, duplicates/deletes via menu, and confirms TOML import overwrite',
    (tester) async {
      final aclController = AclEditorController(
        initial: AclConfig(
          chains: [
            AclChain(
              name: 'inbound_test',
              chainType: AclChainType.inbound,
              defaultAction: AclAction.drop,
              rules: [
                AclRule(
                  name: 'first_rule',
                  priority: 500,
                  protocol: AclProtocol.tcp,
                  ports: ['80'],
                  action: AclAction.allow,
                ),
                AclRule(
                  name: 'second_rule',
                  priority: 300,
                  protocol: AclProtocol.tcp,
                  ports: ['443'],
                  action: AclAction.allow,
                ),
              ],
            ),
          ],
        ),
      );
      addTearDown(aclController.dispose);

      await pumpApp(
        tester,
        AclEditorPage(networkName: 'mesh', controller: aclController),
      );

      // Invoke M3EReorderableSegmentedList.onReorder directly to verify priority recalculation.
      final reorderable = tester.widget<M3EReorderableSegmentedList>(
        find.byType(M3EReorderableSegmentedList),
      );
      expect(reorderable.buildDefaultDragHandles, isTrue);
      expect(find.byIcon(Icons.drag_handle_rounded), findsNWidgets(2));
      reorderable.onReorder(1, 0);
      await tester.pumpAndSettle();

      final reordered = aclController.chains.value.single.rules;
      expect(reordered.map((r) => r.name), ['second_rule', 'first_rule']);
      expect(reordered.map((r) => r.priority), [200, 100]);
      expect(find.textContaining('second_rule · Priority 200'), findsOneWidget);
      expect(find.textContaining('first_rule · Priority 100'), findsOneWidget);

      // Tapping a rule row opens the edit dialog.
      await tester.tap(find.text('To :443'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text(strings.commonCancel));
      await tester.pumpAndSettle();

      // Duplicate the first rule via its M3EContextMenu overflow button.
      await tester.tap(find.byTooltip(strings.cardMoreOptions('second_rule')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.aclDuplicateRule));
      await tester.pumpAndSettle();
      expect(aclController.chains.value.single.rules, hasLength(3));
      expect(
        aclController.chains.value.single.rules.map((r) => r.name),
        contains('second_rule_copy'),
      );

      // Delete the duplicated rule via its M3EContextMenu overflow button.
      await tester.tap(
        find.byTooltip(strings.cardMoreOptions('second_rule_copy')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.aclDeleteRule));
      await tester.pumpAndSettle();
      expect(aclController.chains.value.single.rules, hasLength(2));

      // Import over existing ACL: reject invalid, cancel overwrite, then confirm.
      final menuFinder = find.byTooltip(
        strings.cardMoreOptions(strings.aclEditorTitleNamed('mesh')),
      );
      await tester.tap(menuFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.aclMenuImport));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'invalid = [');
      await tester.tap(find.text(strings.aclImportAction));
      await tester.pumpAndSettle();
      expect(find.textContaining('Invalid ACL configuration'), findsOneWidget);

      await tester.enterText(find.byType(TextField), _sampleImportToml);
      await tester.tap(find.text(strings.aclImportAction));
      await tester.pumpAndSettle();
      expect(find.text(strings.aclImportReplaceTitle), findsOneWidget);
      await tester.tap(find.text(strings.commonCancel));
      await tester.pumpAndSettle();
      expect(find.text('inbound_test'), findsOneWidget);

      await tester.tap(menuFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.aclMenuImport));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), _sampleImportToml);
      await tester.tap(find.text(strings.aclImportAction));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.aclImportReplaceConfirm));
      await tester.pumpAndSettle();

      expect(find.text('imported_chain'), findsOneWidget);
      expect(aclController.chains.value.single.chainType, AclChainType.forward);
      expect(aclController.chains.value.single.rules.single.name, 'allow_dns');
    },
  );

  testWidgets(
    'importing into an empty ACL applies directly without confirmation',
    (tester) async {
      final aclController = AclEditorController();
      addTearDown(aclController.dispose);

      await pumpApp(
        tester,
        AclEditorPage(networkName: 'mesh', controller: aclController),
      );
      await tester.tap(
        find.byTooltip(
          strings.cardMoreOptions(strings.aclEditorTitleNamed('mesh')),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.aclMenuImport));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), _sampleImportToml);
      await tester.tap(find.text(strings.aclImportAction));
      await tester.pumpAndSettle();

      expect(find.text(strings.aclImportReplaceTitle), findsNothing);
      expect(find.text('imported_chain'), findsOneWidget);
    },
  );

  testWidgets(
    'AclEditorPage overlays live rule hit counts while running and hides when stopped',
    (tester) async {
      final rule = AclRule(
        name: 'allow_web',
        priority: 200,
        protocol: AclProtocol.tcp,
        ports: ['443'],
        action: AclAction.allow,
        stateful: true,
      );
      final acl = AclConfig(
        chains: [
          AclChain(
            name: 'inbound_web',
            chainType: AclChainType.inbound,
            defaultAction: AclAction.drop,
            rules: [rule, rule.copy()],
          ),
        ],
      );
      final net = seededNetwork()..acl = acl;
      await tester.runAsync(() => seedWith({'n1': net}));

      final backend = FakeBackend();
      backend.aclStats['n1'] = AclStats(
        rules: [
          AclRuleStat(rule: rule, packetCount: 12, byteCount: 2048),
          AclRuleStat(rule: rule.copy(), packetCount: 22, byteCount: 200),
        ],
      );
      final runningInstances = signal<Map<String, Instance>>({
        'n1': Instance.fromJsonAndNetwork({'running': true}, net),
      });
      final aclController = AclEditorController(initial: acl);
      final statsController = AclStatsController(
        id: 'n1',
        backend: backend,
        runningInstances: runningInstances,
        refreshInterval: const Duration(hours: 1),
      );
      addTearDown(statsController.dispose);
      addTearDown(aclController.dispose);

      await pumpApp(
        tester,
        AclEditorPage(
          networkName: 'mesh',
          controller: aclController,
          statsController: statsController,
        ),
      );
      await tester.runAsync(statsController.refresh);
      await tester.pumpAndSettle();

      Badge badgeOf(String text) => tester.widget<Badge>(
        find.ancestor(of: find.text(text), matching: find.byType(Badge)),
      );
      expect(find.text('12 pkts · 2.0 KB'), findsOneWidget);
      expect(find.text('22 pkts · 200 B'), findsOneWidget);
      final badge2 = badgeOf('22 pkts · 200 B');
      backend.aclStats['n1'] = AclStats(
        rules: [
          AclRuleStat(rule: rule, packetCount: 55, byteCount: 500),
          AclRuleStat(rule: rule.copy(), packetCount: 22, byteCount: 200),
        ],
      );
      await tester.runAsync(statsController.refresh);
      await tester.pump();
      expect(find.text('55 pkts · 500 B'), findsOneWidget);
      expect(identical(badge2, badgeOf('22 pkts · 200 B')), isTrue);

      runningInstances.value = const {};
      await tester.pumpAndSettle();
      expect(find.text('55 pkts · 500 B'), findsNothing);
      expect(find.text('22 pkts · 200 B'), findsNothing);
    },
  );

  testWidgets(
    'AclEditorPage keeps unrelated regions un-rebuilt on stats, tab, rule, and member updates',
    (tester) async {
      final rule = AclRule(
        name: 'allow_web',
        priority: 200,
        protocol: AclProtocol.tcp,
        ports: ['443'],
        action: AclAction.allow,
        stateful: true,
      );
      final acl = AclConfig(
        group: AclGroupInfo(
          declares: [AclGroupIdentity(groupName: 'guest', groupSecret: 'sec')],
        ),
        chains: [
          AclChain(
            name: 'inbound_web',
            chainType: AclChainType.inbound,
            defaultAction: AclAction.drop,
            rules: [rule],
          ),
        ],
      );
      final net = seededNetwork()..acl = acl;
      await tester.runAsync(() => seedWith({'n1': net}));

      final backend = FakeBackend();
      backend.aclStats['n1'] = AclStats(
        rules: [AclRuleStat(rule: rule, packetCount: 12, byteCount: 2048)],
      );
      final runningInstances = signal<Map<String, Instance>>({
        'n1': Instance.fromJsonAndNetwork({'running': true}, net),
      });
      final aclController = AclEditorController(initial: acl);
      final statsController = AclStatsController(
        id: 'n1',
        backend: backend,
        runningInstances: runningInstances,
        refreshInterval: const Duration(hours: 1),
      );
      addTearDown(statsController.dispose);
      addTearDown(aclController.dispose);

      await pumpApp(
        tester,
        AclEditorPage(
          networkName: 'mesh',
          controller: aclController,
          statsController: statsController,
        ),
      );
      await tester.runAsync(statsController.refresh);
      await tester.pumpAndSettle();

      final titleFinder = find.text(strings.aclEditorTitleNamed('mesh'));
      final menuFinder = find.descendant(
        of: find.byType(AppBar),
        matching: find.widgetWithIcon(IconButton, Icons.more_vert_rounded),
      );
      final titleBefore = tester.widget<Text>(titleFinder);
      final menuBefore = tester.widget<IconButton>(menuFinder);
      final chainsTabBefore = tester.widget<AclChainsTab>(
        find.byType(AclChainsTab),
      );
      final chainCardBefore = tester.widget<AclChainCard>(
        find.byType(AclChainCard),
      );
      final ruleTileBefore = tester.widget<AclRuleTile>(
        find.byType(AclRuleTile),
      );
      final chainTitleBefore = tester.widget<Text>(find.text('inbound_web'));
      final ruleSummaryBefore = tester.widget<Text>(
        find.text('To :443 · Stateful'),
      );
      final fabBefore = tester.widget<M3EFab>(find.byType(M3EFab));

      // Live hit stats update only rebuilds the hit badge.
      backend.aclStats['n1'] = AclStats(
        rules: [AclRuleStat(rule: rule, packetCount: 40, byteCount: 8192)],
      );
      await tester.runAsync(statsController.refresh);
      await tester.pump();
      expect(find.text('40 pkts · 8.0 KB'), findsOneWidget);
      expect(
        identical(
          chainsTabBefore,
          tester.widget<AclChainsTab>(find.byType(AclChainsTab)),
        ),
        isTrue,
      );
      expect(
        identical(
          chainCardBefore,
          tester.widget<AclChainCard>(find.byType(AclChainCard)),
        ),
        isTrue,
      );
      expect(
        identical(
          ruleTileBefore,
          tester.widget<AclRuleTile>(find.byType(AclRuleTile)),
        ),
        isTrue,
      );
      expect(
        identical(
          chainTitleBefore,
          tester.widget<Text>(find.text('inbound_web')),
        ),
        isTrue,
      );
      expect(
        identical(
          ruleSummaryBefore,
          tester.widget<Text>(find.text('To :443 · Stateful')),
        ),
        isTrue,
      );
      expect(
        identical(fabBefore, tester.widget<M3EFab>(find.byType(M3EFab))),
        isTrue,
      );

      // Toggling a rule while hasAcl stays true does not rebuild menu or FAB.
      aclController.toggleRuleEnabled(0, 0, false);
      await tester.pump();
      expect(
        identical(menuBefore, tester.widget<IconButton>(menuFinder)),
        isTrue,
      );
      expect(
        identical(fabBefore, tester.widget<M3EFab>(find.byType(M3EFab))),
        isTrue,
      );

      // Switching to Groups tab updates FAB without rebuilding AppBar title/menu.
      await switchTab(tester, strings.aclTabGroups);
      expect(find.byTooltip(strings.aclAddGroup), findsOneWidget);
      expect(identical(titleBefore, tester.widget<Text>(titleFinder)), isTrue);
      expect(
        identical(menuBefore, tester.widget<IconButton>(menuFinder)),
        isTrue,
      );

      // Toggling a local membership chip does not rebuild declared-group row.
      final declaredRow = find.byWidgetPredicate(
        (w) => w is M3EListItem && w.key == const ValueKey('acl-group-guest'),
      );
      final declaredRowBefore = tester.widget<M3EListItem>(declaredRow);
      await tester.tap(find.widgetWithText(FilterChip, 'guest'));
      await tester.pump();
      expect(aclController.members.value, ['guest']);
      expect(
        identical(declaredRowBefore, tester.widget<M3EListItem>(declaredRow)),
        isTrue,
      );
    },
  );

  testWidgets(
    'disabled AclRuleTile dims only text column and exposes switch semantics',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final rule = AclRule(
        name: 'block_ssh',
        priority: 100,
        protocol: AclProtocol.tcp,
        ports: ['22'],
        action: AclAction.drop,
        enabled: false,
      );
      await pumpApp(
        tester,
        Scaffold(
          body: AclRuleTile(
            rule: rule,
            onEdit: () {},
            onToggleEnabled: (_) {},
            onDuplicate: () {},
            onDelete: () {},
          ),
        ),
      );

      final opacity = tester.widget<Opacity>(
        find
            .ancestor(
              of: find.textContaining('block_ssh'),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(opacity.opacity, 0.6);
      expect(
        find.ancestor(
          of: find.byType(Switch),
          matching: find.byWidgetPredicate(
            (w) => w is Opacity && w.opacity == 0.6,
          ),
        ),
        findsNothing,
        reason: 'trailing switch stays at full opacity',
      );
      expect(
        find.bySemanticsLabel(strings.aclToggleRule('block_ssh')),
        findsOneWidget,
      );
      semantics.dispose();
    },
  );
}
