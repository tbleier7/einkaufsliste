import 'package:einkaufsliste/core/list_insets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('listPaddingBelowFab', () {
    for (final bottomInset in [0.0, 24.0, 48.0]) {
      testWidgets(
          'reserves bottom inset ($bottomInset) plus the FAB footprint',
          (tester) async {
        late EdgeInsets result;

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData()
                .copyWith(padding: EdgeInsets.only(bottom: bottomInset)),
            child: Builder(
              builder: (context) {
                result = listPaddingBelowFab(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        expect(result.bottom, equals(bottomInset + 88));
        expect(result.top, equals(8.0));
      });
    }
  });
}
