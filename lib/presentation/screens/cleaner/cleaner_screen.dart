import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/utils/formatters.dart';
import '../../providers/storage_provider.dart';

/// The cleaner: one screen that frees the space Joe Tube itself is using, then
/// says how much it freed.
///
/// The teal full-screen look comes from the reference the user sent. What it
/// actually does is real: it clears the app's own temporary files and reports the
/// number it got back, never an invented one.
class CleanerScreen extends StatefulWidget {
  const CleanerScreen({super.key});

  @override
  State<CleanerScreen> createState() => _CleanerScreenState();
}

class _CleanerScreenState extends State<CleanerScreen> {
  static const Color _teal = Color(0xFF2AA8B8);

  bool _busy = false;
  int? _freed;

  Future<void> _clean() async {
    final StorageProvider storage = context.read<StorageProvider>();
    setState(() => _busy = true);
    final int freed = await storage.cleanTemporary();
    await storage.refresh();
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _freed = freed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: _teal,
      appBar: AppBar(backgroundColor: _teal, title: Text(l10n.t('cleaner.title'))),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            const Spacer(),
            const Icon(Icons.rocket_launch_outlined, size: 96, color: Colors.white),
            const SizedBox(height: 24),
            if (_freed == null)
              Text(
                l10n.t('cleaner.headline'),
                style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
              )
            else
              Text(
                l10n.n('cleaner.freed', <String, Object>{'size': Formatters.bytes(_freed!)}),
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
              ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.all(20),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white70),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: _busy ? null : _clean,
                  child: _busy
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(l10n.t('cleaner.clean')),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
