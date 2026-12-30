import 'package:material_ui/material_ui.dart';
import 'package:signals_flutter/signals_flutter.dart';
import 'package:yukari_core/models/log_entry.dart';

import '../../../../widgets/log_view/anchored_log_list.dart';
import 'log_entry_tile.dart';

/// Log entries, newest first, that keep the entries in view still while
/// newer ones arrive, unless the newest entry is the one being viewed.
class LogEntryList extends StatelessWidget {
  const LogEntryList({
    super.key,
    required this.entries,
    required this.isExpanded,
    required this.onToggle,
  });

  final List<LogEntry> entries;
  final ReadonlySignal<bool> Function(LogEntry entry) isExpanded;
  final ValueChanged<LogEntry> onToggle;

  @override
  Widget build(BuildContext context) => AnchoredLogList<LogEntry, LogEntry>(
    items: entries,
    keyOf: (entry) => entry,
    itemBuilder: (context, entry, index, totalCount, key) => SignalBuilder(
      key: key,
      builder: (context) => LogEntryTile(
        entry: entry,
        index: index,
        totalCount: totalCount,
        expanded: isExpanded(entry).value,
        onToggle: () => onToggle(entry),
      ),
    ),
  );
}
