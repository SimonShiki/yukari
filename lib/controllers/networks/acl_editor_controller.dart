import 'dart:math' as math;

import 'package:signals/signals.dart';
import 'package:yukari_core/models/acl.dart';

import '../../signals/locale.dart';
import '../../utils/crypto_utils.dart';
import '../../utils/file_save.dart';
import '../signal_scope.dart';
import 'acl_codec.dart';
import 'acl_templates.dart';

part 'acl_editor_groups.dart';
part 'acl_editor_io.dart';
part 'acl_editor_rules.dart';

/// Controller for [AclEditorPage]: manages chains, rules, groups, templates,
/// and TOML/JSON import-export with minimal signal updates.
class AclEditorController with SignalScope {
  AclEditorController({
    AclConfig? initial,
    this.onChanged,
    this.showMessage,
    this.saveExportFile,
    String Function()? secretGenerator,
  }) : _secretGenerator = secretGenerator ?? generateSecretKey {
    final copy = initial?.copy();
    final initialChains = <AclChain>[];
    final initialKeys = <List<int>>[];
    for (final chain in copy?.chains ?? const <AclChain>[]) {
      final (sorted, keys) = _sortChainWithKeys(
        chain,
        [for (var i = 0; i < chain.rules.length; i++) _allocRuleKey()],
      );
      initialChains.add(sorted);
      initialKeys.add(keys);
    }
    _ruleKeys = initialKeys;
    chains = own(List.unmodifiable(initialChains));
    declares = own(
      List.unmodifiable([
        for (final item in copy?.group?.declares ?? const <AclGroupIdentity>[])
          item.copy(),
      ]),
    );
    members = own(
      List.unmodifiable(copy?.group?.members ?? const <String>[]),
    );
    // Keep derived signals current so a computed that first evaluates inside a
    // widget build does not leak its inner sources into that builder.
    addCleanup(
      effect(() {
        hasAcl.value;
        declaredGroupNames.value;
      }),
    );
  }

  final void Function(AclConfig?)? onChanged;
  final void Function(String)? showMessage;
  final Future<bool> Function(String name, String content, String mimeType)?
  saveExportFile;
  final String Function() _secretGenerator;

  late final Signal<List<AclChain>> chains;
  late final Signal<List<AclGroupIdentity>> declares;
  late final Signal<List<String>> members;
  late final Signal<int> tabIndex = own(0);

  int _nextRuleKey = 0;
  List<List<int>> _ruleKeys = [];

  late final Computed<bool> hasAcl = derive(
    () =>
        chains.value.isNotEmpty ||
        declares.value.isNotEmpty ||
        members.value.isNotEmpty,
  );

  late final Computed<List<String>> declaredGroupNames = derive(() {
    final seen = <String>{};
    return List.unmodifiable([
      for (final item in declares.value)
        if (item.groupName.trim().isNotEmpty &&
            seen.add(item.groupName.trim()))
          item.groupName.trim(),
    ]);
  });

  int _allocRuleKey() => _nextRuleKey++;

  /// Stable identity key for the rule at [chainIndex]/[ruleIndex].
  int ruleKey(int chainIndex, int ruleIndex) =>
      _ruleKeys[chainIndex][ruleIndex];

  void selectTab(int index) {
    final clamped = index.clamp(0, 1);
    if (tabIndex.peek() != clamped) tabIndex.value = clamped;
  }

  /// Returns an independent [AclConfig], or null when all sections are empty.
  AclConfig? currentConfig() {
    final currentChains = chains.peek();
    final currentDeclares = declares.peek();
    final currentMembers = members.peek();
    if (currentChains.isEmpty &&
        currentDeclares.isEmpty &&
        currentMembers.isEmpty) {
      return null;
    }
    return AclConfig(
      chains: [for (final chain in currentChains) chain.copy()],
      group: currentDeclares.isEmpty && currentMembers.isEmpty
          ? null
          : AclGroupInfo(
              declares: [for (final item in currentDeclares) item.copy()],
              members: List<String>.from(currentMembers),
            ),
    );
  }

  void _emit() => onChanged?.call(currentConfig());

  String generateGroupSecret() => _secretGenerator();

  void clearAcl() {
    _ruleKeys = [];
    batch(() {
      chains.value = const [];
      declares.value = const [];
      members.value = const [];
    });
    _emit();
  }

  void _replaceWith(AclConfig config) {
    final nextChains = <AclChain>[];
    final nextKeys = <List<int>>[];
    for (final chain in config.chains) {
      final (sorted, keys) = _sortChainWithKeys(
        chain.copy(),
        [for (var i = 0; i < chain.rules.length; i++) _allocRuleKey()],
      );
      nextChains.add(sorted);
      nextKeys.add(keys);
    }
    _ruleKeys = nextKeys;
    batch(() {
      chains.value = List.unmodifiable(nextChains);
      declares.value = List.unmodifiable([
        for (final item in config.group?.declares ?? const <AclGroupIdentity>[])
          item.copy(),
      ]);
      members.value = List.unmodifiable(
        config.group?.members ?? const <String>[],
      );
    });
    _emit();
  }

  void dispose() => disposeSignals();
}

(AclChain, List<int>) _sortChainWithKeys(AclChain chain, List<int> keys) {
  final indexed = [
    for (var i = 0; i < chain.rules.length; i++)
      (i, chain.rules[i], keys[i]),
  ];
  indexed.sort((a, b) {
    final cmp = b.$2.priority.compareTo(a.$2.priority);
    return cmp != 0 ? cmp : a.$1.compareTo(b.$1);
  });
  return (
    chain.copyWith(rules: [for (final entry in indexed) entry.$2]),
    [for (final entry in indexed) entry.$3],
  );
}
