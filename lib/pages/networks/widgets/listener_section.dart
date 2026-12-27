import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/diagnostics/validation_rules.dart';

import '../../../controllers/networks/network_editor_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/form_section/form_section.dart';
import '../../../widgets/list_editor/list_editor_segments.dart';
import 'listener_dialog.dart';

/// A listener list editor, shared by the listeners and the mapped listeners.
class EditorListenerSection extends StatelessWidget {
  const EditorListenerSection({
    super.key,
    required this.controller,
    required this.list,
    required this.title,
    required this.description,
    this.collapsible = true,
    this.badge,
    this.forceExpanded,
  });

  final NetworkEditorController controller;

  /// Which of the network's two listener lists this section edits.
  final ListenerList list;
  final String title;
  final String description;

  /// The listeners section is always open; the mapped listeners collapse.
  final bool collapsible;
  final Widget? badge;
  final bool? forceExpanded;

  List<String> get _shown => list == ListenerList.local
      ? controller.listeners.value
      : [for (final u in controller.mappedListeners.value) u.toString()];

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      final l10n = context.l10n;
      final listeners = _shown;
      return FormSection(
        title: title,
        icon: Icons.podcasts_rounded,
        description: description,
        collapsible: collapsible,
        badge: badge,
        forceExpanded: forceExpanded,
        footer: M3EButton.icon(
          onPressed: () => _add(context),
          icon: const Icon(Icons.add_rounded),
          label: Text(l10n.networkAddListeners(title)),
          style: M3EButtonStyle.tonal,
        ),
        onTap: listeners.isEmpty
            ? null
            : (index) => _edit(context, listeners, index),
        semanticLabelBuilder: listeners.isEmpty
            ? null
            : (index) => l10n.networkEditListenerNamed(listeners[index]),
        children: [
          if (listeners.isEmpty)
            EmptyListSegment(
              icon: Icons.podcasts_rounded,
              text: l10n.networkNoListeners(title),
            )
          else
            for (final listener in listeners) _row(context, listener),
        ],
      );
    },
  );

  Widget _row(BuildContext context, String listener) {
    final colors = Theme.of(context).colorScheme;
    final conflict = list == ListenerList.local
        ? controller.localListenerConflict(listener, replacing: listener)
        : null;
    final parsed = parseListenerUri(listener);
    final summary = parsed == null
        ? listener
        : switch (parsed.port) {
            null => '${parsed.scheme.toUpperCase()} • ${parsed.host}',
            0 =>
              '${parsed.scheme.toUpperCase()} • ${parsed.host}:0 (${context.l10n.networkDynamicPortLabel})',
            final port =>
              '${parsed.scheme.toUpperCase()} • ${parsed.host}:$port',
          };
    final address = Text(summary);
    return ListEntrySegment(
      icon: Icons.podcasts_rounded,
      shape: Shapes.c9SidedCookie,
      color: colors.secondaryContainer,
      onColor: colors.onSecondaryContainer,
      headline: listener,
      supporting: conflict == null
          ? address
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                address,
                Text(conflict, style: TextStyle(color: colors.error)),
              ],
            ),
      deleteTooltip: context.l10n.networkDeleteListener,
      onDelete: () => controller.removeListener(list, listener),
    );
  }

  Future<void> _add(BuildContext context) async {
    final isLocal = list == ListenerList.local;
    final picked = await showListenerDialog(
      context,
      defaultPort: isLocal ? controller.nextLocalListenerPort() : 11010,
      allowDynamicPort: isLocal,
      conflictCheck: isLocal
          ? (candidate) => controller.localListenerConflict(candidate)
          : null,
    );
    if (picked != null) controller.setListener(list, picked);
  }

  Future<void> _edit(
    BuildContext context,
    List<String> listeners,
    int index,
  ) async {
    final previous = listeners[index];
    final isLocal = list == ListenerList.local;
    final picked = await showListenerDialog(
      context,
      listener: previous,
      allowDynamicPort: isLocal,
      conflictCheck: isLocal
          ? (candidate) =>
                controller.localListenerConflict(candidate, replacing: previous)
          : null,
    );
    if (picked != null) {
      controller.setListener(list, picked, previous: previous);
    }
  }
}
