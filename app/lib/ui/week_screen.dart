import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../config.dart';
import '../l10n/strings.dart';
import '../models/forecast.dart';
import '../outfit/wardrobe.dart';
import 'theme.dart';
import 'widgets.dart';

const _weekdays = {
  'en': ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
  'fr': ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'],
  'ar': ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'],
};

String dayLabel(String lang, String date) {
  final today = tunisDate(tunisNow());
  final tomorrow = tunisDate(tunisNow().add(const Duration(days: 1)));
  if (date == today) return tr(lang, 'today');
  if (date == tomorrow) return tr(lang, 'tomorrow');
  final d = DateTime.parse(date);
  return '${_weekdays[lang]![d.weekday - 1]} ${d.day}/${d.month}';
}

class WeekScreen extends StatelessWidget {
  final AppState app;
  final String lang;
  const WeekScreen({super.key, required this.app, required this.lang});

  @override
  Widget build(BuildContext context) {
    final f = app.forecast!;
    final today = tunisDate(tunisNow());
    final days = f.days.where((d) => d.date.compareTo(today) >= 0).take(7).toList();
    return Scaffold(
      appBar: AppBar(title: Text('${tr(lang, 'week_title')} · ${f.place.name(lang)}')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: days.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          if (i == days.length) {
            return Text(tr(lang, 'app_advice_note'), style: const TextStyle(fontSize: 12.5, color: inkSoft));
          }
          return _DayTile(day: app.personal(days[i]), app: app, lang: lang);
        },
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  final Day day;
  final AppState app;
  final String lang;
  const _DayTile({required this.day, required this.app, required this.lang});

  @override
  Widget build(BuildContext context) {
    final s = app.settings;
    final o = day.outfit;
    final plan = o == null ? null : planFor(o, s.presentation, s.style);
    final official = day.official.isNotEmpty;
    return Section(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          weatherIcon(day.condition, 44),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(dayLabel(lang, day.date), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text(official ? day.official.first.labelIn(lang) : tr(lang, 'cond_${day.condition}'),
                  style: const TextStyle(fontSize: 13, color: inkSoft, fontWeight: FontWeight.w600)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${s.temp(day.tempMax, unit: false)} / ${s.temp(day.tempMin, unit: false)}',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            if (day.vsPrevious?.tempDelta != null) ...[
              const SizedBox(height: 4),
              DeltaBadge(vs: day.vsPrevious, settings: s),
            ],
          ]),
        ]),
        if (!day.available || plan == null)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr(lang, 'no_data'), style: const TextStyle(color: inkSoft)))
        else ...[
          const SizedBox(height: 10),
          Row(children: [
            for (final g in plan.garments) Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: item(g, 36)),
            if (day.accessories.isNotEmpty) Container(width: 1, height: 30, color: const Color(0xFFDDE3EE), margin: const EdgeInsets.symmetric(horizontal: 6)),
            for (final a in day.accessories.where((a) => a.id != 'jacket').take(3))
              Padding(padding: const EdgeInsetsDirectional.only(end: 4), child: item(a.id, 30)),
          ]),
          const SizedBox(height: 6),
          Text(tr(lang, 'level_${o!.level}'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: inkSoft)),
          if (day.activities.isNotEmpty) ...[
            const SizedBox(height: 8),
            ActivityDots(day: day, lang: lang),
          ],
        ],
        const SizedBox(height: 4),
        Row(children: [
          if (official)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: const Color(0xFFE3EDFF), borderRadius: BorderRadius.circular(8)),
              child: Text(tr(lang, 'source_inm'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF2F6FE0))),
            ),
          if (official) const SizedBox(width: 6),
          if (day.confidence != 'high')
            Text(tr(lang, 'confidence_${day.confidence}'), style: const TextStyle(fontSize: 11.5, color: warnInk, fontWeight: FontWeight.w700)),
        ]),
      ]),
    );
  }
}
