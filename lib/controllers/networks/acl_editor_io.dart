part of 'acl_editor_controller.dart';

/// Template application and TOML/JSON import-export actions.
extension AclEditorIo on AclEditorController {
  void applyTemplate(AclTemplateKind kind) {
    _replaceWith(buildAclTemplate(kind, secretGenerator: _secretGenerator));
    showMessage?.call(l10n.value.aclTemplateApplied);
  }

  /// Replaces state with an already-parsed and validated [AclConfig].
  void importConfig(AclConfig config) {
    _replaceWith(config);
    showMessage?.call(l10n.value.aclImportSuccess);
  }

  /// Parses [raw] TOML/JSON ACL config and replaces state, returning an error
  /// message on failure or null on success.
  String? importFromText(String raw) {
    try {
      importConfig(parseAclText(raw));
      return null;
    } on FormatException catch (error) {
      return l10n.value.aclImportInvalid(error.message);
    } on Object catch (error) {
      return l10n.value.aclImportInvalid('$error');
    }
  }

  Future<void> exportToml(String networkName) => _export(
    networkName,
    extension: 'toml',
    mimeType: 'application/toml',
    encode: exportAclToml,
  );

  Future<void> exportJson(String networkName) => _export(
    networkName,
    extension: 'json',
    mimeType: 'application/json',
    encode: exportAclJson,
  );

  Future<void> _export(
    String networkName, {
    required String extension,
    required String mimeType,
    required String Function(AclConfig) encode,
  }) async {
    final config = currentConfig() ?? AclConfig();
    final trimmed = networkName.trim();
    final stem = sanitizeFileName(
      trimmed.isEmpty ? '' : '$trimmed-acl',
      trim: true,
      fallback: 'acl',
    );
    final fileName = '$stem.$extension';
    try {
      final content = encode(config);
      final written = await (saveExportFile != null
          ? saveExportFile!(fileName, content, mimeType)
          : saveTextFile(fileName, content, mimeType: mimeType));
      if (written) showMessage?.call(l10n.value.aclExportSuccess);
    } catch (error) {
      showMessage?.call(l10n.value.aclExportFailed('$error'));
    }
  }
}
