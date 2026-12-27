import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dsl/lists_dsl.dart';
import '../test_helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await signInTestUser();
    await SharedPreferences.getInstance();
  });
  tearDownAll(signOutTestUser);

  testWidgets(
      'user can open the PDF import preview with the bundled fixture, see parsed items, confirm, and end up with a new recipe list containing those items',
      (tester) async {
    final expectedListName = uniqueTestName('pdf_quantities');
    final stagedPath = await stagePdfFixtureOnDevice(
      'synthetic_quantities.pdf',
      recipeName: expectedListName,
    );

    final createdIds = <String>[];
    try {
      await launchAppOnListsScreen(tester);
      await tapRecipesButton(tester);
      await waitForRecipesScreen(tester);

      await openPdfImportPreviewFor(tester, stagedPath);

      expectPreviewShowsItems(tester);

      await confirmPdfImport(tester);

      final created = await waitForRecipeNamed(expectedListName);
      expect(
        created,
        isNotEmpty,
        reason:
            'confirming the PDF import should create a new is_recipe=true list',
      );
      createdIds.addAll(created.map((r) => r.id));
    } finally {
      await cleanupListsByIds(createdIds);
    }
  });

  testWidgets(
      'Synthetic PDF: multi-word ingredient names are joined, no spurious split-word items',
      (tester) async {
    final stagedPath = await stagePdfFixtureOnDevice('synthetic_multiword.pdf');

    final createdIds = <String>[];
    try {
      await launchAppOnListsScreen(tester);
      await tapRecipesButton(tester);
      await waitForRecipesScreen(tester);

      await openPdfImportPreviewFor(tester, stagedPath);

      // The preview is a lazy ListView; scroll each row into view before
      // asserting it renders, so the test is independent of viewport height
      // (the CI emulator is shorter than local devices and clips trailing rows).
      await scrollPreviewToItem(tester, 'Reis aus dem Vorrat');
      expectPreviewContainsItem(tester, 'Reis aus dem Vorrat');
      await scrollPreviewToItem(tester, 'Öl zum Wenden');
      expectPreviewContainsItem(tester, 'Öl zum Wenden');
      await scrollPreviewToItem(tester, 'Salz und Pfeffer');
      expectPreviewContainsItem(tester, 'Salz und Pfeffer');

      expectPreviewNotContainsItem(tester, 'aus');
      expectPreviewNotContainsItem(tester, 'dem');
      expectPreviewNotContainsItem(tester, 'zum');
      expectPreviewNotContainsItem(tester, 'Wenden');
    } finally {
      await cleanupListsByIds(createdIds);
    }
  });

  testWidgets(
      'Synthetic PDF: geometry extraction reconstructs one item per visual row',
      (tester) async {
    final stagedPath =
        await stagePdfFixtureOnDevice('synthetic_geometry.pdf');

    final createdIds = <String>[];
    try {
      await launchAppOnListsScreen(tester);
      await tapRecipesButton(tester);
      await waitForRecipesScreen(tester);

      await openPdfImportPreviewFor(tester, stagedPath);

      expectPreviewItemCount(tester, 15);

      // No fragment rows exist in the parsed data at all (viewport-independent).
      expectPreviewNotContainsItem(tester, 'und');
      expectPreviewNotContainsItem(tester, 'rote');
      expectPreviewNotContainsItem(tester, 'geröstetes');
      expectPreviewNotContainsItem(tester, 'frische');

      // The list is a lazy ListView; scroll each trailing row into view before
      // asserting it renders.
      await scrollPreviewToItem(tester, 'Salz und Pfeffer');
      expectPreviewContainsItem(tester, 'Salz und Pfeffer');
      await scrollPreviewToItem(tester, 'Koriander');
      expectPreviewContainsItem(tester, 'Koriander');
      await scrollPreviewToItem(tester, 'geröstetes Brot');
      expectPreviewContainsItem(tester, 'geröstetes Brot');
      await scrollPreviewToItem(tester, 'Naturjoghurt');
      expectPreviewContainsItem(tester, 'Naturjoghurt');
    } finally {
      await cleanupListsByIds(createdIds);
    }
  });

  testWidgets(
      'a file that is not a readable PDF is refused with "PDF nicht lesbar" and no preview opens',
      (tester) async {
    final stagedPath = await stageUnreadablePdfOnDevice();

    await launchAppOnListsScreen(tester);
    await tapRecipesButton(tester);
    await waitForRecipesScreen(tester);

    await attemptPdfImportExpectingRefusal(tester, stagedPath);
  });
}
