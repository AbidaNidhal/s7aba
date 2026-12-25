import '../config.dart';
import '../habits/habit_store.dart';
import '../l10n/strings.dart';
import '../models/forecast.dart';
import '../outfit/personal.dart';
import '../outfit/wardrobe.dart';
import '../services/settings.dart';

/// Everything the home screen widget shows, one slot for each hour, with the
/// final texts. The Kotlin side only finds the slot of the current time and
/// draws it, so all rules stay here and the widget stays correct at midnight
/// and in the evening without the app.
///
/// Slots end [veryOldAfter] after the forecast was made. After the last slot
/// the widget shows no weather, only an invitation to open the app.
Map<String, Object?> widgetPlan({
  required LocationForecast? forecast,
  required Settings settings,
  required HabitStore habits,
  required String lang,
  required DateTime now,
  bool sample = useSample,
}) {
  final slots = <Map<String, Object?>>[];
  if (forecast != null) {
    final utc = now.toUtc();
    final end = forecast.generatedAt.toUtc().add(veryOldAfter);
    for (var h = DateTime.utc(utc.year, utc.month, utc.day, utc.hour); h.isBefore(end); h = h.add(const Duration(hours: 1))) {
      final slot = _slot(h, forecast, settings, habits, lang, sample);
      if (slot == null) continue;
      final next = h.add(const Duration(hours: 1));
      slots.add({
        'from': h.millisecondsSinceEpoch,
        'to': (next.isAfter(end) ? end : next).millisecondsSinceEpoch,
        ...slot,
      });
    }
  }
  return {'rtl': lang == 'ar', 'empty': tr(lang, 'widget_open'), 'slots': slots};
}

Map<String, Object?>? _slot(DateTime hour, LocationForecast f, Settings s, HabitStore habits, String lang, bool sample) {
  final local = hour.add(tunisOffset);
  // Same rule as the home screen: in the evening the question is tomorrow.
  var tomorrow = local.hour >= eveningHour;
  Day? published(DateTime t) {
    final d = f.dayFor(tunisDate(t));
    return d != null && d.available && d.outfit != null ? d : null;
  }

  var day = tomorrow ? published(local.add(const Duration(days: 1))) : published(local);
  if (day == null && tomorrow) {
    tomorrow = false;
    day = published(local);
  }
  if (day == null) return null;
  day = personalise(day, habits.offsetFor(day.date));

  // Tomorrow shows the day's values; today shows the current hour.
  final point = tomorrow ? null : f.hourly.where((p) => _sameHour(p.time.instant, hour)).firstOrNull;
  final now = point?.temp == null ? null : point;
  final condition = now?.condition ?? day.condition;
  final low = '↓${s.temp(day.tempMin, unit: false)}';
  final age = hour.difference(f.generatedAt);
  final made = f.generatedAt.toUtc().add(tunisOffset);
  return {
    'title': tr(lang, tomorrow ? 'tomorrow_in' : 'today_in', {'place': f.place.name(lang)}),
    'mood': day.mascot,
    'weather': condition == 'clear' && now?.isDay == false ? 'clear_night' : condition,
    'weatherText': tr(lang, 'cond_$condition'),
    'temp': s.temp(now?.temp ?? day.tempMax, unit: false),
    'range': now == null ? low : '↑${s.temp(day.tempMax, unit: false)} $low',
    'advice': tr(lang, 'level_${day.outfit!.level}'),
    'wear': [
      for (final g in planFor(day.outfit!, s.presentation, s.style).garments) {'id': g, 'text': tr(lang, 'g_$g')},
    ],
    'take': [
      for (final a in day.accessories)
        if (a.id == 'jacket')
          {'id': a.params['item'], 'text': tr(lang, 'g_${a.params['item']}')}
        else
          {'id': a.id, 'text': tr(lang, 'acc_${a.id}')},
    ],
    'source': sample ? tr(lang, 'sample_banner') : [if (day.official.isNotEmpty) 'INM', 'MET Norway'].join(' · '),
    'updated': age > staleAfter
        ? tr(lang, 'updated_ago_h', {'n': age.inHours})
        : '${made.hour.toString().padLeft(2, '0')}:${made.minute.toString().padLeft(2, '0')}',
  };
}

bool _sameHour(DateTime t, DateTime hour) {
  final d = t.difference(hour);
  return !d.isNegative && d < const Duration(hours: 1);
}
