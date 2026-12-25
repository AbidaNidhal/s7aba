import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:s7aba/app_state.dart';
import 'package:s7aba/config.dart' as config;
import 'package:s7aba/habits/feedback.dart';
import 'package:s7aba/habits/habit_store.dart';
import 'package:s7aba/habits/reminder_text.dart';
import 'package:s7aba/habits/reminders.dart';
import 'package:s7aba/habits/tips.dart';
import 'package:s7aba/l10n/strings.dart';
import 'package:s7aba/main.dart';
import 'package:s7aba/models/forecast.dart';
import 'package:s7aba/services/repository.dart';
import 'package:s7aba/services/settings.dart';
import 'package:s7aba/ui/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _json(String p) => jsonDecode(File(p).readAsStringSync()) as Map<String, dynamic>;
LocationForecast _tunis() => LocationForecast.fromJson(_json('assets/sample/v1/locations/tunis.json'));

class _Sounds extends FeedbackPlayer {
  _Sounds(super.settings);
  final played = <Cue>[];
  @override
  Future<void> playSound(Cue cue) async => played.add(cue);
}

class _Reminders extends Reminders {
  bool allow = true;
  int plans = 0, cancels = 0;
  @override
  bool get supported => true;
  @override
  Future<bool> requestPermission() async => allow;
  @override
  Future<void> schedule({required forecast, required settings, required habits, required lang}) async => plans++;
  @override
  Future<void> enableBackgroundRefresh() async {}
  @override
  Future<void> cancel() async => cancels++;
}

Future<(AppState, _Sounds, _Reminders)> _app({DateTime? now}) async {
  SharedPreferences.setMockInitialValues({});
  final lf = _tunis();
  config.clock = () => now ?? lf.generatedAt.add(const Duration(hours: 1));
  final s = Settings()..language = 'en';
  final sounds = _Sounds(s);
  final reminders = _Reminders();
  final app = AppState(s, ForecastRepository(), feedback: sounds, reminders: reminders)
    ..index = ForecastIndex.fromJson(_json('assets/sample/v1/index.json'))
    ..forecast = lf
    ..state = LoadState.ready;
  return (app, sounds, reminders);
}

/// A tall screen, so every card of the list is built.
void _tall(WidgetTester t) {
  t.view.physicalSize = const Size(1080, 12000);
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
}

