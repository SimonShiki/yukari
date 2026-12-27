import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/networks/acl_templates.dart';
import '../../../l10n/l10n.dart';
import '../../../widgets/dialog/confirm_dialog.dart';
import '../../../widgets/form_section/form_segments.dart';

/// Prompts the user to pick one of the built-in ACL scenario templates.
Future<AclTemplateKind?> showAclTemplateDialog(BuildContext context) =>
    showDialog<AclTemplateKind>(
      context: context,
      useRootNavigator: false,
      builder: (context) {
        final l10n = context.l10n;
        final templates = [
          (
            AclTemplateKind.allowPortsOnly,
            Icons.filter_alt_outlined,
            l10n.aclTemplatePortsTitle,
            l10n.aclTemplatePortsDescription,
          ),
          (
            AclTemplateKind.guestIsolation,
            Icons.person_off_outlined,
            l10n.aclTemplateGuestTitle,
            l10n.aclTemplateGuestDescription,
          ),
          (
            AclTemplateKind.subnetProxyWhitelist,
            Icons.lan_outlined,
            l10n.aclTemplateProxyTitle,
            l10n.aclTemplateProxyDescription,
          ),
        ];
        return AlertDialog(
          title: Text(l10n.aclTemplateDialogTitle),
          content: SizedBox(
            width: dialogContentWidth(context),
            child: SingleChildScrollView(
              child: FormSegments(
                onTap: (index) =>
                    Navigator.of(context).pop(templates[index].$1),
                children: [
                  for (final (_, icon, title, subtitle) in templates)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        spacing: 12,
                        children: [
                          Icon(
                            icon,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 2,
                              children: [
                                Text(
                                  title,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                Text(
                                  subtitle,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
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
          ],
        );
      },
    );
