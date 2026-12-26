import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/router.dart';
import 'app/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.dark));
  // Every screen is designed for portrait phones.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
  // Failed requests are retried by the user (pull to refresh / "Try again"), not automatically.
  runApp(ProviderScope(retry: (_, _) => null, child: const MyCvApp()));
}

class MyCvApp extends ConsumerWidget {
  const MyCvApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'MyCV',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: ref.watch(routerProvider),
      // English only in v1; RTL/Arabic come later on top of this setup.
      supportedLocales: const [Locale('en')],
    );
  }
}
