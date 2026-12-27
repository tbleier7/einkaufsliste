// <module>
// Puts authentication into the provider graph, alive for the whole run so the
// session outlives every screen that asks about it. The only route from a
// widget to the auth repository.
// </module>

import 'package:einkaufsliste/core/auth_repository.dart';
import 'package:einkaufsliste/core/supabase_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'auth_providers.g.dart';

// <description>
// Puts authentication into the provider graph, alive for the whole run so the
// session outlives every screen that asks about it. The only route from a
// widget to the auth repository.
// </description>
@Riverpod(keepAlive: true)
AuthRepository authRepository(Ref ref) => AuthRepository(supabase);
