import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app_services.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/utils/logger.dart';
import '../../providers/library_provider.dart';
import '../../providers/settings_provider.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _notificationState = 'unknown';

  @override
  void initState() {
    super.initState();
    _loadNotificationState();
  }

  Future<void> _loadNotificationState() async {
    final AppServices services = context.read<AppServices>();
    final String state = await services.notificationService.permissionState();
    if (mounted) {
      setState(() => _notificationState = state);
    }
  }

  /// The app must never be silent about notifications being switched off.
  Widget _notificationStatus(BuildContext context, AppServices services) {
    if (_notificationState == 'granted' || _notificationState == 'unknown') {
      return const SizedBox.shrink();
    }
    final ThemeData theme = Theme.of(context);
    return ListTile(
      leading: Icon(Icons.notifications_off_outlined, color: theme.colorScheme.error),
      title: Text(
        _notificationState == 'blocked'
            ? 'الإشعارات مقفولة من إعدادات النظام'
            : 'لم يُسمح للتطبيق بالإشعارات',
        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
      ),
      subtitle: const Text('بدون إذن الإشعارات مش هتلاقي رسالة لما التحميل يخلص.'),
      trailing: TextButton(
        onPressed: () async {
          if (_notificationState == 'denied') {
            await services.notificationService.requestPermission();
          } else {
            await services.notificationService.openSystemSettings();
          }
          await _loadNotificationState();
        },
        child: Text(_notificationState == 'denied' ? 'السماح' : 'فتح الإعدادات'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final SettingsProvider settings = context.watch<SettingsProvider>();
    final AppServices services = context.read<AppServices>();
    final ThemeData theme = Theme.of(context);

    Widget section(String title, List<Widget> children) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
              child: Text(title, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
            ),
            ...children,
            const Divider(height: 24),
          ],
        );

    return ListView(
      padding: const EdgeInsets.only(bottom: 30),
      children: <Widget>[
        section(l10n.t('settings.appearance'), <Widget>[
          ListTile(
            title: Text(l10n.t('settings.theme')),
            subtitle: Text(
              switch (settings.settings.themeMode) {
                'light' => l10n.t('settings.themeLight'),
                'system' => l10n.t('settings.themeSystem'),
                _ => l10n.t('settings.themeDark'),
              },
            ),
            trailing: SegmentedButton<String>(
              segments: <ButtonSegment<String>>[
                ButtonSegment<String>(value: 'dark', label: Text(l10n.t('settings.themeDark'))),
                ButtonSegment<String>(value: 'light', label: Text(l10n.t('settings.themeLight'))),
                ButtonSegment<String>(value: 'system', label: Text(l10n.t('settings.themeSystem'))),
              ],
              selected: <String>{settings.settings.themeMode},
              onSelectionChanged: (Set<String> value) => settings.setThemeMode(value.first),
            ),
          ),
          ListTile(
            title: Text(l10n.t('settings.language')),
            trailing: SegmentedButton<String>(
              segments: <ButtonSegment<String>>[
                ButtonSegment<String>(value: 'ar', label: Text(l10n.t('settings.arabic'))),
                ButtonSegment<String>(value: 'en', label: Text(l10n.t('settings.english'))),
              ],
              selected: <String>{settings.settings.localeCode},
              onSelectionChanged: (Set<String> value) => settings.setLocale(value.first),
            ),
          ),
          SwitchListTile(
            title: Text(l10n.t('library.hideThumbnails')),
            subtitle: Text(l10n.t('library.hideThumbnailsBody')),
            value: settings.settings.hideThumbnails,
            onChanged: settings.setHideThumbnails,
          ),
          SwitchListTile(
            title: Text(l10n.t('settings.dataSaver')),
            subtitle: Text(l10n.t('settings.dataSaverBody')),
            value: settings.settings.dataSaver,
            onChanged: settings.setDataSaver,
          ),
        ]),
        section(l10n.t('settings.playback'), <Widget>[
          SwitchListTile(
            title: Text(l10n.t('player.autoNext')),
            value: settings.settings.autoPlayNext,
            onChanged: settings.setAutoPlayNext,
          ),
          ListTile(
            title: Text(l10n.t('player.speed')),
            subtitle: Text('${settings.settings.playbackSpeed}x'),
            trailing: SizedBox(
              width: 180,
              child: Slider(
                value: settings.settings.playbackSpeed.clamp(0.5, 3.0),
                min: 0.5,
                max: 3.0,
                divisions: 10,
                onChanged: settings.setPlaybackSpeed,
              ),
            ),
          ),
        ]),
        section(l10n.t('settings.downloads'), <Widget>[
          ListTile(
            title: Text(l10n.t('downloads.folder')),
            subtitle: Text(settings.settings.downloadFolder ?? 'Downloads'),
            trailing: IconButton(
              tooltip: l10n.t('a11y.pickFolder'),
              icon: const Icon(Icons.folder_open),
              onPressed: () async {
                final String? path = await FilePicker.getDirectoryPath();
                if (path != null) {
                  await settings.setDownloadFolder(path);
                  services.paths.setDownloadRoot(path);
                }
              },
            ),
          ),
          ListTile(
            title: Text(l10n.t('downloads.concurrent')),
            subtitle: Text('${settings.settings.concurrentDownloads}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                IconButton(
                  tooltip: l10n.t('a11y.fewer'),
                  onPressed: settings.settings.concurrentDownloads <= 1
                      ? null
                      : () => settings.setConcurrentDownloads(settings.settings.concurrentDownloads - 1),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                IconButton(
                  tooltip: l10n.t('a11y.more'),
                  onPressed: settings.settings.concurrentDownloads >= 8
                      ? null
                      : () => settings.setConcurrentDownloads(settings.settings.concurrentDownloads + 1),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
          ),
          ListTile(
            title: Text(l10n.t('downloads.speedLimit')),
            subtitle: Text(
              settings.settings.speedLimitKbps == 0
                  ? l10n.t('common.off')
                  : '${settings.settings.speedLimitKbps} kbps',
            ),
            trailing: SizedBox(
              width: 200,
              child: Slider(
                value: settings.settings.speedLimitKbps.toDouble().clamp(0, 20000),
                max: 20000,
                divisions: 20,
                onChanged: (double value) => settings.setSpeedLimitKbps((value / 1000).round() * 1000),
              ),
            ),
          ),
          SwitchListTile(
            title: Text(l10n.t('downloads.wifiOnly')),
            value: settings.settings.wifiOnly,
            onChanged: settings.setWifiOnly,
          ),
          SwitchListTile(
            title: Text(l10n.t('downloads.askQuality')),
            value: settings.settings.askQuality,
            onChanged: settings.setAskQuality,
          ),
          SwitchListTile(
            title: Text(l10n.t('downloads.autoRename')),
            value: settings.settings.autoRename,
            onChanged: settings.setAutoRename,
          ),
          SwitchListTile(
            title: Text(l10n.t('downloads.skipDuplicates')),
            value: settings.settings.skipDuplicates,
            onChanged: settings.setSkipDuplicates,
          ),
          SwitchListTile(
            title: Text(l10n.t('downloads.organize')),
            value: settings.settings.organizeFolders,
            onChanged: settings.setOrganizeFolders,
          ),
          SwitchListTile(
            title: Text(l10n.t('settings.notifications')),
            value: settings.settings.notificationsEnabled,
            onChanged: (bool value) async {
              await settings.setNotifications(value);
              if (value && Platform.isAndroid) {
                await services.notificationService.requestPermission();
                if (context.mounted) {
                  setState(() {});
                }
              }
            },
          ),
          if (Platform.isAndroid) _notificationStatus(context, services),
        ]),
        section('حجم الخط', <Widget>[
          ListTile(
            title: const Text('كبّر أو صغّر خط التطبيق كله'),
            subtitle: Text('${(settings.textScale * 100).round()}%'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: <Widget>[
                const Text('أ', style: TextStyle(fontSize: 14)),
                Expanded(
                  child: Slider(
                    value: settings.textScale,
                    min: 0.85,
                    max: 1.4,
                    divisions: 11,
                    label: '${(settings.textScale * 100).round()}%',
                    onChanged: settings.setTextScale,
                  ),
                ),
                const Text('أ', style: TextStyle(fontSize: 22)),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              'المقاس ده بيتطبق على كل الشاشات.',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ]),
        section(l10n.t('settings.privacy'), <Widget>[
          SwitchListTile(
            title: Text(l10n.t('settings.privateMode')),
            subtitle: Text(l10n.t('settings.privateModeBody')),
            value: settings.settings.privateMode,
            onChanged: settings.setPrivateMode,
          ),
          ListTile(
            title: Text(l10n.t('settings.youtubeKey')),
            subtitle: Text(l10n.t('settings.youtubeKeyBody')),
            trailing: IconButton(
              tooltip: l10n.t('settings.youtubeKey'),
              icon: const Icon(Icons.key_outlined),
              onPressed: () => _youtubeKeyDialog(context, settings, l10n),
            ),
          ),
          SwitchListTile(
            title: Text(l10n.t('explore.youtube')),
            subtitle: Text(l10n.t('search.localOnly')),
            value: settings.settings.searchYoutube,
            onChanged: settings.settings.hasYoutubeApiKey ? settings.setSearchYoutube : null,
          ),
          ListTile(
            title: Text(l10n.t('settings.backup')),
            subtitle: Text(l10n.t('settings.exportBackup')),
            trailing: IconButton(
              tooltip: l10n.t('settings.exportBackup'),
              icon: const Icon(Icons.save_alt),
              onPressed: () async {
                final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
                try {
                  final result = await services.backupRepository.export();
                  messenger.showSnackBar(
                    SnackBar(content: Text('${l10n.t('msg.saved')}: ${result.path}')),
                  );
                } catch (error) {
                  messenger.showSnackBar(SnackBar(content: Text('${l10n.t('msg.failed')}: $error')));
                }
              },
            ),
          ),
          ListTile(
            title: Text(l10n.t('settings.importBackup')),
            trailing: IconButton(
              tooltip: l10n.t('settings.importBackup'),
              icon: const Icon(Icons.restore),
              onPressed: () async {
                final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
                final LibraryProvider library = context.read<LibraryProvider>();
                final List<PlatformFile> picked = await FilePicker.pickFiles();
                final String? path = picked.isEmpty ? null : picked.first.path;
                if (path == null) {
                  return;
                }
                try {
                  final result = await services.backupRepository.restore(path);
                  await library.refresh();
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(l10n.n('library.imported', <String, Object>{'count': result.items})),
                    ),
                  );
                } catch (error) {
                  messenger.showSnackBar(SnackBar(content: Text('${l10n.t('msg.failed')}: $error')));
                }
              },
            ),
          ),
          ListTile(
            title: Text(l10n.t('settings.logs')),
            trailing: IconButton(
              tooltip: l10n.t('settings.logs'),
              icon: const Icon(Icons.receipt_long_outlined),
              onPressed: () {
                final List<String> lines = AppLogger.instance.recentLines(limit: 120);
                showDialog<void>(
                  context: context,
                  builder: (BuildContext ctx) => AlertDialog(
                    title: Text(l10n.t('settings.logs')),
                    content: SizedBox(
                      width: 560,
                      height: 380,
                      child: SingleChildScrollView(
                        child: Text(
                          lines.isEmpty ? l10n.t('common.empty') : lines.join('\n'),
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                        ),
                      ),
                    ),
                    actions: <Widget>[
                      TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l10n.t('common.close'))),
                    ],
                  ),
                );
              },
            ),
          ),
        ]),
        section(l10n.t('settings.about'), <Widget>[
          ListTile(
            title: Text(l10n.t('settings.reset')),
            trailing: IconButton(
              tooltip: l10n.t('a11y.restart'),
              icon: const Icon(Icons.restart_alt),
              onPressed: () async {
                final bool? confirmed = await showDialog<bool>(
                  context: context,
                  builder: (BuildContext ctx) => AlertDialog(
                    title: Text(l10n.t('settings.resetConfirm')),
                    actions: <Widget>[
                      TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.t('common.cancel'))),
                      FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.t('common.reset'))),
                    ],
                  ),
                );
                if (confirmed ?? false) {
                  await settings.resetAll();
                }
              },
            ),
          ),
          // Physical-keyboard shortcuts mean nothing on a touch device.
          if (!Platform.isAndroid && !Platform.isIOS)
            ListTile(
              title: Text(l10n.t('settings.keyboard')),
              subtitle: Text(l10n.t('settings.keyboardBody')),
            ),
        ]),
        const SizedBox(height: 18),
        Center(
          child: ShaderMask(
            shaderCallback: (Rect bounds) => AppColors.brandGradient.createShader(bounds),
            child: const Text(
              'Programmed by Eng. Youssef Gad',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Future<void> _youtubeKeyDialog(
    BuildContext context,
    SettingsProvider settings,
    AppLocalizations l10n,
  ) async {
    final AppServices services = context.read<AppServices>();
    final String? existing = await services.youtubeClient.readApiKey();
    final TextEditingController controller = TextEditingController(text: existing ?? '');
    if (!context.mounted) {
      return;
    }
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(l10n.t('settings.youtubeKey')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(l10n.t('settings.youtubeKeyBody'), style: Theme.of(ctx).textTheme.bodySmall),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              obscureText: true,
              decoration: const InputDecoration(hintText: 'AIza...'),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l10n.t('common.cancel'))),
          FilledButton(
            onPressed: () async {
              final bool ok = await settings.saveYoutubeKey(controller.text);
              if (ctx.mounted) {
                Navigator.of(ctx).pop();
              }
              messenger.showSnackBar(
                SnackBar(content: Text(ok ? l10n.t('settings.youtubeKeySaved') : l10n.t('msg.failed'))),
              );
            },
            child: Text(l10n.t('common.save')),
          ),
        ],
      ),
    );
  }
}
