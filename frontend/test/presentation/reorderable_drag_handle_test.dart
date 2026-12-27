import 'package:einkaufsliste/presentation/reorderable_drag_handle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _buildInReorderableList({required Widget child}) {
  return MaterialApp(
    home: Scaffold(
      body: ReorderableListView(
        onReorder: (_, _) {},
        children: [
          SizedBox(key: const ValueKey(0), height: 56, child: child),
        ],
      ),
    ),
  );
}

void main() {
  group('ReorderableDragHandle', () {
    testWidgets('renders at least 48x48 dp when index is non-null',
        (tester) async {
      await tester.pumpWidget(
        _buildInReorderableList(child: const ReorderableDragHandle(index: 0)),
      );

      final size = tester.getSize(find.byType(ReorderableDragHandle));
      expect(size.width, greaterThanOrEqualTo(48.0));
      expect(size.height, greaterThanOrEqualTo(48.0));
    });

    testWidgets('contains Icons.drag_handle', (tester) async {
      await tester.pumpWidget(
        _buildInReorderableList(child: const ReorderableDragHandle(index: 0)),
      );

      expect(find.byIcon(Icons.drag_handle), findsOneWidget);
    });

    testWidgets('includes ReorderableDragStartListener when index is non-null',
        (tester) async {
      await tester.pumpWidget(
        _buildInReorderableList(child: const ReorderableDragHandle(index: 0)),
      );

      expect(find.byType(ReorderableDragStartListener), findsOneWidget);
    });

    testWidgets('omits ReorderableDragStartListener when index is null',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ReorderableDragHandle(),
          ),
        ),
      );

      expect(find.byType(ReorderableDragStartListener), findsNothing);
    });

    testWidgets('static variant also renders at least 48x48 dp', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ReorderableDragHandle(),
          ),
        ),
      );

      final size = tester.getSize(find.byType(ReorderableDragHandle));
      expect(size.width, greaterThanOrEqualTo(48.0));
      expect(size.height, greaterThanOrEqualTo(48.0));
    });
  });
}
