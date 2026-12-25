import '../config.dart';
import '../l10n/strings.dart';
import '../models/forecast.dart';
import '../outfit/personal.dart';
import '../services/settings.dart';
import 'habit_store.dart';

class ReminderNote {
  final DateTime at; // UTC
  final String title, body;
  const ReminderNote(this.at, this.title, this.body);
}

const reminderDaysAhead = 7;

/// The next reminders, one a day. A reminder names the outfit only if the
/// forecast is still recent at that moment. Otherwise the text only invites
/// the user to look, so it never states old weather.
List<ReminderNote> planReminders({
  required LocationForecast? forecast,
  required Settings settings,
  required HabitStore habits,
  required String lang,
  required DateTime now,
}) {
  final today = now.toUtc().add(tunisOffset);
  final midnight = DateTime.utc(today.year, today.month, today.day);
  final notes = <ReminderNote>[];
  for (var i = 0; notes.length < reminderDaysAhead; i++) {
    final local = midnight.add(Duration(days: i, minutes: settings.reminderMinutes));
    final at = local.subtract(tunisOffset);
    if (!at.isAfter(now.toUtc())) continue;
    // Same rule as the home screen: in the evening the question is tomorrow.
    final tomorrow = local.hour >= eveningHour;
    final date = tunisDate(tomorrow ? local.add(const Duration(days: 1)) : local);
    notes.add(_note(at, date, tomorrow, forecast, settings, habits, lang));
  }
  return notes;
}

ReminderNote _note(DateTime at, String date, bool tomorrow, LocationForecast? f, Settings s, HabitStore habits, String lang) {
  final published = f?.dayFor(date);
  final recent = f != null && at.difference(f.generatedAt) <= veryOldAfter;
  if (!recent || published == null || !published.available || published.outfit == null) {
    return ReminderNote(at, tr(lang, tomorrow ? 'rem_title_tomorrow' : 'rem_title_today'), tr(lang, 'rem_open'));
  }
  final day = personalise(published, habits.offsetFor(date));
  final place = f.place.name(lang);
  final title = '${tr(lang, tomorrow ? 'tomorrow_in' : 'today_in', {'place': place})}: '
      '${s.temp(day.tempMax)} / ${s.temp(day.tempMin)}';
  final items = [
    for (final a in day.accessories) a.id == 'jacket' ? tr(lang, 'g_${a.params['item']}') : tr(lang, 'acc_${a.id}'),
  ];
  final sources = [
    if (day.official.isNotEmpty) tr(lang, 'source_inm'),
    'MET Norway',
  ];
  return ReminderNote(
    at,
    title,
    [
      '${tr(lang, 'level_${day.outfit!.level}')}.',
      if (items.isNotEmpty) '${tr(lang, 'rem_take', {'items': items.join(lang == 'ar' ? '، ' : ', ')})}.',
      sources.join(' · '),
    ].join(' '),
  );
}
