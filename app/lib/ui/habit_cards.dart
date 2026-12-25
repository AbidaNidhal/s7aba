import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../config.dart';
import '../habits/feedback.dart';
import '../habits/habit_store.dart';
import '../l10n/strings.dart';
import '../services/settings.dart';
import 'theme.dart';
import 'widgets.dart';

/// The comfort question appears from this hour: most of the day is over.
const comfortFromHour = 18;

String _nextDate(String date) => tunisDate(DateTime.parse('${date}T00:00:00Z').add(const Duration(days: 1)));

/// "How was today's outfit?" The answer moves the advice from tomorrow on.
class ComfortCard extends StatelessWidget {
  final AppState app;
  final String date, lang;
  const ComfortCard({super.key, required this.app, required this.date, required this.lang});

  static const _icons = {Comfort.cold: Icons.ac_unit, Comfort.right: Icons.thumb_up_outlined, Comfort.warm: Icons.wb_sunny_outlined};

  void _answer(Comfort c) {
    app.habits.setAnswer(date, c);
    app.feedback.play(Cue.answer);
  }

  @override
  Widget build(BuildContext context) {
    final given = app.habits.answer(date);
    final offset = app.habits.offsetFor(_nextDate(date));
    return Section(
      title: tr(lang, 'comfort_question'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final MapEntry(key: c, value: icon) in _icons.entries)
            ChoiceChip(
              avatar: Icon(icon, size: 18, color: ink),
              showCheckmark: false,
              label: Text(tr(lang, 'comfort_${c.name}')),
              selected: given == c,
              onSelected: (_) => _answer(c),
            ),
        ]),
        const SizedBox(height: 8),
        if (given != null)
          Text(
            offset == 0 ? tr(lang, 'comfort_same') : offsetLine(lang, 'comfort_next', offset, app.settings),
            style: const TextStyle(fontSize: 13, color: inkSoft, fontWeight: FontWeight.w600),
          )
        else
          Wrap(spacing: 4, children: [
            TextButton(onPressed: () => _answer(Comfort.other), child: Text(tr(lang, 'comfort_other'))),
            TextButton(
              onPressed: () => app.settings.update((s) => s.comfortQuestion = false),
              child: Text(tr(lang, 'dont_ask')),
            ),
          ]),
      ]),
    );
  }
}

/// One tip, shown while the bag is complete.
class TipCard extends StatelessWidget {
  final String tip, lang;
  const TipCard({super.key, required this.tip, required this.lang});

  @override
  Widget build(BuildContext context) => Section(
        child: Row(children: [
          const Icon(Icons.lightbulb_outline, color: accent, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr(lang, 'tip_title'), style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(tr(lang, 'tip_$tip'), style: const TextStyle(fontSize: 14, height: 1.35)),
            ]),
          ),
        ]),
      );
}

/// Offers the reminder once. Either answer removes the card for good.
class ReminderOffer extends StatelessWidget {
  final AppState app;
  final String lang;
  const ReminderOffer({super.key, required this.app, required this.lang});

  @override
  Widget build(BuildContext context) => Section(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr(lang, 'offer_text', {'time': hhmm(app.settings.reminderMinutes)}),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            FilledButton(onPressed: () => _accept(context), child: Text(tr(lang, 'offer_yes'))),
            TextButton(
              onPressed: () => app.settings.update((s) => s.reminderOffered = true),
              child: Text(tr(lang, 'offer_no')),
            ),
          ]),
        ]),
      );

  Future<void> _accept(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await app.setReminder(true);
    await app.settings.update((s) => s.reminderOffered = true);
    messenger.showSnackBar(SnackBar(content: Text(tr(lang, ok ? 'offer_done' : 'reminder_refused'))));
  }
}

/// Left-to-right isolate keeps "07:00" intact inside Arabic text.
String hhmm(int minutes) =>
    '\u2066${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}\u2069';

// ---------------------------------------------------------------- settings

/// Switches for every habit feature, the reminder and the answer history.
class HabitSettings extends StatelessWidget {
  final AppState app;
  final String lang;
  const HabitSettings({super.key, required this.app, required this.lang});

