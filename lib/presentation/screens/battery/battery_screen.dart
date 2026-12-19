import 'package:flutter/material.dart';

import '../../../core/utils/error_text.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../data/platform/battery_service.dart';
import '../../providers/storage_provider.dart';

/// Battery and cleanup in one place: the phone's real battery numbers, and what
/// Joe Tube itself is using.
///
/// It does not claim to freeze other apps: a normal Android app cannot do that
/// without system privileges, and a screen that pretends to would be lying to
/// the user about what it did.
class BatteryScreen extends StatefulWidget {
  const BatteryScreen({super.key, this.service});

  final BatteryService? service;

  @override
  State<BatteryScreen> createState() => _BatteryScreenState();
}

class _BatteryScreenState extends State<BatteryScreen> {
  late final BatteryService _service = widget.service ?? BatteryService();
  BatteryState? _state;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final BatteryState? state = await _service.state();
    if (mounted) {
      setState(() => _state = state);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final BatteryState? state = _state;
    final bool healthy = state?.healthy ?? false;
    final Color background = healthy ? const Color(0xFF1E9E63) : theme.colorScheme.surface;
    final Color onBackground =
        background.computeLuminance() > 0.5 ? Colors.black87 : Colors.white;

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        title: Text(l10n.t('battery.title')),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.t('common.refresh'),
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      // The background follows the battery's state and can be light, so the
      // text colour is derived from it instead of being white everywhere.
      body: SafeArea(
        child: state == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    l10n.t('battery.unavailable'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: onBackground),
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: <Widget>[
                  Center(
                    child: Column(
                      children: <Widget>[
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: onBackground,
                          child: Icon(
                            healthy ? Icons.check : Icons.battery_alert,
                            color: background,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.t(healthy ? 'battery.good' : 'battery.needsCare'),
                          style: TextStyle(color: onBackground, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: <Widget>[
                      _card(context, l10n.t('battery.level'), state.level == null ? '--' : '${state.level}%'),
                      _card(
                        context,
                        l10n.t('battery.temperature'),
                        state.temperatureC == null ? '--' : '${state.temperatureC!.toStringAsFixed(1)} °C',
                      ),
                      _card(
                        context,
                        l10n.t('battery.voltage'),
                        state.voltageV == null ? '--' : '${state.voltageV!.toStringAsFixed(2)} V',
                      ),
                      _card(
                        context,
                        l10n.t('battery.current'),
                        state.currentMa == null ? '--' : '${state.currentMa!.abs().round()} mA',
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  // Title and button stack: side by side, the Arabic title was
                  // squeezed into a column of single words on a narrow phone.
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              const Icon(Icons.cleaning_services_outlined),
                              const SizedBox(width: 8),
                              Expanded(child: Text(l10n.t('battery.cleanCache'), style: theme.textTheme.titleSmall)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(l10n.t('battery.cleanCacheBody'), style: theme.textTheme.bodySmall),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: TextButton(
                        onPressed: () async {
                          final StorageProvider storage = context.read<StorageProvider>();
                          final int freed;
                          try {
                            freed = await storage.cleanTemporary();
                          } catch (error) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(ErrorText.friendly(error))),
                              );
                            }
                            return;
                          }
                          if (!context.mounted) {
                            return;
                          }
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l10n.t('battery.cacheFreed'))),
                          );
                          // The number is shown by the storage screen; this tap is
                          // about freeing space, not about a figure on this card.
                          if (freed == 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l10n.t('storage.nothingToClean'))),
                            );
                          }
                        },
                              child: Text(l10n.t('storage.cleanup')),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.t('battery.honestNote'),
                    style: TextStyle(color: onBackground.withValues(alpha: 0.8), fontSize: 12, height: 1.5),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _card(BuildContext context, String label, String value) {
    final ThemeData theme = Theme.of(context);
    return SizedBox(
      width: (MediaQuery.sizeOf(context).width - 44) / 2,
      child: Card(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(label, style: theme.textTheme.bodySmall?.copyWith(color: Colors.black54)),
              const SizedBox(height: 6),
              Text(
                value,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: Colors.black,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
