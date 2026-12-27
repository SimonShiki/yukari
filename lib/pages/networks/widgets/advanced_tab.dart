import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/networks/network_editor_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../utils/design_tokens.dart';
import '../../../widgets/empty_state/empty_state.dart';
import '../../../widgets/restart_bar/restart_bar.dart';
import 'advanced_tab_sections.dart';

/// The Advanced tab: every section the editor offers, with search filtering,
/// auto-expansion during search, and customized-count badges per section.
class EditorAdvancedTab extends StatefulWidget {
  const EditorAdvancedTab({
    super.key,
    required this.controller,
    required this.formKey,
    this.onChanged,
  });

  final NetworkEditorController controller;
  final GlobalKey<FormState> formKey;
  final VoidCallback? onChanged;

  @override
  State<EditorAdvancedTab> createState() => _EditorAdvancedTabState();
}

class _EditorAdvancedTabState extends State<EditorAdvancedTab> {
  final _searchController = TextEditingController();
  final _query = ValueNotifier<String>('');

  @override
  void dispose() {
    _searchController.dispose();
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final entries = buildAdvancedSectionEntries(widget.controller, l10n);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Form(
      key: widget.formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      onChanged: widget.onChanged,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final margin = pageMarginFor(constraints.maxWidth);
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(margin, 20, margin, 32 + bottomInset),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppLayout.readableMaxWidth,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: SearchBar(
                        controller: _searchController,
                        hintText: l10n.advancedFilterHint,
                        leading: const Icon(Icons.search_rounded),
                        elevation: const WidgetStatePropertyAll<double>(0),
                        onChanged: (value) => _query.value = value,
                        trailing: [
                          ValueListenableBuilder<String>(
                            valueListenable: _query,
                            builder: (context, value, _) => value.isEmpty
                                ? const SizedBox.shrink()
                                : IconButton(
                                    icon: const Icon(Icons.clear_rounded),
                                    tooltip: l10n.bookmarksSearchClear,
                                    onPressed: () {
                                      _searchController.clear();
                                      _query.value = '';
                                    },
                                  ),
                          ),
                        ],
                      ),
                    ),
                    ValueListenableBuilder<String>(
                      valueListenable: _query,
                      builder: (context, rawQuery, _) {
                        final needle = rawQuery.trim().toLowerCase();
                        final filtering = needle.isNotEmpty;
                        var matches = 0;
                        final children = <Widget>[];
                        for (final entry in entries) {
                          final match =
                              !filtering || entry.keywords.contains(needle);
                          if (match) matches++;
                          // Keep non-matching sections mounted so their form
                          // fields keep validating and preserving state.
                          children.add(
                            Visibility(
                              visible: match,
                              maintainState: true,
                              child: Padding(
                                padding: EdgeInsets.only(
                                  bottom: match ? 32 : 0,
                                ),
                                child: entry.build(filtering ? true : null),
                              ),
                            ),
                          );
                        }
                        if (filtering && matches == 0) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              EmptyState(
                                icon: Icons.search_off_rounded,
                                title: l10n.advancedFilterNoResults,
                                message: l10n.advancedFilterHint,
                              ),
                              ...children,
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: children,
                        );
                      },
                    ),
                    SignalBuilder(
                      builder: (context) => RestartBarSpacer(
                        visible: () => widget.controller.showRestartBar.value,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
