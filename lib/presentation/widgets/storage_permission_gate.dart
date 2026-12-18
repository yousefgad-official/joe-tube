import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization/app_localizations.dart';
import '../providers/storage_permission_provider.dart';

/// Asks for the storage permission only when a screen is about to read the
/// user's media, and explains in Arabic why it is needed before the system
/// dialog appears.
///
/// Returns true when the caller may go ahead. A permanently denied permission
/// sends the user to the app's settings page instead of asking again, because
/// Android will not show the dialog a second time.
Future<bool> ensureStoragePermission(BuildContext context) async {
  final StoragePermissionProvider permissions = context.read<StoragePermissionProvider>();
  final AppLocalizations l10n = AppLocalizations.of(context);

  await permissions.refresh();
  if (!permissions.blocked) {
    return true;
  }
  if (!context.mounted) {
    return false;
  }

  final String? choice = await showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        title: Text(l10n.t('permission.storageTitle')),
        content: Text(
          l10n.t(permissions.permanentlyDenied ? 'permission.storageBlocked' : 'permission.storageBody'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('cancel'),
            child: Text(l10n.t('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(
              permissions.permanentlyDenied ? 'settings' : 'allow',
            ),
            child: Text(
              l10n.t(permissions.permanentlyDenied ? 'permission.openSettings' : 'permission.allow'),
            ),
          ),
        ],
      );
    },
  );

  if (choice == 'settings') {
    await permissions.openSettings();
    return false;
  }
  if (choice != 'allow') {
    return false;
  }
  await permissions.request();
  return !permissions.blocked;
}
