import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../../controllers/bookmarks/bookmarks_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/context_menu/m3e_menu_anchor.dart';

/// Filter menu in the bookmarks app bar, reusing [M3EMenuAnchor] with grouped
/// single-select categories, multi-select tags, and a clear action.
class BookmarksFilterMenu extends StatelessWidget {
  const BookmarksFilterMenu({super.key, required this.controller});

  final BookmarksController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SignalBuilder(
      builder: (context) {
        final categories = controller.categoryOptions.value;
        final tags = controller.tagOptions.value;
        final selectedCategory = controller.category.value;
        final selectedTags = controller.tags.value;
        final activeCount = controller.activeFilterCount.value;
        final hasOptions = categories.isNotEmpty || tags.isNotEmpty;

        final groups = <List<M3EMenuAction>>[
          if (categories.isNotEmpty)
            [
              for (final category in categories)
                M3EMenuAction(
                  label: category,
                  selected: selectedCategory == category,
                  closeOnSelect: false,
                  onPressed: () => controller.toggleCategory(category),
                ),
            ],
          if (tags.isNotEmpty)
            [
              for (final tag in tags)
                M3EMenuAction(
                  label: '#$tag',
                  selected: selectedTags.contains(tag),
                  closeOnSelect: false,
                  onPressed: () => controller.toggleTag(tag),
                ),
            ],
          if (!hasOptions)
            [M3EMenuAction(label: l10n.bookmarksNoFilters, maxLines: null)],
          if (hasOptions || activeCount > 0)
            [
              M3EMenuAction(
                icon: Icons.filter_list_off_rounded,
                label: l10n.bookmarksClearFilters,
                onPressed: activeCount > 0 ? controller.clearFilters : null,
              ),
            ],
        ];

        return M3EMenuAnchor(
          groups: groups,
          childBuilder: (context, menu) => IconButton(
            icon: Badge.count(
              count: activeCount,
              isLabelVisible: activeCount > 0,
              child: const Icon(Icons.filter_list_rounded),
            ),
            tooltip: l10n.bookmarksFilters,
            onPressed: menu.toggleFromAnchor,
          ),
        );
      },
    );
  }
}
