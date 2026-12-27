// <module>
// Safe backend failures: recovery messages and diagnostic metadata, without
// retaining server bodies, credentials or session tokens.
// </module>

import 'dart:async';
import 'dart:io';

import 'package:einkaufsliste/core/crashlytics_reporter.dart';
import 'package:einkaufsliste/core/logger.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// <description>
// Carries a failed operation and HTTP status, and reports only that safe
// description even when the original response contains sensitive data.
// </description>
class BackendFailure implements Exception {
  const BackendFailure({
    required this.operation,
    this.statusCode,
    this.temporary = true,
    this.configuration = false,
  });

  factory BackendFailure.from(Object error, {required String operation}) {
    if (error is BackendFailure) return error;
    final parsedStatus = switch (error) {
      AuthException(:final statusCode) => int.tryParse(statusCode ?? ''),
      PostgrestException(:final code) => int.tryParse(code ?? ''),
      _ => null,
    };
    // PostgREST also uses numeric SQLSTATE codes; those are not HTTP statuses.
    final status =
        parsedStatus != null && parsedStatus >= 100 && parsedStatus <= 599
        ? parsedStatus
        : null;
    return BackendFailure(
      operation: operation,
      statusCode: status,
      temporary:
          error is TimeoutException ||
          error is SocketException ||
          error is AuthRetryableFetchException ||
          status == 429 ||
          (status != null && status >= 500) ||
          error is! AuthException,
    );
  }

  final String operation;
  final int? statusCode;
  final bool temporary;
  final bool configuration;

  String get userMessage {
    if (configuration) {
      return 'Die Anmeldung ist nicht eingerichtet. Bitte aktualisiere die App.';
    }
    if (temporary) {
      return 'Der Dienst ist vorübergehend nicht erreichbar. '
          'Bitte versuche es erneut.';
    }
    return 'Die Anmeldung konnte nicht erneuert werden. '
        'Bitte versuche es erneut.';
  }

  void report(StackTrace stack) {
    log.e(toString());
    unawaited(_record(stack));
  }

  Future<void> _record(StackTrace stack) async {
    try {
      await CrashlyticsReporter.recordError(this, stack);
    } catch (_) {
      // A reporting outage must not prevent the user from retrying.
    }
  }

  @override
  String toString() =>
      'BackendFailure(operation=$operation, '
      'status=${statusCode ?? "unknown"}, temporary=$temporary, '
      'configuration=$configuration)';
}
