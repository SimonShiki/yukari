part of 'acl_editor_controller.dart';

/// Group declarations, local memberships, and cross-rule reference helpers.
extension AclEditorGroups on AclEditorController {
  /// Number of rules referencing [groupName] in source or destination groups.
  int rulesReferencingGroupCount(String groupName) {
    final name = groupName.trim();
    if (name.isEmpty) return 0;
    var count = 0;
    for (final chain in chains.peek()) {
      for (final rule in chain.rules) {
        if (rule.sourceGroups.contains(name) ||
            rule.destinationGroups.contains(name)) {
          count++;
        }
      }
    }
    return count;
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

  /// Removes a declared group and its local membership while intentionally
  /// keeping rule references intact so removing a declaration never broadens
  /// an Allow/Drop rule to match all traffic.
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
