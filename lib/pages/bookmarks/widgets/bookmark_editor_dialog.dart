import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/bookmarks/bookmarks_controller.dart';
import '../../../l10n/l10n.dart';

import 'package:yukari_core/models/bookmark.dart';

import '../../../widgets/dialog/confirm_dialog.dart';
import '../../../widgets/node_form/node_form_fields.dart';

/// Asks for one bookmark's fields and returns them, or null when dismissed.
Future<BookmarkDraft?> showBookmarkEditorDialog(
  BuildContext context, {
  Bookmark? initial,
}) => showDialog<BookmarkDraft>(
  context: context,
  useRootNavigator: false,
  builder: (context) => _BookmarkEditorDialog(initial: initial),
);

class _BookmarkEditorDialog extends StatefulWidget {
  const _BookmarkEditorDialog({this.initial});

  final Bookmark? initial;

  @override
  State<_BookmarkEditorDialog> createState() => _BookmarkEditorDialogState();
}

class _BookmarkEditorDialogState extends State<_BookmarkEditorDialog> {
  final _nodeKey = GlobalKey<NodeFormFieldsState>();
  late final _description = TextEditingController(
    text: widget.initial?.description ?? '',
  );
  late final _category = TextEditingController(
    text: widget.initial?.category ?? '',
  );
  late final _tags = TextEditingController(
    text: widget.initial?.tags.join(', ') ?? '',
  );

  @override
  void dispose() {
    _description.dispose();
    _category.dispose();
    _tags.dispose();
    super.dispose();
  }

  /// Closes with the draft only when the node fields validate.
  void _save() {
    final node = _nodeKey.currentState?.validate();
    if (node == null) return;
    Navigator.of(context).pop((
      node: node,
      name: node.name,
      description: _description.text,
      category: _category.text,
      tags: _tags.text,
    ));
  }

  Widget _field(
    TextEditingController controller,
    String label,
    String helper,
  ) => TextField(
    controller: controller,
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      border: const OutlineInputBorder(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(
        widget.initial == null ? l10n.bookmarksAdd : l10n.bookmarksEdit,
      ),
      content: SizedBox(
        width: dialogContentWidth(context),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              NodeFormFields(
                key: _nodeKey,
                initialNode: widget.initial == null
                    ? null
                    : (widget.initial!.node.copy()
                        ..name = widget.initial!.displayName),
              ),
              _field(
                _description,
                l10n.bookmarksDescription,
                l10n.bookmarksDescriptionHelper,
              ),
              _field(
                _category,
                l10n.bookmarksCategory,
                l10n.bookmarksCategoryHelper,
              ),
              _field(_tags, l10n.bookmarksTags, l10n.bookmarksTagsHelper),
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
          onPressed: _save,
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
