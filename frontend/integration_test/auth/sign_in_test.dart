import 'package:einkaufsliste/app/app.dart';
import 'package:einkaufsliste/core/auth_repository.dart';
import 'package:einkaufsliste/core/supabase_client.dart';
import 'package:einkaufsliste/presentation/lists_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../test_helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initSupabase();
    // Force a real login request instead of accepting a cached session.
    await supabase.auth.signOut(scope: SignOutScope.local);
    await SharedPreferences.getInstance();
  });
  tearDownAll(signOutTestUser);

  testWidgets('sign in succeeds and /lists renders without auth error',
      (tester) async {
    await AuthRepository(
      supabase,
      email: testUserEmail,
      password: testUserPassword,
    ).autoSignIn().timeout(const Duration(seconds: 30));

    expect(AuthRepository.lastAuthError, isNull,
        reason: 'Fresh login failed: ${AuthRepository.lastAuthError}');
    expect(
      supabase.auth.currentUser?.email == testUserEmail,
      isTrue,
      reason: 'Fresh login must use the configured test account.',
    );
    expect(supabase.auth.currentSession, isNotNull);

    await tester.pumpWidget(const ProviderScope(child: App()));

    await pumpUntilFound(tester, find.text('Einkaufsliste'));

    expect(find.text('Nicht angemeldet.'), findsNothing);
    await pumpUntilFound(
      tester,
      find.byWidgetPredicate(
          (widget) => widget is ListTilesList || widget is ListsEmptyState),
      timeout: const Duration(seconds: 30),
    );
  });
}
