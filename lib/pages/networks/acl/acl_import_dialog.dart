import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yukari_core/models/acl.dart';

import '../../../controllers/networks/acl_codec.dart';
import '../../../controllers/networks/network_page_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../utils/file_read.dart';
import '../../../widgets/dialog/confirm_dialog.dart';

/// Prompts the user to paste or pick an ACL TOML/JSON configuration.
/// Returns the parsed and validated [AclConfig] when accepted.
Future<AclConfig?> showAclImportDialog(
  BuildContext context, {
  Future<String?> Function()? onPickFile,
}) => showDialog<AclConfig>(
  context: context,
  useRootNavigator: false,
  builder: (context) => _AclImportDialog(onPickFile: onPickFile),
);

class _AclImportDialog extends StatefulWidget {
  const _AclImportDialog({this.onPickFile});

  final Future<String?> Function()? onPickFile;

  @override
  State<_AclImportDialog> createState() => _AclImportDialogState();
}

class _AclImportDialogState extends State<_AclImportDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      String? content;
      if (widget.onPickFile case final picker?) {
        content = await picker();
      } else {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const ['toml', 'json'],
        );
        if (file == null) return;
        final bytes = await readPickedFile(
          file,
          maxBytes: maxImportedConfigBytes,
        );
        content = utf8.decode(bytes);
      }
      if (content == null || !mounted) return;
      _text.text = content;
      setState(() => _error = null);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = context.l10n.aclImportInvalid('$error'));
    }
  }

  void _submit() {
    try {
      Navigator.of(context).pop(parseAclText(_text.text));
    } on FormatException catch (error) {
      setState(() => _error = context.l10n.aclImportInvalid(error.message));
    } on Object catch (error) {
      setState(() => _error = context.l10n.aclImportInvalid('$error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.aclImportDialogTitle),
      content: SizedBox(
        width: dialogContentWidth(context),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              TextField(
                controller: _text,
                maxLines: 10,
                minLines: 5,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: InputDecoration(
                  hintText: l10n.aclImportHint,
                  errorText: _error,
                  border: const OutlineInputBorder(),
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: M3EButton.icon(
                  style: M3EButtonStyle.text,
                  onPressed: _pickFile,
                  icon: const Icon(Icons.upload_file_rounded),
                  label: Text(l10n.aclImportPickFile),
                ),
              ),
            ],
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
          onPressed: _submit,
          child: Text(l10n.aclImportAction),
        ),
      ],
    );
  }
}
