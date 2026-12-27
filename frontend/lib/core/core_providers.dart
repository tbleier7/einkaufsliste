// <module>
// Puts the services no single feature owns into the provider graph — today the
// SharedPreferences-backed cache, kept alive for the whole run so every
// feature reads and writes through one instance rather than its own.
// </module>

import 'package:einkaufsliste/core/local_cache.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'core_providers.g.dart';

// <description>
// Puts the services no single feature owns into the provider graph — today the
// SharedPreferences-backed cache, kept alive for the whole run so every
// feature reads and writes through one instance rather than its own.
// </description>
@Riverpod(keepAlive: true)
Future<LocalCache> localCache(Ref ref) async {
  final prefs = await SharedPreferences.getInstance();
  return LocalCache(prefs);
}
