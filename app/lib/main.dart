import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'habits/habit_store.dart';
import 'services/repository.dart';
import 'services/settings.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = Settings();
  await settings.load();
  final habits = HabitStore();
  await habits.load();
  final app = AppState(settings, ForecastRepository(), habits: habits);
  runApp(S7abaApp(app: app));
  app.start();
  AppLifecycleListener(onResume: app.resumed);
}

class S7abaApp extends StatelessWidget {
  final AppState app;
  const S7abaApp({super.key, required this.app});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([app, app.settings, app.habits]),
      builder: (context, _) {
        final lang = app.lang;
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
