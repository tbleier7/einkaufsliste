// <module>
// The application root: assembles the router and the light and dark themes
// into the single MaterialApp every screen renders inside. App-wide
// configuration and nothing else — it names no feature.
// </module>

import 'package:einkaufsliste/app/router.dart';
import 'package:einkaufsliste/app/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// <description>
// The application root: wires the router and the light/dark themes into
// the single MaterialApp that every screen renders inside. Knows nothing
// about features — it only assembles app-wide configuration.
// </description>
class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goRouter = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'Einkaufsliste',
      theme: appTheme,
      darkTheme: appThemeDark,
      routerConfig: goRouter,
    );
  }
}
