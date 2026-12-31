import 'package:flutter_test/flutter_test.dart';

import '../integration_test/test_helpers.dart';

void main() {
  test(
    'missing test credentials fail before accessing the live backend',
    () async {
      await expectLater(
        signInTestUser(),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('APP_ENV=dev'),
          ),
        ),
      );
    },
  );
}
