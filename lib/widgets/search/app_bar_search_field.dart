import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';

import '../../utils/design_tokens.dart';

/// Flat search bar for an [AppBar.bottom] slot, constrained to
/// [AppLayout.readableMaxWidth]. Only the trailing clear button subscribes to
/// [hasQuery], so typing does not rebuild the field itself.
class AppBarSearchField extends StatelessWidget implements PreferredSizeWidget {
  const AppBarSearchField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.clearTooltip,
    required this.hasQuery,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final String hintText;
  final String clearTooltip;
  final ReadonlySignal<bool> hasQuery;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Size get preferredSize => const Size.fromHeight(72);

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppLayout.readableMaxWidth),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: SearchBar(
          controller: controller,
          hintText: hintText,
          leading: const Icon(Icons.search_rounded),
          // Part of the app bar, so it casts no shadow of its own.
          elevation: const WidgetStatePropertyAll<double>(0),
          onChanged: onChanged,
          trailing: [
            SignalBuilder(
              builder: (context) => hasQuery.value
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      tooltip: clearTooltip,
                      onPressed: onClear,
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    ),
  );
}
