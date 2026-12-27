import 'package:material_ui/material_ui.dart';

import 'package:yukari_core/models/instance.dart';

class NetworkCardData {
  const NetworkCardData({
    required this.id,
    required this.name,
    required this.status,
    required this.running,
    VoidCallback? onOpen,
    required this.onEdit,
    required this.onShare,
    required this.onExport,
    required this.onLog,
    required this.onDelete,
    this.onToggle,
    this.busy = false,
    this.errorMessage,
    this.virtualIp,
    this.peerCount,
  });

  /// Key of the network in the saved network collection.
  final String id;
  final String name;
  final InstanceStatus status;
  final bool running;
  final bool busy;
  final String? errorMessage;
  final String? virtualIp;
  final int? peerCount;
  final VoidCallback onEdit;
  final VoidCallback onShare;
  final VoidCallback onExport;
  final VoidCallback onLog;
  final Future<void> Function() onDelete;
  final ValueChanged<bool>? onToggle;
}
