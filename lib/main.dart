import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/localization.dart';
import 'core/supabase_configuration.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (SupabaseConfiguration.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfiguration.url,
      publishableKey: SupabaseConfiguration.publishableKey,
    );
  }
  runApp(const LilamBazarApp());
}

class LilamBazarApp extends StatelessWidget {
  const LilamBazarApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'Lilam Bazar',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xff087e68),
            surface: const Color(0xfff7f8f6),
          ),
          useMaterial3: true,
          inputDecorationTheme: const InputDecorationTheme(
            border: OutlineInputBorder(),
          ),
          cardTheme: const CardThemeData(
            clipBehavior: Clip.antiAlias,
            elevation: 1,
          ),
        ),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
          BazarCupertinoFallbackDelegate(),
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: appRouter,
      );
}
