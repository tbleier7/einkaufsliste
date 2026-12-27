// <module>
// Initializes the shared Supabase client from build configuration, rejects
// missing values before connecting, and exposes it to repositories.
// </module>

import 'package:supabase_flutter/supabase_flutter.dart';

const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

bool _initialized = false;

// <description>
// Initializes the backend once using the values supplied to the Flutter build.
// </description>
Future<void> initSupabase() async {
  if (_initialized) return;
  if (_supabaseUrl.isEmpty || _supabaseAnonKey.isEmpty) {
    throw StateError(
      'SUPABASE_URL and SUPABASE_ANON_KEY are required. '
      'Pass --dart-define-from-file=dart_defines.json when building the app.',
    );
  }
  await Supabase.initialize(url: _supabaseUrl, anonKey: _supabaseAnonKey);
  _initialized = true;
}

/// Global Supabase client accessor.
SupabaseClient get supabase => Supabase.instance.client;
