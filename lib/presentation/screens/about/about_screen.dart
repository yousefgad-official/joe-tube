import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/localization/app_localizations.dart';
import '../../widgets/brand_logo.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: <Widget>[
        const Center(child: BrandLogo(height: 54)),
        const SizedBox(height: 12),
        const SizedBox(height: 20),
        Text(l10n.t('about.description'), style: theme.textTheme.bodyMedium),
        const SizedBox(height: 18),
        Card(
          child: Column(
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(l10n.t('about.licenses')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: AppConstants.appName,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(l10n.t('about.compliance'), style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        Text(l10n.t('about.complianceBody'), style: theme.textTheme.bodySmall),
        const SizedBox(height: 18),
        Text(l10n.t('about.privacy'), style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        Text(l10n.t('settings.youtubeKeyBody'), style: theme.textTheme.bodySmall),
        const SizedBox(height: 18),
        Text(l10n.t('about.credits'), style: theme.textTheme.bodySmall),
      ],
    );
  }
}
