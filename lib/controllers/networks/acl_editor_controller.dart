import 'dart:math' as math;

import 'package:signals/signals.dart';
import 'package:yukari_core/models/acl.dart';

import '../../signals/locale.dart';
import '../../utils/crypto_utils.dart';
import '../../utils/file_save.dart';
import '../signal_scope.dart';
import 'acl_codec.dart';
import 'acl_templates.dart';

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
    chains = own(
      List.unmodifiable([
        for (final chain in copy?.chains ?? const <AclChain>[])
          _sortChainRules(chain),
      ]),
    );
    declares = own(
      List.unmodifiable([
        for (final item in copy?.group?.declares ?? const <AclGroupIdentity>[])
          item.copy(),
      ]),
    );
    members = own(
      List.unmodifiable(copy?.group?.members ?? const <String>[]),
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

  void addChain(AclChain chain) {
    chains.value = List.unmodifiable([
      ...chains.peek(),
      _sortChainRules(chain.copy()),
    ]);
    _emit();
  }

  void updateChain(int index, AclChain updated) {
    final list = [...chains.peek()];
    if (index < 0 || index >= list.length) return;
    list[index] = _sortChainRules(updated.copy());
    chains.value = List.unmodifiable(list);
    _emit();
  }

  void toggleChainEnabled(int index, bool enabled) {
    final list = [...chains.peek()];
    if (index < 0 || index >= list.length) return;
    list[index] = list[index].copyWith(enabled: enabled);
    chains.value = List.unmodifiable(list);
    _emit();
  }

  void removeChain(int index) {
    final list = [...chains.peek()];
    if (index < 0 || index >= list.length) return;
    list.removeAt(index);
    chains.value = List.unmodifiable(list);
    _emit();
  }

  /// Suggested priority for a new rule appended to the chain at [chainIndex].
  int suggestedNextPriority(int chainIndex) {
    final list = chains.peek();
    if (chainIndex < 0 || chainIndex >= list.length) return 1000;
    final rules = list[chainIndex].rules;
    if (rules.isEmpty) return 1000;
    final minPriority = rules.map((r) => r.priority).reduce(math.min);
    return math.max(0, minPriority - 100);
  }

  void addRule(int chainIndex, AclRule rule) {
    final list = [...chains.peek()];
    if (chainIndex < 0 || chainIndex >= list.length) return;
    final chain = list[chainIndex];
    list[chainIndex] = _sortChainRules(
      chain.copyWith(rules: [...chain.rules, rule.copy()]),
    );
    chains.value = List.unmodifiable(list);
    _emit();
  }

  void updateRule(int chainIndex, int ruleIndex, AclRule rule) {
    final list = [...chains.peek()];
    if (chainIndex < 0 || chainIndex >= list.length) return;
    final chain = list[chainIndex];
    if (ruleIndex < 0 || ruleIndex >= chain.rules.length) return;
    final rules = [...chain.rules];
    rules[ruleIndex] = rule.copy();
    list[chainIndex] = _sortChainRules(chain.copyWith(rules: rules));
    chains.value = List.unmodifiable(list);
    _emit();
  }

  void toggleRuleEnabled(int chainIndex, int ruleIndex, bool enabled) {
    final list = [...chains.peek()];
    if (chainIndex < 0 || chainIndex >= list.length) return;
    final chain = list[chainIndex];
    if (ruleIndex < 0 || ruleIndex >= chain.rules.length) return;
    final rules = [...chain.rules];
    rules[ruleIndex] = rules[ruleIndex].copyWith(enabled: enabled);
    list[chainIndex] = chain.copyWith(rules: rules);
    chains.value = List.unmodifiable(list);
    _emit();
  }

  void duplicateRule(int chainIndex, int ruleIndex) {
    final list = [...chains.peek()];
    if (chainIndex < 0 || chainIndex >= list.length) return;
    final chain = list[chainIndex];
    if (ruleIndex < 0 || ruleIndex >= chain.rules.length) return;
    final source = chain.rules[ruleIndex];
    final copy = source.copyWith(
      name: source.name.isEmpty ? '' : '${source.name}_copy',
    );
    final rules = [...chain.rules]..insert(ruleIndex + 1, copy);
    list[chainIndex] = _sortChainRules(chain.copyWith(rules: rules));
    chains.value = List.unmodifiable(list);
    _emit();
  }

  void removeRule(int chainIndex, int ruleIndex) {
    final list = [...chains.peek()];
    if (chainIndex < 0 || chainIndex >= list.length) return;
    final chain = list[chainIndex];
    if (ruleIndex < 0 || ruleIndex >= chain.rules.length) return;
    final rules = [...chain.rules]..removeAt(ruleIndex);
    list[chainIndex] = chain.copyWith(rules: rules);
    chains.value = List.unmodifiable(list);
    _emit();
  }

  /// Moves a rule within its chain and recalculates descending priorities.
  void reorderRule(int chainIndex, int oldIndex, int newIndex) {
    final list = [...chains.peek()];
    if (chainIndex < 0 || chainIndex >= list.length) return;
    final chain = list[chainIndex];
    final rules = [...chain.rules];
    if (oldIndex < 0 || oldIndex >= rules.length) return;
    var targetIndex = newIndex;
    if (targetIndex > oldIndex) targetIndex -= 1;
    if (targetIndex < 0 || targetIndex >= rules.length) return;
    final moved = rules.removeAt(oldIndex);
    rules.insert(targetIndex, moved);
    final count = rules.length;
    final step = count * 100 <= 65535 ? 100 : math.max(1, 65535 ~/ count);
    for (var i = 0; i < count; i++) {
      rules[i] = rules[i].copyWith(
        priority: ((count - i) * step).clamp(0, 65535),
      );
    }
    list[chainIndex] = chain.copyWith(rules: rules);
    chains.value = List.unmodifiable(list);
    _emit();
  }

  void addGroup(AclGroupIdentity identity) {
    final name = identity.groupName.trim();
    if (name.isEmpty) return;
    final existing = declares.peek();
    if (existing.any((item) => item.groupName.trim() == name)) return;
    declares.value = List.unmodifiable([
      ...existing,
      identity.copyWith(groupName: name),
    ]);
    _emit();
  }

  void updateGroup(int index, AclGroupIdentity updated) {
    final list = [...declares.peek()];
    if (index < 0 || index >= list.length) return;
    final oldName = list[index].groupName.trim();
    final newName = updated.groupName.trim();
    if (newName.isEmpty) return;
    if (newName != oldName &&
        list.any((item) => item.groupName.trim() == newName)) {
      return;
    }
    list[index] = updated.copyWith(groupName: newName);
    batch(() {
      declares.value = List.unmodifiable(list);
      if (oldName != newName) {
        _renameGroupReferences(oldName, newName);
      }
    });
    _emit();
  }

  void removeGroup(int index) {
    final list = [...declares.peek()];
    if (index < 0 || index >= list.length) return;
    final removedName = list.removeAt(index).groupName.trim();
    batch(() {
      declares.value = List.unmodifiable(list);
      final currentMembers = members.peek();
      if (currentMembers.contains(removedName)) {
        members.value = List.unmodifiable([
          for (final m in currentMembers)
            if (m != removedName) m,
        ]);
      }
    });
    _emit();
  }

  void toggleMember(String groupName, bool selected) {
    final name = groupName.trim();
    if (name.isEmpty) return;
    final current = [...members.peek()];
    if (selected) {
      if (current.contains(name)) return;
      current.add(name);
    } else {
      if (!current.remove(name)) return;
    }
    members.value = List.unmodifiable(current);
    _emit();
  }

  void addMember(String groupName) => toggleMember(groupName, true);

  void removeMember(String groupName) => toggleMember(groupName, false);

  void applyTemplate(AclTemplateKind kind) {
    _replaceWith(buildAclTemplate(kind, secretGenerator: _secretGenerator));
    showMessage?.call(l10n.value.aclTemplateApplied);
  }

  /// Parses [raw] TOML/JSON ACL config and replaces state, returning an error
  /// message on failure or null on success.
  String? importFromText(String raw) {
    try {
      final parsed = parseAclText(raw);
      _replaceWith(parsed);
      showMessage?.call(l10n.value.aclImportSuccess);
      return null;
    } on FormatException catch (error) {
      return l10n.value.aclImportInvalid(error.message);
    } on Object catch (error) {
      return l10n.value.aclImportInvalid('$error');
    }
  }

  Future<void> exportToml(String networkName) => _export(
    networkName,
    extension: 'toml',
    mimeType: 'application/toml',
    encode: exportAclToml,
  );

  Future<void> exportJson(String networkName) => _export(
    networkName,
    extension: 'json',
    mimeType: 'application/json',
    encode: exportAclJson,
  );

  void clearAcl() {
    batch(() {
      chains.value = const [];
      declares.value = const [];
      members.value = const [];
    });
    _emit();
  }

  void _replaceWith(AclConfig config) {
    batch(() {
      chains.value = List.unmodifiable([
        for (final chain in config.chains) _sortChainRules(chain.copy()),
      ]);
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

  void _renameGroupReferences(String oldName, String newName) {
    final currentMembers = members.peek();
    if (currentMembers.contains(oldName)) {
      final seen = <String>{};
      members.value = List.unmodifiable([
        for (final m in currentMembers)
          if (seen.add(m == oldName ? newName : m))
            m == oldName ? newName : m,
      ]);
    }

    var changedAnyChain = false;
    final nextChains = <AclChain>[];
    for (final chain in chains.peek()) {
      var changedChain = false;
      final nextRules = <AclRule>[];
      for (final rule in chain.rules) {
        final nextSource = _replaceName(rule.sourceGroups, oldName, newName);
        final nextDest = _replaceName(rule.destinationGroups, oldName, newName);
        if (nextSource != null || nextDest != null) {
          changedChain = true;
          nextRules.add(
            rule.copyWith(
              sourceGroups: nextSource ?? rule.sourceGroups,
              destinationGroups: nextDest ?? rule.destinationGroups,
            ),
          );
        } else {
          nextRules.add(rule);
        }
      }
      if (changedChain) {
        changedAnyChain = true;
        nextChains.add(chain.copyWith(rules: nextRules));
      } else {
        nextChains.add(chain);
      }
    }
    if (changedAnyChain) chains.value = List.unmodifiable(nextChains);
  }

  Future<void> _export(
    String networkName, {
    required String extension,
    required String mimeType,
    required String Function(AclConfig) encode,
  }) async {
    final config = currentConfig() ?? AclConfig();
    final safeName = networkName
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_')
        .trim();
    final fileName = '${safeName.isEmpty ? 'acl' : '$safeName-acl'}.$extension';
    try {
      final content = encode(config);
      final written = await (saveExportFile != null
          ? saveExportFile!(fileName, content, mimeType)
          : saveTextFile(fileName, content, mimeType: mimeType));
      if (written) showMessage?.call(l10n.value.aclExportSuccess);
    } catch (error) {
      showMessage?.call(l10n.value.aclExportFailed('$error'));
    }
  }

  void dispose() => disposeSignals();
}

AclChain _sortChainRules(AclChain chain) {
  final indexed = [for (var i = 0; i < chain.rules.length; i++) (i, chain.rules[i])];
  indexed.sort((a, b) {
    final cmp = b.$2.priority.compareTo(a.$2.priority);
    return cmp != 0 ? cmp : a.$1.compareTo(b.$1);
  });
  return chain.copyWith(rules: [for (final entry in indexed) entry.$2]);
}

List<String>? _replaceName(List<String> list, String oldName, String newName) {
  if (!list.contains(oldName)) return null;
  final seen = <String>{};
  return [
    for (final item in list)
      if (seen.add(item == oldName ? newName : item))
        item == oldName ? newName : item,
  ];
}
