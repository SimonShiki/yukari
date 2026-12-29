import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:yukari/controllers/networks/acl_codec.dart';
import 'package:yukari/controllers/networks/acl_editor_controller.dart';
import 'package:yukari/controllers/networks/acl_templates.dart';
import 'package:yukari/utils/acl_groups.dart';
import 'package:yukari_core/diagnostics/acl_validator.dart';
import 'package:yukari_core/models/acl.dart';

void main() {
  test('all built-in templates produce valid ACL configurations', () {
    for (final kind in AclTemplateKind.values) {
      final config = buildAclTemplate(kind, secretGenerator: () => 'sec-123');
      expect(
        validateAclConfig(config),
        isEmpty,
        reason: 'Template $kind must pass validation',
      );
      expect(config.chains, isNotEmpty);
    }
  });

  test('reorderRule recalculates descending priorities and preserves stable rule keys', () {
    AclConfig? latest;
    final controller = AclEditorController(
      initial: AclConfig(
        chains: [
          AclChain(
            name: 'in1',
            chainType: AclChainType.inbound,
            rules: [
              AclRule(name: 'a', priority: 500),
              AclRule(name: 'b', priority: 300),
              AclRule(name: 'c', priority: 100),
            ],
          ),
        ],
      ),
      onChanged: (value) => latest = value,
    );
    addTearDown(controller.dispose);

    final keyA = controller.ruleKey(0, 0);
    final keyB = controller.ruleKey(0, 1);
    final keyC = controller.ruleKey(0, 2);

    // Drag 'c' (index 2) to the top (index 0).
    controller.reorderRule(0, 2, 0);
    final reordered = controller.chains.value.single.rules;
    expect(reordered.map((r) => r.name), ['c', 'a', 'b']);
    final priorities = reordered.map((r) => r.priority).toList();
    expect(priorities, everyElement(inInclusiveRange(0, 65535)));
    expect(priorities[0], greaterThan(priorities[1]));
    expect(priorities[1], greaterThan(priorities[2]));
    expect(controller.ruleKey(0, 0), keyC);
    expect(controller.ruleKey(0, 1), keyA);
    expect(controller.ruleKey(0, 2), keyB);
    expect(latest!.chains.single.rules.map((r) => r.name), ['c', 'a', 'b']);

    // Duplicating allocates a distinct fresh key.
    controller.duplicateRule(0, 0);
    expect(controller.ruleKey(0, 0), keyC);
    expect(controller.ruleKey(0, 1), isNot(anyOf(keyA, keyB, keyC)));
    expect(controller.ruleKey(0, 2), keyA);
    expect(controller.ruleKey(0, 3), keyB);

    // Adaptive step when count * 100 > 65535 (e.g. 700 rules -> step = 93).
    final many = [
      for (var i = 0; i < 700; i++) AclRule(name: 'r$i', priority: i),
    ];
    controller.updateChain(
      0,
      controller.chains.value.single.copyWith(rules: many),
    );
    controller.reorderRule(0, 699, 0);
    final afterMany = controller.chains.value.single.rules;
    for (var i = 0; i < afterMany.length - 1; i++) {
      expect(afterMany[i].priority, greaterThan(afterMany[i + 1].priority));
    }
    expect(afterMany.last.priority, greaterThanOrEqualTo(0));
    expect(afterMany.first.priority, lessThanOrEqualTo(65535));
  });

  test('updateRule keeps key attached to the rule across priority sort', () {
    final controller = AclEditorController(
      initial: AclConfig(
        chains: [
          AclChain(
            name: 'in1',
            chainType: AclChainType.inbound,
            rules: [
              AclRule(name: 'high', priority: 500),
              AclRule(name: 'low', priority: 100),
            ],
          ),
        ],
      ),
    );
    addTearDown(controller.dispose);

    final highKey = controller.ruleKey(0, 0);
    final lowKey = controller.ruleKey(0, 1);

    controller.updateRule(0, 1, AclRule(name: 'low', priority: 900));
    expect(controller.chains.value.single.rules.map((r) => r.name), [
      'low',
      'high',
    ]);
    expect(controller.ruleKey(0, 0), lowKey);
    expect(controller.ruleKey(0, 1), highKey);
  });

  test('group declare, rename, ref count, and delete behave predictably', () {
    final controller = AclEditorController(
      initial: AclConfig(
        group: AclGroupInfo(
          declares: [AclGroupIdentity(groupName: 'guest', groupSecret: 's')],
          members: ['guest'],
        ),
        chains: [
          AclChain(
            name: 'c',
            chainType: AclChainType.inbound,
            rules: [
              AclRule(
                name: 'r1',
                sourceGroups: ['guest'],
                destinationGroups: ['guest', 'other'],
              ),
            ],
          ),
        ],
      ),
    );
    addTearDown(controller.dispose);

    var memberEvents = 0;
    final stop = effect(() {
      controller.members.value;
      memberEvents++;
    });
    addTearDown(stop);
    expect(memberEvents, 1);

    // Updating a chain does not notify members.
    controller.toggleChainEnabled(0, false);
    expect(memberEvents, 1);

    // Renaming a declared group cascades into members & rules.
    expect(controller.rulesReferencingGroupCount('guest'), 1);
    controller.updateGroup(
      0,
      AclGroupIdentity(groupName: 'visitor', groupSecret: 's2'),
    );
    expect(controller.declaredGroupNames.value, ['visitor']);
    expect(controller.members.value, ['visitor']);
    expect(controller.rulesReferencingGroupCount('guest'), 0);
    expect(controller.rulesReferencingGroupCount('visitor'), 1);
    expect(controller.chains.value.single.rules.single.sourceGroups, [
      'visitor',
    ]);
    expect(controller.chains.value.single.rules.single.destinationGroups, [
      'visitor',
      'other',
    ]);

    // Deleting removes from declares and members while preserving rule refs.
    controller.removeGroup(0);
    expect(controller.declares.value, isEmpty);
    expect(controller.members.value, isEmpty);
    expect(controller.chains.value.single.rules.single.sourceGroups, [
      'visitor',
    ]);
  });

  test('selectTab clamps tabIndex to valid range', () {
    final controller = AclEditorController();
    addTearDown(controller.dispose);

    expect(controller.tabIndex.value, 0);
    controller.selectTab(1);
    expect(controller.tabIndex.value, 1);
    controller.selectTab(5);
    expect(controller.tabIndex.value, 1);
    controller.selectTab(-2);
    expect(controller.tabIndex.value, 0);
  });

  test('TOML and JSON import/export round-trip and importConfig applies parsed ACL', () {
    final emitted = <AclConfig?>[];
    final controller = AclEditorController(
      onChanged: emitted.add,
      secretGenerator: () => 'gen-secret',
    );
    addTearDown(controller.dispose);

    controller.applyTemplate(AclTemplateKind.guestIsolation);
    final config = controller.currentConfig()!;
    final toml = exportAclToml(config);
    final json = exportAclJson(config);

    expect(controller.importFromText(toml), isNull);
    expect(controller.currentConfig()!.toJson(), config.toJson());
    expect(controller.importFromText(json), isNull);
    expect(controller.currentConfig()!.toJson(), config.toJson());

    final replacement = AclConfig(
      chains: [
        AclChain(
          name: 'direct',
          chainType: AclChainType.outbound,
          rules: [AclRule(name: 'allow_all', action: AclAction.allow)],
        ),
      ],
    );
    controller.importConfig(replacement);
    expect(controller.chains.value.single.name, 'direct');

    expect(controller.importFromText(''), isNotNull);
    expect(controller.importFromText('not = [valid'), isNotNull);
    expect(
      controller.importFromText('{"acl_v1":{"chains":[{"name":""}]}}'),
      isNotNull,
    );

    controller.clearAcl();
    expect(controller.currentConfig(), isNull);
    expect(emitted.last, isNull);
  });

  test('acl_groups helpers summarize counts and parse tokens', () {
    expect(aclSummaryOf(null), isNull);
    expect(declaredAclGroupsOf(null), isEmpty);
    expect(parsePortTokens('80, 443\n8000-8100 80'), [
      '80',
      '443',
      '8000-8100',
    ]);
    expect(parseAclTokens(' guest \n\nadmin\nguest'), ['guest', 'admin']);
    final acl = AclConfig(
      group: AclGroupInfo(
        declares: [AclGroupIdentity(groupName: 'guest')],
        members: ['guest', 'local_only'],
      ),
      chains: [
        AclChain(
          name: 'c1',
          chainType: AclChainType.inbound,
          rules: [AclRule(), AclRule()],
        ),
      ],
    );
    expect(aclSummaryOf(acl), (chains: 1, rules: 2, groups: 2));
    expect(declaredAclGroupsOf(acl), ['guest']);
  });
}