void main() {
  tearDown(() => config.clock = DateTime.now);

  group('store', () {
    test('ticks and answers survive a restart', () async {
      SharedPreferences.setMockInitialValues({});
      final a = HabitStore();
      await a.setPacked('2026-12-25', 'scarf', true);
      await a.setPacked('2026-12-25', 'umbrella', true);
      await a.setPacked('2026-12-25', 'umbrella', false);
      await a.setAnswer('2026-12-24', Comfort.cold);
      final b = HabitStore();
      await b.load();
      expect(b.packed('2026-12-25'), {'scarf'});
      expect(b.answer('2026-12-24'), Comfort.cold);
      expect(b.exportCsv(), 'date,answer\n2026-12-24,cold');
      await b.deleteAnswers();
      final c = HabitStore();
      await c.load();
      expect(c.answers, isEmpty);
    });

    test('old ticks are removed', () async {
      SharedPreferences.setMockInitialValues({});
      final h = HabitStore();
      for (var d = 10; d < 20; d++) {
        await h.setPacked('2026-12-$d', 'scarf', true);
      }
      expect(h.packed('2026-12-12'), isEmpty);
      expect(h.packed('2026-12-19'), {'scarf'});
    });

    test('damaged storage does not stop the app', () async {
      SharedPreferences.setMockInitialValues({'habits.bag': '{oops', 'habits.answers': '{"2026-12-24":"freezing"}'});
      final h = HabitStore();
      await h.load();
      expect(h.answers, isEmpty);
    });

    test('correction: from the next day, limited, stable on "right"', () async {
      SharedPreferences.setMockInitialValues({});
      final h = HabitStore();
      await h.setAnswer('2026-12-01', Comfort.cold);
      expect(h.offsetFor('2026-12-01'), 0);
      expect(h.offsetFor('2026-12-02'), -1);
      await h.setAnswer('2026-12-02', Comfort.right);
      await h.setAnswer('2026-12-03', Comfort.other);
      expect(h.offsetFor('2026-12-04'), -1);
      for (var d = 4; d < 10; d++) {
        await h.setAnswer('2026-12-0$d', Comfort.cold);
      }
      expect(h.offsetFor('2026-12-10'), -HabitStore.maxOffset);
      await h.setAnswer('2026-12-10', Comfort.warm);
      expect(h.offsetFor('2026-12-11'), -HabitStore.maxOffset + 1); // reacts at once
    });
  });

  group('reminder text', () {
    late LocationForecast f;
    late Settings s;
    late HabitStore h;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      f = _tunis();
      s = Settings()..reminderMinutes = 7 * 60;
      h = HabitStore();
    });
    List<ReminderNote> plan(DateTime now, {LocationForecast? forecast, bool none = false}) =>
        planReminders(forecast: none ? null : (forecast ?? f), settings: s, habits: h, lang: 'en', now: now);

    test('one a day, in the future, at Tunisian time', () {
      final now = DateTime.parse('${f.days.first.date}T05:59:00Z'); // 06:59 in Tunis
      final p = plan(now);
      expect(p.length, reminderDaysAhead);
      expect(p.first.at, DateTime.parse('${f.days.first.date}T06:00:00Z'));
      for (var i = 1; i < p.length; i++) {
        expect(p[i].at.difference(p[i - 1].at), const Duration(days: 1));
      }
      expect(plan(p.first.at).first.at, p[1].at);
    });

    test('recent forecast: outfit, items and INM credit; old forecast: no weather', () {
      final p = plan(f.generatedAt);
      final fresh = p.where((n) => n.at.difference(f.generatedAt) <= config.veryOldAfter);
      final old = p.where((n) => n.at.difference(f.generatedAt) > config.veryOldAfter);
      expect(fresh, isNotEmpty);
      expect(old, isNotEmpty);
      for (final n in fresh) {
        expect(n.title, contains('°C'));
        expect(n.body, contains('Source'));
      }
      for (final n in old) {
        expect('${n.title}${n.body}', isNot(contains('°')));
      }
      expect(plan(f.generatedAt, none: true).first.body, tr('en', 'rem_open'));
    });

    test('evening reminder is about tomorrow', () {
      s.reminderMinutes = 21 * 60;
      final now = DateTime.parse('${f.days.first.date}T19:00:00Z');
      final n = planReminders(
          forecast: f, settings: s, habits: h, lang: 'en', now: now.isBefore(f.generatedAt) ? f.generatedAt : now);
      expect(n.first.title, startsWith('Tomorrow in'));
      final t = f.days[1];
      expect(n.first.title, contains('${t.tempMax!.round()}°C'));
    });
  });

  test('tips: every tip has a text, one per day, fits the weather', () {
    for (final id in [...tipsAnyDay, ...tipsRain, ...tipsSun, ...tipsCold, ...tipsHot]) {
      expect(hasKey('tip_$id'), isTrue, reason: id);
    }
    for (final d in _tunis().days.where((d) => d.available)) {
      expect(tipFor(d), tipFor(d));
      if (d.rainDecision == 'none') expect(tipsRain, isNot(contains(tipFor(d))));
    }
  });

  test('every sound has a file', () {
    for (final c in Cue.values) {
      expect(File('assets/sounds/${c.name}.wav').existsSync(), isTrue, reason: c.name);
    }
  });

  testWidgets('bag check: count, sounds, tip and one reminder offer', (t) async {
    _tall(t);
    final (app, sounds, reminders) = await _app();
    final items = app.focusDay().day!.accessories;
    expect(items.length, greaterThan(1));
    await t.pumpWidget(S7abaApp(app: app));
    await t.pump();
    expect(find.text('${items.length} of ${items.length} left'), findsOneWidget);
    expect(find.text('Tip of the day'), findsNothing);
    for (final a in items) {
      final label = a.id == 'jacket' ? tr('en', 'g_${a.params['item']}') : tr('en', 'acc_${a.id}');
      await t.tap(find.descendant(of: find.byType(GestureDetector), matching: find.text(label)).last);
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(sounds.played, [...List.filled(items.length - 1, Cue.tick), Cue.complete]);
    expect(find.text('All packed'), findsOneWidget);
    expect(find.text('Tip of the day'), findsOneWidget);

    await t.tap(find.text('No, thanks'));
    await t.pumpAndSettle();
    expect(find.text('No, thanks'), findsNothing);
    expect(app.settings.reminder, isFalse);
    expect(reminders.plans, 0);
  });

  testWidgets('sounds off: tick stays silent', (t) async {
    _tall(t);
    final (app, sounds, _) = await _app();
    app.settings.sounds = false;
    await app.feedback.play(Cue.tick);
    expect(sounds.played, isEmpty);
  });

  testWidgets('evening question: shown from 18:00, moves tomorrow, can be stopped', (t) async {
    _tall(t);
    final date = _tunis().days.first.date;
    final (app, sounds, _) = await _app(now: DateTime.parse('${date}T16:30:00Z')); // 17:30
    await t.pumpWidget(S7abaApp(app: app));
    await t.pump();
    expect(find.text("How was today's outfit?"), findsNothing);

    config.clock = () => DateTime.parse('${date}T17:30:00Z'); // 18:30
    await app.settings.update((_) {});
    await t.pumpAndSettle();
    await t.tap(find.text('I was cold'));
    await t.pumpAndSettle();
    expect(sounds.played, [Cue.answer]);
    expect(find.textContaining('colder'), findsOneWidget);
    expect(app.habits.offsetFor(date), 0);
    expect(app.habits.offsetFor(app.forecast!.days[1].date), -1);

    await app.habits.deleteAnswers();
    await t.pumpAndSettle();
    await t.tap(find.text("Don't ask again"));
    await t.pumpAndSettle();
    expect(find.text("How was today's outfit?"), findsNothing);
  });

  testWidgets('settings: reminder needs permission, off cancels it', (t) async {
    _tall(t);
    final (app, _, reminders) = await _app();
    reminders.allow = false;
    await t.pumpWidget(MaterialApp(home: SettingsScreen(app: app, lang: 'en')));
    await t.tap(find.text('Remind me what to wear'));
    await t.pump();
    expect(app.settings.reminder, isFalse);
    expect(find.textContaining('blocks notifications'), findsOneWidget);

    reminders.allow = true;
    await t.tap(find.text('Remind me what to wear'));
    await t.pumpAndSettle();
    expect(app.settings.reminder, isTrue);
    expect(reminders.plans, greaterThan(0));
    await t.tap(find.text('In the evening, for tomorrow'));
    await t.pumpAndSettle();
    expect(app.settings.reminderMinutes, 21 * 60);

    await t.tap(find.text('Remind me what to wear'));
    await t.pumpAndSettle();
    expect(reminders.cancels, 1);
  });
}
