import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app_services.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/utils/logger.dart';
import '../../providers/library_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/update_provider.dart';
import '../browser/in_app_browser_screen.dart';
import '../../shell/extra_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.onOpenScreen});

  /// The screens that used to live in the drawer and are now reached from here.
  final void Function(ExtraScreen screen)? onOpenScreen;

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

  /// A setting whose control is too wide to sit beside its title.
  Widget _labelled(BuildContext context, String title, Widget control) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Align(alignment: AlignmentDirectional.centerStart, child: control),
        ],
      ),
    );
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

  Widget _tool(String label, IconData icon, ExtraScreen screen) => ListTile(
        leading: Icon(icon, size: 22),
        title: Text(label),
        trailing: const Icon(Icons.chevron_right, size: 20),
        onTap: () => widget.onOpenScreen?.call(screen),
      );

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
        if (widget.onOpenScreen != null)
          section(l10n.t('settings.tools'), <Widget>[
            _tool(l10n.t('nav.library'), Icons.video_library_outlined, ExtraScreen.library),
            _tool(l10n.t('nav.downloads'), Icons.download_outlined, ExtraScreen.myFiles),
            _tool(l10n.t('nav.search'), Icons.search, ExtraScreen.search),
            _tool(l10n.t('nav.reels'), Icons.slideshow_outlined, ExtraScreen.reels),
            _tool(l10n.t('nav.explore'), Icons.explore_outlined, ExtraScreen.explore),
            _tool(l10n.t('nav.audio'), Icons.graphic_eq, ExtraScreen.audioCenter),
            _tool(l10n.t('nav.playlists'), Icons.queue_music_outlined, ExtraScreen.playlists),
            _tool(l10n.t('nav.history'), Icons.history, ExtraScreen.history),
            _tool(l10n.t('nav.favorites'), Icons.favorite_border, ExtraScreen.favorites),
            _tool(l10n.t('nav.storage'), Icons.storage_outlined, ExtraScreen.storage),
            _tool(l10n.t('nav.vault'), Icons.lock_outline, ExtraScreen.vault),
            _tool(l10n.t('nav.battery'), Icons.battery_charging_full, ExtraScreen.battery),
            _tool(l10n.t('nav.cleaner'), Icons.cleaning_services_outlined, ExtraScreen.cleaner),
          ]),
        section(l10n.t('settings.appearance'), <Widget>[
          // The title sits above the buttons: side by side, three segments squeeze
          // an Arabic title into a column of single letters on a narrow phone.
          _labelled(
            context,
            l10n.t('settings.theme'),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<String>(
                segments: <ButtonSegment<String>>[
                  ButtonSegment<String>(value: 'dark', label: Text(l10n.t('settings.themeDark'))),
                  ButtonSegment<String>(value: 'light', label: Text(l10n.t('settings.themeLight'))),
                  ButtonSegment<String>(value: 'system', label: Text(l10n.t('settings.themeSystem'))),
                ],
                selected: <String>{settings.settings.themeMode},
                onSelectionChanged: (Set<String> value) => settings.setThemeMode(value.first),
              ),
            ),
          ),
          _labelled(
            context,
            l10n.t('settings.language'),
            SegmentedButton<String>(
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
                // Taken before the first await: the dialog can outlive this
                // widget, and reading context afterwards is what the analyzer
                // warns about.
                final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
                final String? path = await FilePicker.getDirectoryPath();
                if (path == null) {
                  return;
                }
                // A folder the app cannot write to would only fail later, on a
                // download the user already asked for: try it now.
                if (!await _canWrite(path)) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(l10n.t('settings.folderNotWritable'))),
                  );
                  return;
                }
                await settings.setDownloadFolder(path);
                services.paths.setDownloadRoot(path);
              },
            ),
          ),
          ListTile(
            title: Text(l10n.t('downloads.concurrent')),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('${settings.settings.concurrentDownloads}'),
                // Honest about the cost: the same connection is split, and the
                // device works harder for every extra parallel download.
                if (settings.settings.concurrentDownloads > AppConstants.maxSimultaneousDownloads)
                  Text(
                    l10n.t('downloads.concurrentCeiling'),
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                if (settings.settings.concurrentDownloads > 8)
                  Text(
                    l10n.t('downloads.concurrentHigh'),
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
              ],
            ),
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
                  onPressed: settings.settings.concurrentDownloads >= AppConstants.maxConcurrentDownloadsLimit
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
            title: Text(l10n.t('settings.downloadPlaylists')),
            subtitle: Text(l10n.t('settings.downloadPlaylistsBody')),
            value: settings.settings.downloadPlaylists,
            onChanged: settings.setDownloadPlaylists,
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
          SwitchListTile(
            title: Text(l10n.t('explore.youtube')),
            subtitle: Text(l10n.t('settings.searchYoutubeBody')),
            value: settings.settings.searchYoutube,
            onChanged: settings.setSearchYoutube,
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
        section(l10n.t('settings.updates'), <Widget>[
          const _UpdateTile(),
          const _YouTubeSessionTile(),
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
              AppConstants.creditLine,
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


}

/// Signing out is the only way to remove a YouTube session the browser stored,
/// and the session is a credential: it must be reachable, not hidden.
class _YouTubeSessionTile extends StatelessWidget {
  const _YouTubeSessionTile();

  Widget _tool(String label, IconData icon, ExtraScreen screen) => ListTile(
        leading: Icon(icon, size: 22),
        title: Text(label),
        trailing: const Icon(Icons.chevron_right, size: 20),
        onTap: () => widget.onOpenScreen?.call(screen),
      );

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppServices services = context.read<AppServices>();
    return ListTile(
      title: Text(l10n.t('settings.youtubeSession')),
      subtitle: Text(l10n.t('settings.youtubeSessionBody')),
      // The message on a failed download tells people to sign in here, so the
      // door it names has to be on this row.
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const InAppBrowserScreen(initialUrl: 'https://m.youtube.com'),
        ),
      ),
      trailing: TextButton(
        onPressed: () async {
          final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
          final String result = await services.ytdlp.clearCookies();
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                result.startsWith('failed')
                    ? l10n.t('msg.failed')
                    : l10n.t('settings.youtubeSignedOut'),
              ),
            ),
          );
        },
        child: Text(l10n.t('settings.youtubeSignOut')),
      ),
    );
  }
}

