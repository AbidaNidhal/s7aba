import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../config.dart';
import '../habits/feedback.dart';
import '../habits/tips.dart';
import '../l10n/strings.dart';
import '../models/forecast.dart';
import 'habit_cards.dart';
import 'place_picker.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'week_screen.dart';
import 'widgets.dart';

class HomeScreen extends StatelessWidget {
  final AppState app;
  final String lang;
  const HomeScreen({super.key, required this.app, required this.lang});

  String _greeting() {
    final h = tunisNow().hour;
    return tr(lang, h < 12 ? 'greet_morning' : (h < 18 ? 'greet_afternoon' : 'greet_evening'));
  }

  @override
  Widget build(BuildContext context) {
    final f = app.forecast;
    final focus = app.focusDay();
    final day = focus.day;
    final mood = day?.available == true ? day!.mascot : 'unknown';
    final sky = skyFor(mood);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [sky[0], sky[1], const Color(0xFFF3F6FB)], stops: const [0, .35, .6]),
        ),
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: app.refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                if (useSample) _sampleBanner(),
                _topBar(context, f),
                const SizedBox(height: 12),
                ..._body(context, f, day, focus.tomorrow, mood),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sampleBanner() => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(color: const Color(0xFFB00020), borderRadius: BorderRadius.circular(10)),
        child: Text(tr(lang, 'sample_banner'),
            textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
      );

  Widget _topBar(BuildContext context, LocationForecast? f) {
    final name = f?.place.name(lang) ?? '…';
    return Row(children: [
      Expanded(
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: ActionChip(
            avatar: Icon(app.settings.useGps ? Icons.my_location : Icons.place, size: 18),
            label: Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            backgroundColor: Colors.white.withValues(alpha: .85),
            side: BorderSide.none,
            shape: const StadiumBorder(),
            onPressed: () => showPlacePicker(context, app, lang),
          ),
        ),
      ),
      IconButton.filledTonal(
        tooltip: tr(lang, 'next_days'),
        onPressed: f == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => WeekScreen(app: app, lang: lang))),
        icon: const Icon(Icons.calendar_month),
      ),
      const SizedBox(width: 6),
      IconButton.filledTonal(
        tooltip: tr(lang, 'settings'),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsScreen(app: app, lang: lang))),
        icon: const Icon(Icons.tune),
      ),
    ]);
  }

  List<Widget> _body(BuildContext context, LocationForecast? f, Day? day, bool tomorrow, String mood) {
    if (f == null) {
      if (app.state == LoadState.loading) {
        return [
          const SizedBox(height: 80),
          Center(child: svg('assets/mascot/unknown.svg', 140)),
          const SizedBox(height: 12),
          Center(child: Text(tr(lang, 'loading'), style: const TextStyle(fontWeight: FontWeight.w700))),
        ];
      }
      return [
        const SizedBox(height: 60),
        Center(child: svg('assets/mascot/unknown.svg', 140)),
        const SizedBox(height: 12),
        Text(tr(lang, app.error == 'not_configured' ? 'not_configured' : 'no_data'),
            textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 12),
        Center(child: FilledButton(onPressed: app.refresh, child: Text(tr(lang, 'retry')))),
      ];
    }

    final now = app.nowPoint();
    final age = app.age ?? Duration.zero;
    final s = app.settings;
    final w = <Widget>[];

    if (app.gpsDistanceKm != null) {
      w.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(tr(lang, 'nearest_point', {'place': f.place.name(lang), 'km': app.gpsDistanceKm!.round()}),
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: ink)),
      ));
    }
    if (age > staleAfter || app.offline) {
      w.add(FreshnessBanner(age: age, offline: app.offline, lang: lang));
      w.add(const SizedBox(height: 12));
    }

    w.add(Text(tr(lang, tomorrow ? 'tomorrow_in' : 'today_in', {'place': f.place.name(lang)}),
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ink)));
    w.add(const SizedBox(height: 8));
    w.add(MascotGreeting(
      mood: mood,
      greeting: _greeting(),
      messages: day?.available == true ? day!.messages : [Message('data_unavailable', const {})],
      lang: lang,
      settings: s,
      lead: tomorrow ? compareLines(day?.vsPrevious, lang, s) : const [],
      tomorrow: tomorrow,
    ));
    w.add(const SizedBox(height: 14));
    w.add(_current(now, day));
    w.add(const SizedBox(height: 12));

    if (day == null || !day.available || day.outfit == null) {
      w.add(Section(child: Text(tr(lang, 'no_today'))));
    } else {
      w.add(OutfitCard(
        key: ValueKey('${day.date}${s.presentation}${s.style}'),
        day: day,
        settings: s,
        lang: lang,
        tomorrow: tomorrow,
        offset: identical(day, f.dayFor(day.date)) ? 0 : app.habits.offsetFor(day.date),
      ));
      w.add(const SizedBox(height: 12));
      final packed = app.habits.packed(day.date);
      w.add(ForgetGrid(
        day: day,
        lang: lang,
        settings: s,
        tomorrow: tomorrow,
        packed: packed,
        onToggle: s.bagCheck ? (item, value) => _pack(day, item.id, value) : null,
      ));
      if (s.bagCheck && _bagReady(day)) {
        if (s.tips) {
          w.add(const SizedBox(height: 12));
          w.add(TipCard(tip: tipFor(day), lang: lang));
        }
        if (app.reminders.supported && !s.reminder && !s.reminderOffered) {
          w.add(const SizedBox(height: 12));
          w.add(ReminderOffer(app: app, lang: lang));
        }
      }
      final today = f.dayFor(tunisDate(tunisNow()));
      if (s.comfortQuestion && tunisNow().hour >= comfortFromHour && today?.outfit != null) {
        w.add(const SizedBox(height: 12));
        w.add(ComfortCard(app: app, date: today!.date, lang: lang));
      }
      if (day.activities.isNotEmpty) {
        w.add(const SizedBox(height: 12));
        w.add(ActivitiesCard(day: day, lang: lang, tomorrow: tomorrow));
      }
    }
    final hours = app.nextHours(24);
    if (hours.isNotEmpty) {
      w.add(const SizedBox(height: 12));
      w.add(HourlyStrip(hours: hours, settings: s, lang: lang));
    }
    w.add(const SizedBox(height: 12));
    w.add(SourceFooter(f: f, day: day, lang: lang, warningsUrl: app.index?.warningsUrl ?? 'https://www.meteo.tn/'));
    return w;
  }

  bool _bagReady(Day day) =>
      day.accessories.isNotEmpty && day.accessories.every((a) => app.habits.packed(day.date).contains(a.id));

  void _pack(Day day, String item, bool value) {
    app.habits.setPacked(day.date, item, value);
    app.feedback.play(!value ? Cue.untick : (_bagReady(day) ? Cue.complete : Cue.tick));
  }

  Widget _current(HourPoint? now, Day? day) {
    final s = app.settings;
    final cond = now?.condition ?? day?.condition ?? 'unknown';
    final official = day?.official.isNotEmpty == true ? day!.official : null;
    String? officialLabel;
    if (official != null) {
      // INM periods: 00-12 (anchor 09), 12-19 (15), 19-24 (21).
      final h = tunisNow().hour;
      final anchor = h < 12 ? 9 : (h < 19 ? 15 : 21);
      final slot = official.firstWhere((o) => o.time.hour == anchor, orElse: () => official.first);
      officialLabel = slot.labelIn(lang);
    }
    return Section(
      child: Row(children: [
        weatherIcon(cond, 72, night: now?.isDay == false),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(now != null ? s.temp(now.temp) : s.temp(day?.tempMax),
                style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, height: 1)),
            if (now?.feels != null)
              Text(tr(lang, 'feels_like', {'t': s.temp(now!.feels)}), style: const TextStyle(fontWeight: FontWeight.w700, color: inkSoft)),
            Text(officialLabel ?? tr(lang, 'cond_$cond'), style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
        ),
        if (day != null)
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(s.temp(day.tempMax), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text(s.temp(day.tempMin), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: inkSoft)),
            if (now?.wind != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.air, size: 16, color: inkSoft),
                  Text(' ${now!.wind!.round()} km/h', style: const TextStyle(fontSize: 12.5, color: inkSoft)),
                ]),
              ),
          ]),
      ]),
    );
  }
}
