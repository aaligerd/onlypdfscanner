import 'package:flutter/material.dart';

import 'screens/main_shell.dart';
import 'services/ad_service.dart';
import 'services/analytics_service.dart';
import 'services/preferences_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppPreferences.instance.load();
  await AnalyticsService.instance.init();
  await AdService.instance.init();
  runApp(const OnlyPdfScannerApp());
}

class OnlyPdfScannerApp extends StatelessWidget {
  const OnlyPdfScannerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferences.instance;

    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) {
        return MaterialApp(
          title: 'OnlyPDF Scanner',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: prefs.themeMode,
          navigatorObservers: AnalyticsService.instance.navigatorObservers,
          home: const MainShell(),
        );
      },
    );
  }
}
