import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'l10n/strings.dart';
import 'services/repository.dart';
import 'services/settings.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = Settings();
  await settings.load();
  final app = AppState(settings, ForecastRepository());
  runApp(S7abaApp(app: app));
  app.start();
}

/// Phone language if supported, else French (most common UI language in
/// Tunisia after Arabic; Arabic users get Arabic automatically).
String resolveLanguage(String? chosen, List<Locale> device) {
  if (chosen != null) return chosen;
  for (final l in device) {
    if (supportedLanguages.contains(l.languageCode)) return l.languageCode;
  }
  return 'fr';
}

class S7abaApp extends StatelessWidget {
  final AppState app;
  const S7abaApp({super.key, required this.app});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([app, app.settings]),
      builder: (context, _) {
        final lang = resolveLanguage(app.settings.language, WidgetsBinding.instance.platformDispatcher.locales);
        return MaterialApp(
          title: 'S7ABA',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(lang),
          locale: Locale(lang),
          supportedLocales: const [Locale('ar'), Locale('fr'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: HomeScreen(app: app, lang: lang),
        );
      },
    );
  }
}
