// <module>
// Restores the household session before backend reads, refreshing persisted
// sessions before signing in and keeping transient failures safe to retry.
// </module>

import 'dart:async';

import 'package:einkaufsliste/core/backend_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _kHouseholdEmail = String.fromEnvironment('HOUSEHOLD_EMAIL');
const _kHouseholdPassword = String.fromEnvironment('HOUSEHOLD_PASSWORD');

// <description>
// Restores a usable session, shares concurrent attempts and preserves refresh
// credentials during outages. Only a missing or rejected session needs a login.
// </description>
class AuthRepository {
  AuthRepository(
    SupabaseClient client, {
    String email = _kHouseholdEmail,
    String password = _kHouseholdPassword,
    Duration requestTimeout = const Duration(seconds: 10),
  }) : _auth = client.auth,
       _email = email,
       _password = password,
       _requestTimeout = requestTimeout;

  final GoTrueClient _auth;
  final String _email;
  final String _password;
  final Duration _requestTimeout;
  Future<void>? _pending;

  /// Set by [autoSignIn] when sign-in fails or is skipped, so the UI
  /// can render the reason instead of a silent spinner / generic error.
  static String? lastAuthError;

  Future<void> autoSignIn() async {
    try {
      await ensureSession();
    } on BackendFailure {
      // Compatibility entry point: records the failure instead of throwing.
    }
  }

  Future<void> ensureSession() async {
    try {
      // A timeout cannot cancel HTTP. Share the underlying attempt until it
      // completes, so Retry cannot start a competing password login.
      final attempt = _pending ?? _startAttempt();
      await attempt.timeout(_requestTimeout);
      lastAuthError = null;
    } catch (error, stack) {
      final failure = BackendFailure.from(error, operation: 'restore_session');
      lastAuthError = failure.userMessage;
      failure.report(stack);
      throw failure;
    }
  }

  Future<void> _startAttempt() {
    final attempt = _restoreSession();
    _pending = attempt;
    unawaited(
      attempt.then(
        (_) {
          _pending = null;
        },
        onError: (Object _, StackTrace _) {
          _pending = null;
        },
      ),
    );
    return attempt;
  }

  Future<void> _restoreSession() async {
    final session = _auth.currentSession;
    if (session != null && !session.isExpired) return;

    if (session?.refreshToken != null) {
      try {
        final response = await _auth.refreshSession();
        _requireSession(response, 'refresh_session');
        return;
      } on AuthException catch (error, stack) {
        // Only a definitively rejected refresh session warrants a new login.
        const rejectedSessions = {
          'refresh_token_not_found',
          'refresh_token_already_used',
          'session_not_found',
          'session_expired',
        };
        if (!rejectedSessions.contains(error.code)) {
          Error.throwWithStackTrace(
            BackendFailure.from(error, operation: 'refresh_session'),
            stack,
          );
        }
      }
    }

    if (_email.isEmpty || _password.isEmpty) {
      throw const BackendFailure(
        operation: 'sign_in',
        temporary: false,
        configuration: true,
      );
    }
    try {
      final response = await _auth.signInWithPassword(
        email: _email,
        password: _password,
      );
      _requireSession(response, 'sign_in');
    } catch (error, stack) {
      Error.throwWithStackTrace(
        BackendFailure.from(error, operation: 'sign_in'),
        stack,
      );
    }
  }

  void _requireSession(AuthResponse response, String operation) {
    if (response.session == null || response.session!.isExpired) {
      throw BackendFailure(operation: operation, temporary: false);
    }
  }
}
