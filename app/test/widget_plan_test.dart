import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:s7aba/app_state.dart';
import 'package:s7aba/config.dart' as config;
import 'package:s7aba/habits/habit_store.dart';
import 'package:s7aba/home_widget/home_screen_widget.dart';
import 'package:s7aba/home_widget/widget_plan.dart';
import 'package:s7aba/l10n/strings.dart';
import 'package:s7aba/models/forecast.dart';
import 'package:s7aba/services/repository.dart';
import 'package:s7aba/services/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

LocationForecast _load(String id) =>
    LocationForecast.fromJson(jsonDecode(File('assets/sample/v1/locations/$id.json').readAsStringSync()));

const _res = 'android/app/src/main/res';

class _Widget extends HomeScreenWidget {
  final langs = <String>[];
  @override
  bool get supported => true;
  @override
  Future<void> update({required forecast, required settings, required habits, required lang}) async => langs.add(lang);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocationForecast f;
  late Settings s;
  late HabitStore h;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    f = _load('tunis');
    s = Settings();
    h = HabitStore();
  });
  tearDown(() => config.clock = DateTime.now);

  Map<String, Object?> plan({LocationForecast? forecast, DateTime? now, String lang = 'fr', bool sample = false}) =>
      widgetPlan(forecast: forecast ?? f, settings: s, habits: h, lang: lang, now: now ?? f.generatedAt, sample: sample);
  List<Map<String, Object?>> slots(Map<String, Object?> p) => (p['slots'] as List).cast();
  DateTime from(Map<String, Object?> slot) => DateTime.fromMillisecondsSinceEpoch(slot['from'] as int, isUtc: true);

  test('one slot an hour, without gaps, until the forecast is 24 h old', () {
    final l = slots(plan());
    expect(from(l.first).isAfter(f.generatedAt), isFalse);
    for (var i = 1; i < l.length; i++) {
      expect(l[i]['from'], l[i - 1]['to']);
    }
    expect(l.last['to'], f.generatedAt.add(config.veryOldAfter).millisecondsSinceEpoch);
    expect(slots(plan(now: f.generatedAt.add(const Duration(hours: 25)))), isEmpty);
    expect(slots(widgetPlan(forecast: null, settings: s, habits: h, lang: 'fr', now: f.generatedAt)), isEmpty);
  });

  test('from 20:00 it shows tomorrow with the values of the day', () {
    for (final slot in slots(plan())) {
      final local = from(slot).add(config.tunisOffset);
      final evening = local.hour >= config.eveningHour;
      expect(slot['title'], startsWith(evening ? 'Demain' : "Aujourd'hui"));
      final day = f.dayFor(config.tunisDate(evening ? local.add(const Duration(days: 1)) : local))!;
      expect(slot['range'], contains(s.temp(day.tempMin, unit: false)));
      if (evening) expect(slot['temp'], s.temp(day.tempMax, unit: false));
      if (!evening) {
        final hour = f.hourly.firstWhere((p) => p.time.instant.isAtSameMomentAs(from(slot)));
        expect(slot['temp'], s.temp(hour.temp, unit: false));
      }
    }
  });

  test('credits the sources, shows the age after 6 h, marks sample data', () {
    final l = slots(plan());
    expect(l.first['source'], 'INM · MET Norway');
    expect(l.first['updated'], matches(RegExp(r'^\d\d:\d\d$')));
    expect(l.last['updated'], startsWith('il y a'));
    expect(slots(plan(sample: true)).first['source'], tr('fr', 'sample_banner'));
  });

  test('every name in every plan has a drawable', () {
    for (final file in Directory('assets/sample/v1/locations').listSync()) {
      final forecast = LocationForecast.fromJson(jsonDecode((file as File).readAsStringSync()));
      for (final p in Settings.presentations) {
        for (final style in Settings.styles) {
          s
            ..presentation = p
            ..style = style;
          for (final slot in slots(plan(forecast: forecast, now: forecast.generatedAt))) {
            expect(File('$_res/drawable/widget_sky_${slot['mood']}.xml').existsSync(), isTrue);
            for (final name in [
              'mascot_${slot['mood']}',
              'weather_${slot['weather']}',
              for (final i in [...slot['wear'] as List, ...slot['take'] as List]) 'item_${i['id']}',
            ]) {
              expect(File('$_res/drawable-nodpi/widget_$name.png').existsSync(), isTrue, reason: name);
            }
          }
        }
      }
    }
  });

  test('widget images match the app images', () {
    for (final (dir, prefix) in [('items', 'item'), ('weather', 'weather'), ('mascot', 'mascot')]) {
      for (final file in Directory('assets/$dir').listSync()) {
        final name = file.uri.pathSegments.last.replaceAll('.svg', '');
        if (name == 'icon') continue;
        expect(File('$_res/drawable-nodpi/widget_${prefix}_$name.png').existsSync(), isTrue,
            reason: '$name: run node tools/gen_widget_images.js');
      }
    }
  });

  test('a changed setting draws the widget again, in the new language', () async {
    config.clock = () => f.generatedAt;
    final w = _Widget();
    final app = AppState(s..language = 'en', ForecastRepository(), habits: h, homeWidget: w)
      ..forecast = f
      ..state = LoadState.ready;
    await s.update((s) => s.language = 'ar');
    await pumpEventQueue();
    expect(w.langs, isNotEmpty);
    expect(w.langs.last, 'ar');
    expect(s.backgroundLang, 'ar');
    app.dispose();
  });
}
