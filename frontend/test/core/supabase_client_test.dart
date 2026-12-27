import 'package:einkaufsliste/core/supabase_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'missing backend configuration fails before platform initialization',
    () async {
      await expectLater(
        initSupabase(),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('SUPABASE_URL'),
          ),
        ),
      );
    },
  );
}
