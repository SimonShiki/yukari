import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/l10n.dart';

import 'package:yukari_core/diagnostics/validation_rules.dart';
import 'package:yukari_core/models/models.dart';

import '../../../utils/design_tokens.dart';
import '../../../utils/validator.dart';
import '../../../widgets/dialog/confirm_dialog.dart';
import '../../../widgets/form_section/form_segments.dart';
import '../../../widgets/select_item/select_item.dart';

/// Asks for one listener address; null when dismissed or still invalid.
Future<String?> showListenerDialog(
  BuildContext context, {
  String? listener,
  int defaultPort = 11010,
  bool allowDynamicPort = true,
  String? Function(String listener)? conflictCheck,
}) => showDialog<String>(
  context: context,
  useRootNavigator: false,
  builder: (context) => _ListenerDialog(
    listener: listener,
    defaultPort: defaultPort,
    allowDynamicPort: allowDynamicPort,
    conflictCheck: conflictCheck,
  ),
);

class _ListenerDialog extends StatefulWidget {
  const _ListenerDialog({
    this.listener,
    this.defaultPort = 11010,
    this.allowDynamicPort = true,
    this.conflictCheck,
  });

  final String? listener;
  final int defaultPort;
  final bool allowDynamicPort;
  final String? Function(String listener)? conflictCheck;

  @override
  State<_ListenerDialog> createState() => _ListenerDialogState();
}

class _ListenerDialogState extends State<_ListenerDialog> {
  final _formKey = GlobalKey<FormState>();
  final _portFieldKey = GlobalKey<FormFieldState<String>>();
  bool _submitted = false;
  late final ParsedListenerUri? _initial = widget.listener == null
      ? null
      : parseListenerUri(widget.listener!);
  late bool _dynamicPort = widget.allowDynamicPort && _initial?.port == 0;
  late String _lastFixedPort = _dynamicPort
      ? '${widget.defaultPort}'
      : '${_initial?.port ?? widget.defaultPort}';
  late final _host = TextEditingController(text: _initial?.host ?? '0.0.0.0');
  late final _port = TextEditingController(
    text: _dynamicPort ? '0' : _lastFixedPort,
  );
  late NodeProtocol _protocol = _schemeOf(_initial?.scheme) ?? NodeProtocol.tcp;

  /// The protocol an edited listener already uses, when it is one we offer.
  static NodeProtocol? _schemeOf(String? scheme) {
    for (final protocol in NodeProtocol.values) {
      if (protocol.name == scheme) return protocol;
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

  void _setDynamicPort(bool enabled) {
    if (enabled == _dynamicPort) return;
    if (enabled) {
      final current = int.tryParse(_port.text.trim());
      if (current != null && current >= 1 && current <= 65535) {
        _lastFixedPort = '$current';
      }
      setState(() {
        _dynamicPort = true;
        _port.text = '0';
      });
      _portFieldKey.currentState?.validate();
    } else {
      setState(() {
        _dynamicPort = false;
        _port.text = _lastFixedPort;
      });
      _revalidatePort();
    }
  }

  String? _validatePort(String? value) {
    if (_submitted || _dynamicPort) return null;
    final text = value ?? '';
    final portError = validatePort(text, allowZero: widget.allowDynamicPort);
    if (portError != null) return portError;
    final port = int.parse(text.trim());
    if (port == 0) return null;
    final check = widget.conflictCheck;
    if (check == null) return null;
    final host = _host.text.trim();
    if (validateHost(host) != null) return null;
    return check(formatListenerUri(_protocol.name, host, port));
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    _submitted = true;
    Navigator.of(context).pop(
      formatListenerUri(
        _protocol.name,
        _host.text.trim(),
        _dynamicPort ? 0 : int.parse(_port.text.trim()),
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
                  borderRadius: const BorderRadius.all(
                    Radius.circular(AppRadii.medium),
                  ),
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
                if (widget.allowDynamicPort)
                  Material(
                    color: Theme.of(context).colorScheme.surfaceContainer,
                    borderRadius: const BorderRadius.all(
                      Radius.circular(AppRadii.medium),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: SwitchSegment(
                      icon: Icons.shuffle_rounded,
                      title: l10n.networkDynamicPort,
                      subtitle: l10n.networkDynamicPortSubtitle,
                      value: _dynamicPort,
                      onChanged: _setDynamicPort,
                    ),
                  ),
                TextFormField(
                  key: _portFieldKey,
                  controller: _port,
                  enabled: !_dynamicPort,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: l10n.networkPort,
                    helperText: widget.allowDynamicPort
                        ? l10n.networkListenerPortHelper
                        : l10n.networkPortHelper,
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
        M3EButton(
          style: M3EButtonStyle.text,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        M3EButton(
          style: M3EButtonStyle.filled,
          onPressed: _save,
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
