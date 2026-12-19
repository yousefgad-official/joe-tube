import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../../../core/localization/app_localizations.dart';

/// The first frame when the app could not open its database.
///
/// Booting the normal app in that state is what makes a failure read as lost
/// data: the library, the favorites and the download list all come up empty and
/// nothing on screen says why. This says what happened, says that nothing was
/// deleted, and gives one button that retries the same open.
class StartupFailureScreen extends StatefulWidget {
  const StartupFailureScreen({super.key, required this.error, required this.onRetry});

  /// What the failed open threw. Logged by the caller; shown only to a person
  /// who wants the detail.
  final Object error;

  /// Runs the same startup again. Throwing means it failed again, and the
  /// screen says so instead of looking like the tap was ignored.
  final Future<void> Function() onRetry;

  @override
  State<StartupFailureScreen> createState() => _StartupFailureScreenState();
}

class _StartupFailureScreenState extends State<StartupFailureScreen> {
  bool _retrying = false;
  bool _failedAgain = false;

  Future<void> _retry() async {
    if (_retrying) {
      return;
    }
    setState(() {
      _retrying = true;
      _failedAgain = false;
    });
    try {
      await widget.onRetry();
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _retrying = false;
        _failedAgain = true;
      });
      return;
    }
    if (mounted) {
      setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Builder(
        builder: (BuildContext context) {
          final AppLocalizations l10n = AppLocalizations.of(context);
          return Scaffold(
            body: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    const Icon(Icons.storage_outlined, size: 56),
                    const SizedBox(height: 16),
                    Text(
                      l10n.t('startup.failedTitle'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Text(l10n.t('startup.failedBody'), textAlign: TextAlign.center),
                    if (_failedAgain) ...<Widget>[
                      const SizedBox(height: 12),
                      Text(
                        l10n.t('startup.retryFailed'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _retrying ? null : _retry,
                      icon: const Icon(Icons.refresh),
                      label: Text(l10n.t('startup.retry')),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
