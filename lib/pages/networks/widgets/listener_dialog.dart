import 'package:material_ui/material_ui.dart';

import '../../../l10n/l10n.dart';

import 'package:yukari_core/models/models.dart';

import '../../../utils/validator.dart';
import '../../../widgets/dialog/confirm_dialog.dart';
import '../../../widgets/select_item/select_item.dart';

/// Asks for one listener address; null when dismissed or still invalid.
Future<Uri?> showListenerDialog(
  BuildContext context, {
  Uri? listener,
  int defaultPort = 11010,
  String? Function(Uri listener)? conflictCheck,
}) => showDialog<Uri>(
  context: context,
  useRootNavigator: false,
  builder: (context) => _ListenerDialog(
    listener: listener,
    defaultPort: defaultPort,
    conflictCheck: conflictCheck,
  ),
);

class _ListenerDialog extends StatefulWidget {
  const _ListenerDialog({
    this.listener,
    this.defaultPort = 11010,
    this.conflictCheck,
  });

  final Uri? listener;
  final int defaultPort;
  final String? Function(Uri listener)? conflictCheck;

  @override
  State<_ListenerDialog> createState() => _ListenerDialogState();
}

class _ListenerDialogState extends State<_ListenerDialog> {
  final _formKey = GlobalKey<FormState>();
  final _portFieldKey = GlobalKey<FormFieldState<String>>();
  bool _submitted = false;
  late final _host = TextEditingController(
    text: widget.listener?.host ?? '0.0.0.0',
  );
  late final _port = TextEditingController(
    text: '${widget.listener?.port ?? widget.defaultPort}',
  );
  late NodeProtocol _protocol = _schemeOf(widget.listener) ?? NodeProtocol.tcp;

  /// The protocol an edited listener already uses, when it is one we offer.
  static NodeProtocol? _schemeOf(Uri? listener) {
    for (final protocol in NodeProtocol.values) {
      if (protocol.name == listener?.scheme) return protocol;
    }
    return null;
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  void _revalidatePort() {
    if (widget.conflictCheck != null && _port.text.trim().isNotEmpty) {
      _portFieldKey.currentState?.validate();
    }
  }

  String? _validatePort(String? value) {
    if (_submitted) return null;
    final text = value ?? '';
    final portError = validatePort(text);
    if (portError != null) return portError;
    final check = widget.conflictCheck;
    if (check == null) return null;
    final host = _host.text.trim();
    if (validateHost(host) != null) return null;
    return check(
      Uri(
        scheme: _protocol.name,
        host: host,
        port: int.parse(text.trim()),
      ),
    );
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    _submitted = true;
    Navigator.of(context).pop(
      Uri(
        scheme: _protocol.name,
        host: _host.text.trim(),
        port: int.parse(_port.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(
        widget.listener == null
            ? l10n.networkAddListener
            : l10n.networkEditListenerNamed(widget.listener.toString()),
      ),
      content: SizedBox(
        width: dialogContentWidth(context),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Material(
                  color: Theme.of(context).colorScheme.surfaceContainer,
                  borderRadius: const BorderRadius.all(Radius.circular(12)),
                  clipBehavior: Clip.antiAlias,
                  child: SelectItem<NodeProtocol>(
                    icon: Icons.settings_ethernet_rounded,
                    label: l10n.networkProtocol,
                    value: _protocol,
                    options: NodeProtocol.values,
                    labelOf: (protocol) => protocol.name.toUpperCase(),
                    onSelected: (protocol) {
                      setState(() => _protocol = protocol);
                      _revalidatePort();
                    },
                  ),
                ),
                TextFormField(
                  controller: _host,
                  decoration: InputDecoration(
                    labelText: l10n.networkHost,
                    helperText: l10n.networkListenHostHelper,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => _revalidatePort(),
                  validator: (value) => validateHost(value ?? ''),
                ),
                TextFormField(
                  key: _portFieldKey,
                  controller: _port,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: l10n.networkPort,
                    helperText: l10n.networkPortHelper,
                    border: const OutlineInputBorder(),
                  ),
                  validator: _validatePort,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.commonSave)),
      ],
    );
  }
}
