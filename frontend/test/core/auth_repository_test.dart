import 'dart:async';

import 'package:einkaufsliste/core/auth_repository.dart';
import 'package:einkaufsliste/core/backend_failure.dart';
import 'package:einkaufsliste/core/crashlytics_reporter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockSupabaseClient extends Mock implements SupabaseClient {}

class MockGoTrueClient extends Mock implements GoTrueClient {}

class MockSession extends Mock implements Session {
  MockSession() {
    when(() => user).thenReturn(MockUser());
  }
}

class MockUser extends Mock implements User {}

void main() {
  late MockSupabaseClient mockClient;
  late MockGoTrueClient mockAuth;
  late AuthRepository repo;
  late List<Object> recorded;

  setUp(() {
    mockClient = MockSupabaseClient();
    mockAuth = MockGoTrueClient();
    when(() => mockClient.auth).thenReturn(mockAuth);
    repo = AuthRepository(
      mockClient,
      email: 'test@test.com',
      password: 'secret',
    );
    recorded = [];
    AuthRepository.lastAuthError = null;
    CrashlyticsReporter.recordError = (error, stack, {fatal = false}) async {
      recorded.add(error);
    };
  });

  tearDown(() {
    CrashlyticsReporter.recordError = CrashlyticsReporter.defaultRecordError;
    AuthRepository.lastAuthError = null;
  });

  group('AuthRepository.autoSignIn', () {
    test(
      'replaces a cached session from a different account locally',
      () async {
        final previous = MockSession();
        final user = MockUser();
        when(() => previous.user).thenReturn(user);
        when(() => user.email).thenReturn('other@example.invalid');
        final current = MockSession();
        when(() => current.isExpired).thenReturn(false);
        when(() => mockAuth.currentSession).thenReturn(previous);
        when(
          () => mockAuth.signOut(scope: SignOutScope.local),
        ).thenAnswer((_) async {});
        when(
          () => mockAuth.signInWithPassword(
            email: 'test@test.com',
            password: 'secret',
          ),
        ).thenAnswer((_) async => AuthResponse(session: current));

        await repo.ensureSession();

        verify(() => mockAuth.signOut(scope: SignOutScope.local)).called(1);
      },
    );

    test('skips sign-in when session is already valid', () async {
      final session = MockSession();
      final user = MockUser();
      when(() => mockAuth.currentSession).thenReturn(session);
      when(() => mockAuth.currentUser).thenReturn(user);
      when(() => session.isExpired).thenReturn(false);
      when(() => session.accessToken).thenReturn('fake.token.abc');
      when(() => session.expiresAt).thenReturn(9999999999);
      when(() => session.user).thenReturn(user);
      when(() => user.id).thenReturn('test-user-id');

      await repo.autoSignIn();

      verifyNever(
        () => mockAuth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
    });

    test('signs in when session is null', () async {
      final session = MockSession();
      when(() => session.isExpired).thenReturn(false);
      when(() => mockAuth.currentSession).thenReturn(null);
      when(
        () => mockAuth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async => AuthResponse(session: session));

      await repo.autoSignIn();

      verify(
        () => mockAuth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).called(1);
    });

    test(
      'refreshes an expired persisted session without a password login',
      () async {
        final session = MockSession();
        final refreshed = MockSession();
        when(() => mockAuth.currentSession).thenReturn(session);
        when(() => session.isExpired).thenReturn(true);
        when(() => session.refreshToken).thenReturn('persisted-refresh-secret');
        when(() => refreshed.isExpired).thenReturn(false);
        when(
          () => mockAuth.refreshSession(),
        ).thenAnswer((_) async => AuthResponse(session: refreshed));

        await repo.ensureSession();

        verify(() => mockAuth.refreshSession()).called(1);
        verifyNever(
          () => mockAuth.signInWithPassword(
            email: any(named: 'email'),
            password: any(named: 'password'),
          ),
        );
      },
    );

    test('completes without throwing on failure', () async {
      when(() => mockAuth.currentSession).thenReturn(null);
      when(
        () => mockAuth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(AuthException('Invalid credentials'));

      await expectLater(repo.autoSignIn(), completes);
      expect(AuthRepository.lastAuthError, isNotNull);
    });

    test(
      '526 preserves the refresh session and a later attempt recovers',
      () async {
        final expired = MockSession();
        final refreshed = MockSession();
        Session current = expired;
        when(() => mockAuth.currentSession).thenAnswer((_) => current);
        when(() => expired.isExpired).thenReturn(true);
        when(() => expired.refreshToken).thenReturn('persisted-refresh-secret');
        when(() => refreshed.isExpired).thenReturn(false);
        var requests = 0;
        when(() => mockAuth.refreshSession()).thenAnswer((_) async {
          if (++requests == 1) {
            throw AuthRetryableFetchException(
              statusCode: '526',
              message: 'raw body with secret-password',
            );
          }
          current = refreshed;
          return AuthResponse(session: refreshed);
        });
        // Refresh must also work without build-time household credentials.
        repo = AuthRepository(mockClient, email: '', password: '');

        await expectLater(repo.ensureSession(), throwsA(isA<BackendFailure>()));
        expect(mockAuth.currentSession, same(expired));
        expect(recorded.single.toString(), contains('status=526'));
        expect(recorded.single.toString(), contains('refresh_session'));
        expect(recorded.single.toString(), isNot(contains('secret-password')));
        expect(
          AuthRepository.lastAuthError,
          isNot(contains('secret-password')),
        );

        await repo.ensureSession();
        expect(mockAuth.currentSession, same(refreshed));
        expect(AuthRepository.lastAuthError, isNull);
        verifyNever(() => mockAuth.signOut());
        verifyNever(
          () => mockAuth.signInWithPassword(
            email: any(named: 'email'),
            password: any(named: 'password'),
          ),
        );
      },
    );

    test('a rejected refresh session falls back to household login', () async {
      final expired = MockSession();
      final refreshed = MockSession();
      when(() => mockAuth.currentSession).thenReturn(expired);
      when(() => expired.isExpired).thenReturn(true);
      when(() => expired.refreshToken).thenReturn('revoked-refresh-secret');
      when(() => refreshed.isExpired).thenReturn(false);
      when(() => mockAuth.refreshSession()).thenThrow(
        AuthApiException(
          'Invalid refresh token',
          statusCode: '400',
          code: 'refresh_token_not_found',
        ),
      );
      when(
        () => mockAuth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async => AuthResponse(session: refreshed));

      await repo.ensureSession();
      verify(
        () => mockAuth.signInWithPassword(
          email: 'test@test.com',
          password: 'secret',
        ),
      ).called(1);
    });

    test(
      'timeout stays retryable without overlapping password requests',
      () async {
        final response = Completer<AuthResponse>();
        final session = MockSession();
        when(() => mockAuth.currentSession).thenReturn(null);
        when(() => session.isExpired).thenReturn(false);
        when(
          () => mockAuth.signInWithPassword(
            email: any(named: 'email'),
            password: any(named: 'password'),
          ),
        ).thenAnswer((_) => response.future);
        repo = AuthRepository(
          mockClient,
          email: 'test@test.com',
          password: 'secret',
          requestTimeout: const Duration(milliseconds: 20),
        );

        await expectLater(repo.ensureSession(), throwsA(isA<BackendFailure>()));
        final retry = repo.ensureSession();
        response.complete(AuthResponse(session: session));
        await retry;
        expect(AuthRepository.lastAuthError, isNull);
        verify(
          () => mockAuth.signInWithPassword(
            email: any(named: 'email'),
            password: any(named: 'password'),
          ),
        ).called(1);
      },
    );

    test('null session is a failure, not a successful login', () async {
      when(() => mockAuth.currentSession).thenReturn(null);
      when(
        () => mockAuth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async => AuthResponse());
      await expectLater(repo.ensureSession(), throwsA(isA<BackendFailure>()));
      expect(AuthRepository.lastAuthError, isNotNull);
    });
  });
}
