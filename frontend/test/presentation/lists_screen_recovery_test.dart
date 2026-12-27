import 'dart:async';

import 'package:einkaufsliste/core/auth_providers.dart';
import 'package:einkaufsliste/core/auth_repository.dart';
import 'package:einkaufsliste/core/crashlytics_reporter.dart';
import 'package:einkaufsliste/core/list_providers.dart';
import 'package:einkaufsliste/core/list_repository.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:einkaufsliste/presentation/lists_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Client extends Mock implements SupabaseClient {}

class _Auth extends Mock implements GoTrueClient {}

class _User extends Mock implements User {}

class _Session extends Mock implements Session {
  _Session() {
    when(() => user).thenReturn(_User());
  }
}

class _Lists extends Mock implements ListRepository {}

void main() {
  late _Client client;
  late _Auth auth;
  late _Session expired;
  late _Session refreshed;
  late _Lists lists;
  late Session current;
  late AuthRepository repository;

  final existing = ShoppingList(
    id: 'existing',
    name: 'Wocheneinkauf',
    ownerId: 'user',
    createdAt: DateTime(2026),
  );

  setUp(() {
    client = _Client();
    auth = _Auth();
    expired = _Session();
    refreshed = _Session();
    lists = _Lists();
    current = expired;
    when(() => client.auth).thenReturn(auth);
    when(() => auth.currentSession).thenAnswer((_) => current);
    when(() => expired.isExpired).thenReturn(true);
    when(() => expired.refreshToken).thenReturn('three-weeks-old-refresh');
    when(() => refreshed.isExpired).thenReturn(false);
    repository = AuthRepository(
      client,
      email: '',
      password: '',
      requestTimeout: const Duration(seconds: 1),
    );
    CrashlyticsReporter.recordError = (e, s, {fatal = false}) async {};
  });

  tearDown(() {
    CrashlyticsReporter.recordError = CrashlyticsReporter.defaultRecordError;
    AuthRepository.lastAuthError = null;
  });

  Widget host() => ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(repository),
      listRepositoryProvider.overrideWithValue(lists),
    ],
    child: const MaterialApp(home: ListsScreen()),
  );

  testWidgets(
    'expired session and failed list load recover without a data mutation',
    (tester) async {
      var refreshAttempts = 0;
      when(() => auth.refreshSession()).thenAnswer((_) async {
        if (++refreshAttempts == 1) {
          throw AuthRetryableFetchException(
            statusCode: '526',
            message: 'private-response',
          );
        }
        current = refreshed;
        return AuthResponse(session: refreshed);
      });
      var listAttempts = 0;
      when(() => lists.watchMyLists()).thenAnswer(
        (_) => ++listAttempts == 1
            ? Stream.error(
                const PostgrestException(
                  message: 'private-response',
                  code: '526',
                ),
              )
            : Stream.value([existing]),
      );

      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.textContaining('vorübergehend'), findsOneWidget);
      expect(
        listAttempts,
        0,
        reason: 'No list request before session recovery',
      );
      expect(find.textContaining('private-response'), findsNothing);
      expect(
        tester
            .widget<FloatingActionButton>(find.byType(FloatingActionButton))
            .onPressed,
        isNull,
      );

      await tester.tap(find.byKey(const ValueKey('retry_lists_button')));
      await tester.pumpAndSettle();
      expect(listAttempts, 1);
      expect(find.byKey(const ValueKey('retry_lists_button')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('retry_lists_button')));
      await tester.pumpAndSettle();
      expect(find.text('Wocheneinkauf'), findsOneWidget);
      expect(find.byKey(const ValueKey('retry_lists_button')), findsNothing);
      expect(refreshAttempts, 2);
      expect(listAttempts, 2);
      verifyNever(() => lists.createList(any()));
      verifyNever(() => lists.deleteList(any()));
      verifyNever(
        () => auth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
      verifyNever(() => auth.signOut());
    },
  );

  testWidgets(
    'continuing outage exposes retry without automatic request loops',
    (tester) async {
      when(
        () => auth.refreshSession(),
      ).thenThrow(AuthRetryableFetchException(statusCode: '526'));
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 30));
      verify(() => auth.refreshSession()).called(1);
      expect(find.byKey(const ValueKey('retry_lists_button')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('retry_lists_button')));
      await tester.pumpAndSettle();
      verify(() => auth.refreshSession()).called(1);
      expect(find.byKey(const ValueKey('retry_lists_button')), findsOneWidget);
      verifyNever(() => lists.watchMyLists());
    },
  );

  testWidgets('slow refresh times out and retry shares the pending request', (
    tester,
  ) async {
    final response = Completer<AuthResponse>();
    when(() => auth.refreshSession()).thenAnswer((_) => response.future);
    when(
      () => lists.watchMyLists(),
    ).thenAnswer((_) => Stream.value([existing]));
    await tester.pumpWidget(host());
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('retry_lists_button')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('retry_lists_button')));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byKey(const ValueKey('retry_lists_button')), findsNothing);
    current = refreshed;
    response.complete(AuthResponse(session: refreshed));
    await tester.pumpAndSettle();
    expect(find.text('Wocheneinkauf'), findsOneWidget);
    verify(() => auth.refreshSession()).called(1);
  });

  testWidgets(
    'finishing refresh after leaving the screen does not open a list subscription',
    (tester) async {
      final response = Completer<AuthResponse>();
      when(() => auth.refreshSession()).thenAnswer((_) => response.future);
      await tester.pumpWidget(host());
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      current = refreshed;
      response.complete(AuthResponse(session: refreshed));
      await tester.pumpAndSettle();
      verifyNever(() => lists.watchMyLists());
      expect(tester.takeException(), isNull);
    },
  );
}