  @override
  Widget build(BuildContext context) {
    final s = app.settings;
    Widget toggle(String key, bool value, void Function(Settings s, bool v) set) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr(lang, key), style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: hasKey('${key}_note') ? Text(tr(lang, '${key}_note'), style: const TextStyle(fontSize: 12.5)) : null,
          value: value,
          onChanged: (v) => s.update((x) => set(x, v)),
        );
    return Column(children: [
      if (app.reminders.supported) ...[
        Section(title: tr(lang, 'reminder'), child: _reminder(context)),
        const SizedBox(height: 12),
      ],
      Section(
        title: tr(lang, 'daily_help'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          toggle('set_bag', s.bagCheck, (x, v) => x.bagCheck = v),
          if (s.bagCheck) toggle('set_tips', s.tips, (x, v) => x.tips = v),
          toggle('set_comfort', s.comfortQuestion, (x, v) => x.comfortQuestion = v),
          toggle('set_sounds', s.sounds, (x, v) => x.sounds = v),
          toggle('set_vibration', s.vibration, (x, v) => x.vibration = v),
          if (app.habits.answers.isNotEmpty) ...[
            const Divider(),
            _answers(context),
          ],
        ]),
      ),
    ]);
  }

  Widget _reminder(BuildContext context) {
    final s = app.settings;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(tr(lang, 'reminder_switch'), style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(tr(lang, 'reminder_note'), style: const TextStyle(fontSize: 12.5)),
        value: s.reminder,
        onChanged: (v) async {
          final messenger = ScaffoldMessenger.of(context);
          if (!await app.setReminder(v)) {
            messenger.showSnackBar(SnackBar(content: Text(tr(lang, 'reminder_refused'))));
          }
        },
      ),
      if (s.reminder) ...[
        const SizedBox(height: 4),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final MapEntry(key: anchor, value: minutes) in Settings.reminderAnchors.entries)
            ChoiceChip(
              label: Text(tr(lang, 'anchor_$anchor')),
              selected: s.reminderAnchor == anchor,
              onSelected: (_) => s.update((x) {
                x.reminderAnchor = anchor;
                x.reminderMinutes = minutes;
              }),
            ),
        ]),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule),
          title: Text(hhmm(s.reminderMinutes), style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(tr(lang, 'reminder_time_note'), style: const TextStyle(fontSize: 12.5)),
          trailing: const Icon(Icons.edit_outlined, size: 20),
          onTap: () async {
            final t = await showTimePicker(
              context: context,
              initialTime: TimeOfDay(hour: s.reminderMinutes ~/ 60, minute: s.reminderMinutes % 60),
              builder: (context, child) =>
                  MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
            );
            if (t != null) await s.update((x) => x.reminderMinutes = t.hour * 60 + t.minute);
          },
        ),
      ],
    ]);
  }

  Widget _answers(BuildContext context) {
    final answers = app.habits.answers;
    final offset = app.habits.offsetFor(_nextDate(tunisDate(tunisNow())));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr(lang, 'answers_title'), style: const TextStyle(fontWeight: FontWeight.w800)),
      Text(offset == 0 ? tr(lang, 'adjusted_none') : offsetLine(lang, 'adjusted', offset, app.settings),
          style: const TextStyle(fontSize: 13, color: inkSoft)),
      const SizedBox(height: 8),
      for (final MapEntry(key: date, value: c) in answers.take(7))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            SizedBox(width: 72, child: Text('${int.parse(date.substring(8))}/${int.parse(date.substring(5, 7))}')),
            Expanded(child: Text(tr(lang, 'comfort_${c.name}'))),
          ]),
        ),
      Wrap(spacing: 4, children: [
        TextButton.icon(
          icon: const Icon(Icons.copy, size: 18),
          label: Text(tr(lang, 'answers_copy')),
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            await Clipboard.setData(ClipboardData(text: app.habits.exportCsv()));
            messenger.showSnackBar(SnackBar(content: Text(tr(lang, 'answers_copied'))));
          },
        ),
        TextButton.icon(
          icon: const Icon(Icons.delete_outline, size: 18),
          label: Text(tr(lang, 'answers_delete')),
          onPressed: () => _confirmDelete(context),
        ),
      ]),
    ]);
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(lang, 'answers_delete')),
        content: Text(tr(lang, 'answers_delete_text')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr(lang, 'cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr(lang, 'delete'))),
        ],
      ),
    );
    if (yes == true) await app.habits.deleteAnswers();
  }
}
