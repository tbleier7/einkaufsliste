// <module>
// Opens shared market management and offers controls for testing crash reports.
// </module>

import 'package:einkaufsliste/core/crashlytics_reporter.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

// <description>
// Provides settings for market management and on-demand crash reporting.
// </description>
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.storefront_outlined),
            title: const Text('Märkte'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.pushNamed('markets'),
          ),
          const Divider(height: 32),
          const Text(
            'Absturzberichte testen',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('settings_trigger_crash_button'),
            onPressed: () => _confirmAndCrash(context),
            child: const Text('Testabsturz auslösen'),
          ),
          const SizedBox(height: 8),
          FilledButton(
            key: const ValueKey('settings_send_error_button'),
            onPressed: () => _sendTestError(context),
            child: const Text('Testfehler senden'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmAndCrash(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: const Text(
          'Die App wird geschlossen, um einen Absturz zu testen. Fortfahren?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Fortfahren'),
          ),
        ],
      ),
    );
    if (context.mounted && result == true) {
      await CrashlyticsReporter.crash();
    }
  }

  Future<void> _sendTestError(BuildContext context) async {
    await CrashlyticsReporter.recordError(
      Exception('Testfehler ausgelöst über Einstellungen'),
      StackTrace.current,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Testfehler gesendet')));
    }
  }
}