/// "Check for update": the daily check runs by itself, and this row is the way
/// to ask on purpose. Nothing installs without the user pressing Install.
class _UpdateTile extends StatelessWidget {
  const _UpdateTile();

  Future<void> _run(BuildContext context) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final UpdateProvider updates = context.read<UpdateProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    await updates.check();
    if (!context.mounted) {
      return;
    }
    switch (updates.stage) {
      case UpdateStage.upToDate:
        messenger.showSnackBar(SnackBar(content: Text(l10n.t('update.upToDate'))));
        return;
      case UpdateStage.failed:
        messenger.showSnackBar(SnackBar(content: Text(l10n.t('update.failed'))));
        return;
      case UpdateStage.available:
        break;
      default:
        return;
    }

    final bool? wants = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(l10n.n('update.available', <String, Object>{'version': updates.release?.version ?? ''})),
        content: Text(l10n.t('update.download')),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.t('update.later'))),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.t('update.download'))),
        ],
      ),
    );
    if (wants != true) {
      return;
    }
    final bool ready = await updates.download();
    if (!context.mounted) {
      return;
    }
    if (!ready) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.t('update.hashFailed'))));
      return;
    }
    final bool? install = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(l10n.t('update.verified')),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.t('update.later'))),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.t('update.install'))),
        ],
      ),
    );
    if (install != true) {
      return;
    }
    await updates.install();
    if (!context.mounted) {
      return;
    }
    if (updates.error == 'needs_permission') {
      messenger.showSnackBar(SnackBar(content: Text(l10n.t('update.needsPermission'))));
    } else if (updates.error == 'wrong_signature') {
      // A file that is not signed by our own key is not an update: it is a
      // different app wearing our name.
      messenger.showSnackBar(SnackBar(content: Text(l10n.t('update.wrongSignature'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final UpdateProvider updates = context.watch<UpdateProvider>();
    final SettingsProvider settings = context.watch<SettingsProvider>();
    String subtitle = l10n.t('update.check');
    switch (updates.stage) {
      case UpdateStage.checking:
        subtitle = l10n.t('update.checking');
      case UpdateStage.upToDate:
        subtitle = l10n.t('update.upToDate');
      case UpdateStage.available:
        subtitle = l10n.n('update.available', <String, Object>{'version': updates.release?.version ?? ''});
      case UpdateStage.downloading:
        subtitle = l10n.n('update.downloading', <String, Object>{'percent': (updates.progress * 100).round()});
      case UpdateStage.ready:
        subtitle = l10n.t('update.verified');
      case UpdateStage.failed:
        subtitle = l10n.t('update.failed');
      case UpdateStage.idle:
      case UpdateStage.installing:
        break;
    }
    final bool busy = updates.stage == UpdateStage.checking || updates.stage == UpdateStage.downloading;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SwitchListTile(
          title: Text(l10n.t('update.auto')),
          subtitle: Text(l10n.t('update.autoBody')),
          value: settings.settings.autoUpdateCheck,
          onChanged: settings.setAutoUpdateCheck,
        ),
        ListTile(
      leading: const Icon(Icons.system_update_outlined),
      title: Text(l10n.t('update.check')),
      subtitle: Text(subtitle),
      trailing: busy
          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
          : IconButton(
              tooltip: l10n.t('update.check'),
              icon: const Icon(Icons.refresh),
              onPressed: () => _run(context),
            ),
          onTap: busy ? null : () => _run(context),
        ),
      ],
    );
  }
}

/// Writes and removes a probe file, so a read-only folder is refused here
/// instead of failing the first download that lands in it.
Future<bool> _canWrite(String path) async {
  try {
    final Directory dir = Directory(path);
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    final File probe = File(p.join(path, '.joetube-write-test'));
    await probe.writeAsString('ok', flush: true);
    await probe.delete();
    return true;
  } catch (_) {
    return false;
  }
}
