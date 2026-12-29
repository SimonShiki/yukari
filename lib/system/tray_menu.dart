/// The tray context menu: a plain description the platform adapter turns into
/// a native menu, and the tests read without any plugin.
final class TrayMenu {
  const TrayMenu(this.entries);

  final List<TrayMenuEntry> entries;
}

/// One row of a [TrayMenu].
sealed class TrayMenuEntry {
  const TrayMenuEntry();
}

/// A divider between groups of rows.
final class TrayMenuSeparator extends TrayMenuEntry {
  const TrayMenuSeparator();
}

/// One row of the menu: a command, a section label, or a network to toggle.
///
/// Rows are flat on purpose. The network rows used to sit in a submenu, but no
/// platform's native menu reserves room for a submenu arrow next to a long
/// label and the arrow overlapped the text, so the list is a top-level section
/// instead.
final class TrayMenuItem extends TrayMenuEntry {
  const TrayMenuItem({
    required this.id,
    required this.label,
    this.checked,
    this.enabled = true,
    this.onSelected,
  });

  /// Stable across rebuilds, so the platform can update this row in place.
  final String id;
  final String label;

  /// Whether the row shows a check mark, or null when it is a plain action.
  final bool? checked;
  final bool enabled;
  final void Function()? onSelected;
}
