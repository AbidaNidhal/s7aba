import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:s7aba/app_state.dart';
import 'package:s7aba/config.dart' as config;
import 'package:s7aba/main.dart';
import 'package:s7aba/models/forecast.dart';
import 'package:s7aba/services/repository.dart';
import 'package:s7aba/services/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _json(String p) => jsonDecode(File(p).readAsStringSync()) as Map<String, dynamic>;

Future<AppState> _app({String? lang, DateTime? now}) async {
  SharedPreferences.setMockInitialValues({});
  final lf = LocationForecast.fromJson(_json('assets/sample/v1/locations/tunis.json'));
  config.clock = () => now ?? lf.generatedAt.add(const Duration(hours: 1));
  final s = Settings()..language = lang;
  final app = AppState(s, ForecastRepository())
    ..index = ForecastIndex.fromJson(_json('assets/sample/v1/index.json'))
    ..forecast = lf
    ..state = LoadState.ready;
  return app;
}

void main() {
  testWidgets('home shows outfit, reminders and INM credit (fr)', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    await t.pumpWidget(S7abaApp(app: await _app(lang: 'fr')));
    await t.pump();
    expect(find.text('Votre tenue'), findsOneWidget);
    await t.scrollUntilVisible(find.text("N'oubliez pas !"), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text("N'oubliez pas !"), findsOneWidget);
    await t.scrollUntilVisible(find.text('Source : INM'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Source : INM'), findsWidgets);
  });

  testWidgets('activities card and fabric advice show (en)', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    await t.pumpWidget(S7abaApp(app: await _app(lang: 'en')));
    await t.pump();
    final list = find.byType(Scrollable).first;
    await t.scrollUntilVisible(find.text('Best fabrics'), 300, scrollable: list);
    expect(find.text('Wool'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Is today a good day to…'), 300, scrollable: list);
    await t.scrollUntilVisible(find.text('Dry clothes outside'), 300, scrollable: list);
    expect(find.text('Dry clothes outside'), findsOneWidget);
  });

  testWidgets('arabic is right-to-left', (t) async {
    await t.pumpWidget(S7abaApp(app: await _app(lang: 'ar')));
    await t.pump();
    final dir = Directionality.of(t.element(find.byType(Scaffold).first));
    expect(dir, TextDirection.rtl);
    expect(find.text('لباسك اليوم'), findsOneWidget);
  });

  testWidgets('old data shows a warning instead of hiding it', (t) async {
    final app = await _app(lang: 'en');
    config.clock = () => app.forecast!.generatedAt.add(const Duration(hours: 30));
    await t.pumpWidget(S7abaApp(app: app));
    await t.pump();
    expect(find.textContaining('more than a day old'), findsOneWidget);
  });

  testWidgets('after 20:00 the outfit is for tomorrow', (t) async {
    final app = await _app(lang: 'en');
    final d = app.forecast!.days.first.date; // Tunis 21:00 = 20:00 UTC
    config.clock = () => DateTime.parse('${d}T20:00:00Z');
    await t.pumpWidget(S7abaApp(app: app));
    await t.pump();
    expect(find.text("Tomorrow's outfit"), findsOneWidget);
    // evening mode: no "today" wording in the mascot bubble, comparison first
    expect(find.textContaining('than today'), findsWidgets);
    expect(find.text('No umbrella needed today.'), findsNothing);
  });

  testWidgets('no data and no address: explains, no invented weather', (t) async {
    SharedPreferences.setMockInitialValues({});
    final app = AppState(Settings()..language = 'en', ForecastRepository());
    await t.pumpWidget(S7abaApp(app: app));
    await app.refresh();
    await t.pump();
    expect(find.text('The forecast address is not set in this build.'), findsOneWidget);
    expect(find.text('Your outfit'), findsNothing);
  });
}
