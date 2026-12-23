part of 'acl_editor_controller.dart';

/// Chain and rule CRUD operations keeping stable rule identity keys in sync.
extension AclEditorRules on AclEditorController {
  void addChain(AclChain chain) {
    final (sorted, keys) = _sortChainWithKeys(
      chain.copy(),
      [for (var i = 0; i < chain.rules.length; i++) _allocRuleKey()],
    );
    _ruleKeys = [..._ruleKeys, keys];
    chains.value = List.unmodifiable([...chains.peek(), sorted]);
    _emit();
  }

  void updateChain(int index, AclChain updated) {
    final list = [...chains.peek()];
    if (index < 0 || index >= list.length) return;
    final oldKeys = _ruleKeys[index];
    final nextRawKeys = [
      for (var i = 0; i < updated.rules.length; i++)
        i < oldKeys.length ? oldKeys[i] : _allocRuleKey(),
    ];
    final (sorted, keys) = _sortChainWithKeys(updated.copy(), nextRawKeys);
    _ruleKeys[index] = keys;
    list[index] = sorted;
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
    _ruleKeys.removeAt(index);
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
    final (sorted, keys) = _sortChainWithKeys(
      chain.copyWith(rules: [...chain.rules, rule.copy()]),
      [..._ruleKeys[chainIndex], _allocRuleKey()],
    );
    _ruleKeys[chainIndex] = keys;
    list[chainIndex] = sorted;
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
    final (sorted, keys) = _sortChainWithKeys(
      chain.copyWith(rules: rules),
      _ruleKeys[chainIndex],
    );
    _ruleKeys[chainIndex] = keys;
    list[chainIndex] = sorted;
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
    final keys = [..._ruleKeys[chainIndex]]
      ..insert(ruleIndex + 1, _allocRuleKey());
    final (sorted, sortedKeys) = _sortChainWithKeys(
      chain.copyWith(rules: rules),
      keys,
    );
    _ruleKeys[chainIndex] = sortedKeys;
    list[chainIndex] = sorted;
    chains.value = List.unmodifiable(list);
    _emit();
  }

  void removeRule(int chainIndex, int ruleIndex) {
    final list = [...chains.peek()];
    if (chainIndex < 0 || chainIndex >= list.length) return;
    final chain = list[chainIndex];
    if (ruleIndex < 0 || ruleIndex >= chain.rules.length) return;
    final rules = [...chain.rules]..removeAt(ruleIndex);
    _ruleKeys[chainIndex].removeAt(ruleIndex);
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
    final keys = [..._ruleKeys[chainIndex]];
    if (oldIndex < 0 || oldIndex >= rules.length) return;
    var targetIndex = newIndex;
    if (targetIndex > oldIndex) targetIndex -= 1;
    if (targetIndex < 0 || targetIndex >= rules.length) return;
    final moved = rules.removeAt(oldIndex);
    final movedKey = keys.removeAt(oldIndex);
    rules.insert(targetIndex, moved);
    keys.insert(targetIndex, movedKey);
    final count = rules.length;
    final step = count * 100 <= 65535 ? 100 : math.max(1, 65535 ~/ count);
    for (var i = 0; i < count; i++) {
      rules[i] = rules[i].copyWith(
        priority: ((count - i) * step).clamp(0, 65535),
      );
    }
    _ruleKeys[chainIndex] = keys;
    list[chainIndex] = chain.copyWith(rules: rules);
    chains.value = List.unmodifiable(list);
    _emit();
  }
}
