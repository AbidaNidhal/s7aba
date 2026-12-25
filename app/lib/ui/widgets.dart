import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../l10n/strings.dart';
import '../models/forecast.dart';
import '../outfit/wardrobe.dart';
import '../services/settings.dart';
import 'theme.dart';

Widget svg(String path, double size) =>
    SvgPicture.asset(path, width: size, height: size, placeholderBuilder: (_) => SizedBox(width: size, height: size));

Widget item(String id, double size) => svg('assets/items/$id.svg', size);

Widget weatherIcon(String condition, double size, {bool night = false}) {
  final c = condition == 'clear' && night ? 'clear_night' : condition;
  const known = {'clear', 'clear_night', 'partly_cloudy', 'cloudy', 'fog', 'showers', 'rain', 'thunder', 'snow'};
  return svg('assets/weather/${known.contains(c) ? c : 'unknown'}.svg', size);
}

class Section extends StatelessWidget {
  final String? title;
  final Widget child;
  final EdgeInsets padding;
  const Section({super.key, this.title, required this.child, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: padding,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (title != null) ...[
              Text(title!, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
            ],
            child,
          ]),
        ),
      );
}

/// Mascot and its speech bubble. The first message is the headline.
class MascotGreeting extends StatelessWidget {
  final String mood, greeting, lang;
  final List<Message> messages;
  final Settings settings;
  final List<String> lead; // shown first, e.g. the tomorrow-vs-today line
  const MascotGreeting(
      {super.key,
      required this.mood,
      required this.greeting,
      required this.messages,
      required this.lang,
      required this.settings,
      this.lead = const [],
      this.tomorrow = false});
  final bool tomorrow; // evening mode: use the tomorrow wording when one exists

  String _msg(Message m) {
    final p = Map<String, Object?>.from(m.params);
    if (p['item'] is String) p['item'] = tr(lang, 'g_${p['item']}').toLowerCase();
    final key = tomorrow && hasKey('msgT_${m.key}') ? 'msgT_${m.key}' : 'msg_${m.key}';
    return tr(lang, key, p);
  }

  @override
  Widget build(BuildContext context) {
    final lines = [
      if (lead.isNotEmpty) lead.take(2).join(' · '),
      ...messages.where((m) => hasKey('msg_${m.key}')).map(_msg),
    ];
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      svg('assets/mascot/$mood.svg', 112),
      const SizedBox(width: 8),
      Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadiusDirectional.only(
              topStart: Radius.circular(20),
              topEnd: Radius.circular(20),
              bottomEnd: Radius.circular(20),
              bottomStart: Radius.circular(4),
            ),
            boxShadow: [BoxShadow(color: Color(0x22000000), blurRadius: 12, offset: Offset(0, 4))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(greeting, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            for (final (i, l) in lines.take(3).indexed)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(l,
                    style: TextStyle(fontSize: i == 0 ? 15.5 : 14, fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w600, color: i == 0 ? ink : inkSoft)),
              ),
          ]),
        ),
      ),
    ]);
  }
}

class GarmentRow extends StatelessWidget {
  final OutfitPlan plan;
  final String lang;
  final double size;
  const GarmentRow({super.key, required this.plan, required this.lang, this.size = 64});

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final g in plan.garments)
            SizedBox(
              width: size + 18,
              child: Column(children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: const Color(0xFFEFF4FD), borderRadius: BorderRadius.circular(16)),
                  child: item(g, size),
                ),
                const SizedBox(height: 4),
                Text(tr(lang, 'g_$g'),
                    textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ]),
            ),
        ],
      );
}

class OutfitCard extends StatefulWidget {
  final Day day;
  final Settings settings;
  final String lang;
  final bool tomorrow;
  final double offset; // personal correction in °C, 0 = none
  const OutfitCard(
      {super.key, required this.day, required this.settings, required this.lang, required this.tomorrow, this.offset = 0});

  @override
  State<OutfitCard> createState() => _OutfitCardState();
}

class _OutfitCardState extends State<OutfitCard> {
  bool alt = false;

  @override
  Widget build(BuildContext context) {
    final o = widget.day.outfit!;
    final s = widget.settings, lang = widget.lang;
    final main = planFor(o, s.presentation, s.style);
    final other = alternativeFor(o, s.presentation, s.style);
    final shown = alt && other != null ? other : main;
    return Section(
      title: tr(lang, widget.tomorrow ? 'your_outfit_tomorrow' : 'your_outfit'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr(lang, 'level_${o.level}'),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: inkSoft)),
        if (widget.offset != 0)
          Text(offsetLine(lang, 'adjusted', widget.offset, s), style: const TextStyle(fontSize: 13, color: inkSoft)),
        const SizedBox(height: 12),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: GarmentRow(key: ValueKey(shown.garments.join()), plan: shown, lang: lang),
        ),
        for (final m in o.modifiers)
          if (hasKey('mod_$m'))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                const Icon(Icons.info_outline, size: 16, color: inkSoft),
                const SizedBox(width: 6),
                Expanded(child: Text(tr(lang, 'mod_$m'), style: const TextStyle(fontSize: 13, color: inkSoft))),
              ]),
            ),
        if (o.fabrics.isNotEmpty) ...[
          const SizedBox(height: 12),
          FabricChips(fabrics: o.fabrics, lang: lang),
        ],
        if (widget.tomorrow && widget.day.vsPrevious != null) ...[
          const SizedBox(height: 12),
          VsTodayRow(vs: widget.day.vsPrevious, lang: lang, settings: s),
        ],
        if (o.carry != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: warnBg, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              item(o.carry!.item, 40),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${tr(lang, 'carry_note', {'item': tr(lang, 'g_${o.carry!.item}').toLowerCase()})}'
                  ' (${o.carry!.when.map((w) => tr(lang, 'periods_$w').toLowerCase()).join(', ')})',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: warnInk),
                ),
              ),
            ]),
          ),
        ],
        if (other != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: () => setState(() => alt = !alt),
              icon: const Icon(Icons.swap_horiz),
              label: Text(alt ? tr(lang, 'style_${s.style}') : '${tr(lang, 'alternative')}: ${tr(lang, 'style_${s.style == 'casual' ? 'smart' : 'casual'}')}'),
            ),
          ),
        ],
      ]),
    );
  }
}

/// "Dressed for 2° colder than usual", in the user's unit.
String offsetLine(String lang, String key, double offset, Settings s) => tr(lang, '${key}_${offset < 0 ? 'colder' : 'warmer'}',
    {'n': '\u2066${(offset.abs() * (s.fahrenheit ? 1.8 : 1)).round()}°\u2069'});

class ForgetGrid extends StatelessWidget {
  final Day day;
  final String lang;
  final Settings settings;
  final bool tomorrow;
  final Set<String> packed;
  final void Function(Accessory item, bool packed)? onToggle; // null = plain list, no ticking
  const ForgetGrid(
      {super.key,
      required this.day,
      required this.lang,
      required this.settings,
      this.tomorrow = false,
      this.packed = const {},
      this.onToggle});

  String _reason(Accessory a) {
    final p = <String, Object?>{
      'uv': a.params['uv'] is num ? (a.params['uv'] as num).round() : '',
      'feels': settings.temp((a.params['feels'] as num?)?.toDouble()),
    };
    return tr(lang, 'why_${a.reason}', p);
  }

  @override
  Widget build(BuildContext context) {
    final items = day.accessories;
    final left = items.where((a) => !packed.contains(a.id)).length;
    return Section(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(tr(lang, 'dont_forget'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          if (onToggle != null && items.isNotEmpty) ...[
            Text(left == 0 ? tr(lang, 'bag_ready') : tr(lang, 'bag_left', {'n': left, 'total': items.length}),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: left == 0 ? doneInk : inkSoft)),
            const SizedBox(width: 8),
            _BagRing(value: (items.length - left) / items.length),
          ],
        ]),
        const SizedBox(height: 12),
        if (items.isEmpty)
          Text(tr(lang, tomorrow ? 'nothing_extra_tomorrow' : 'nothing_extra'), style: const TextStyle(color: inkSoft))
        else
          LayoutBuilder(
            // Two columns on a phone, more on a tablet.
            builder: (_, box) {
              final columns = (box.maxWidth / 170).floor().clamp(2, 4);
              final width = ((box.maxWidth - 10 * (columns - 1)) / columns).floorToDouble();
              return Wrap(spacing: 10, runSpacing: 10, children: [for (final a in items) _tile(a, width)]);
            },
          ),
      ]),
    );
  }

  Widget _tile(Accessory a, double width) {
    final done = onToggle != null && packed.contains(a.id);
    final tile = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: width,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: done ? doneBg : const Color(0xFFF6F8FC), borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Stack(clipBehavior: Clip.none, children: [
          item(a.id == 'jacket' ? (a.params['item'] as String? ?? 'jacket') : a.id, 40),
          if (done)
            const PositionedDirectional(
              end: -4,
              bottom: -4,
              child: DecoratedBox(
                decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: Icon(Icons.check_circle, size: 20, color: doneInk),
              ),
            ),
        ]),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.id == 'jacket' ? tr(lang, 'g_${a.params['item']}') : tr(lang, 'acc_${a.id}'),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            Text(_reason(a), style: const TextStyle(fontSize: 11.5, color: inkSoft)),
          ]),
        ),
      ]),
    );
    if (onToggle == null) return tile;
    return Semantics(
      button: true,
      checked: done,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onToggle!(a, !done), child: tile),
    );
  }
}

class _BagRing extends StatelessWidget {
  final double value;
  const _BagRing({required this.value});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: value),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 350),
        curve: Curves.easeOut,
        builder: (_, v, _) => SizedBox.square(
          dimension: 28,
          child: Stack(alignment: Alignment.center, children: [
            CircularProgressIndicator(value: v, strokeWidth: 4, color: doneInk, backgroundColor: const Color(0xFFE3E9F3)),
            if (value == 1) const Icon(Icons.check, size: 16, color: doneInk),
          ]),
        ),
      );
}

class HourlyStrip extends StatelessWidget {
  final List<HourPoint> hours;
  final Settings settings;
  final String lang;
  const HourlyStrip({super.key, required this.hours, required this.settings, required this.lang});

  @override
  Widget build(BuildContext context) => Section(
        title: tr(lang, 'through_the_day'),
        padding: const EdgeInsets.fromLTRB(16, 16, 0, 12),
        child: SizedBox(
          height: 128,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: hours.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (_, i) {
              final h = hours[i];
              final p = h.precipProb;
              return Container(
                width: 66,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                    color: i == 0 ? const Color(0xFFE3EDFF) : const Color(0xFFF6F8FC), borderRadius: BorderRadius.circular(16)),
                child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(i == 0 ? tr(lang, 'now') : h.time.hhmm,
                      maxLines: 1, overflow: TextOverflow.fade, softWrap: false,
                      style: TextStyle(fontSize: i == 0 ? 10.5 : 12, fontWeight: FontWeight.w700)),
                  weatherIcon(h.condition, 32, night: h.isDay == false),
                  Text(settings.temp(h.temp, unit: false), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  Text(p != null && p >= 20 ? '${p.round()}%' : ((h.precipMm ?? 0) >= 0.2 ? '${h.precipMm!.toStringAsFixed(1)}mm' : ' '),
                      style: const TextStyle(fontSize: 11, color: Color(0xFF2F6FE0), fontWeight: FontWeight.w700)),
                ]),
              );
            },
          ),
        ),
      );
}

String ago(String lang, Duration d) {
  if (d.inMinutes < 60) return tr(lang, 'updated_ago_min', {'n': d.inMinutes.clamp(0, 59)});
  if (d.inHours < 48) return tr(lang, 'updated_ago_h', {'n': d.inHours});
  return tr(lang, 'updated_ago_d', {'n': d.inDays});
}

class FreshnessBanner extends StatelessWidget {
  final Duration age;
  final bool offline;
  final String lang;
  const FreshnessBanner({super.key, required this.age, required this.offline, required this.lang});

  @override
  Widget build(BuildContext context) {
    final msgs = [
      if (offline) tr(lang, 'offline_cached'),
      if (age > veryOldAfter) tr(lang, 'very_old_warning') else if (age > staleAfter) tr(lang, 'stale_warning'),
    ];
    if (msgs.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: warnBg, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        const Icon(Icons.schedule, color: warnInk),
        const SizedBox(width: 10),
        Expanded(child: Text(msgs.join(' '), style: const TextStyle(color: warnInk, fontWeight: FontWeight.w700))),
      ]),
    );
  }
}

Future<void> openUrl(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// Source credit, INM point, freshness and confidence. INM is credited on
/// every screen that shows its data, as agreed with INM.
class SourceFooter extends StatelessWidget {
  final LocationForecast f;
  final Day? day;
  final String lang;
  final String warningsUrl;
  const SourceFooter({super.key, required this.f, required this.day, required this.lang, required this.warningsUrl});

  @override
  Widget build(BuildContext context) {
    const small = TextStyle(fontSize: 12.5, color: inkSoft);
    final conf = day?.confidence ?? 'none';
    final notes = (day?.confidenceNotes ?? const [])
        .where((n) => !{'precipitation_probability_missing', 'uv_clear_sky_bound'}.contains(n) || conf != 'high')
        .map((n) => tr(lang, 'note_$n'))
        .where((t) => !t.startsWith('note_'))
        .toList();
    final dayHasOfficial = day?.official.isNotEmpty == true;
    return Section(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(conf == 'high' ? Icons.verified : (conf == 'none' ? Icons.help_outline : Icons.info_outline),
              size: 18, color: conf == 'high' ? const Color(0xFF2E9E5B) : warnInk),
          const SizedBox(width: 6),
          Text(tr(lang, 'confidence_$conf'), style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
        for (final n in notes) Padding(padding: const EdgeInsets.only(top: 2), child: Text('• $n', style: small)),
        const SizedBox(height: 10),
        if (dayHasOfficial && f.officialPlace != null) ...[
          Text(tr(lang, 'official_inm'), style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(
              '${tr(lang, 'inm_point', {'place': f.officialPlace!.names[lang] ?? f.officialPlace!.names['fr'] ?? f.officialPlace!.code})}'
              '${f.officialUpdatedAt != null ? ' · ${tr(lang, 'inm_updated', {'time': f.officialUpdatedAt!.length >= 16 ? f.officialUpdatedAt!.substring(11, 16) : f.officialUpdatedAt})}' : ''}',
              style: small),
        ] else if (f.officialPlace == null)
          Text(tr(lang, 'no_official_here'), style: small),
        const SizedBox(height: 6),
        Text(tr(lang, 'app_advice_note'), style: small),
        const SizedBox(height: 6),
        Text(tr(lang, 'updated_at', {'time': ago(lang, clock().difference(f.generatedAt))}), style: small),
        const SizedBox(height: 4),
        Wrap(spacing: 4, runSpacing: 0, crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (final s in f.sources)
            TextButton(
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6), minimumSize: const Size(0, 32)),
              onPressed: s.url.isEmpty ? null : () => openUrl(s.url),
              child: Text(s.id == 'inm' ? tr(lang, 'source_inm') : s.name, style: const TextStyle(fontSize: 12.5)),
            ),
          TextButton.icon(
            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6), minimumSize: const Size(0, 32)),
            onPressed: () => openUrl(warningsUrl),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: Text(tr(lang, 'inm_bulletins'), style: const TextStyle(fontSize: 12.5)),
          ),
        ]),
      ]),
    );
  }
}

// ------------------------------------------------------------- activities

const activityIcons = <String, IconData>{
  'dry_laundry': Icons.local_laundry_service_outlined,
  'wash_car': Icons.local_car_wash_outlined,
  'walk': Icons.directions_walk,
  'beach': Icons.beach_access_outlined,
  'bicycle': Icons.directions_bike,
  'ventilate': Icons.air,
  'eat_outdoors': Icons.restaurant_outlined,
  'picnic': Icons.park_outlined,
  'outdoor_work': Icons.yard_outlined,
};

({Color fg, Color bg, IconData icon}) verdictStyle(String v) => switch (v) {
      'favorable' => (fg: const Color(0xFF1E7B47), bg: const Color(0xFFE2F5EA), icon: Icons.check_circle),
      'uncertain' => (fg: const Color(0xFF8A5A00), bg: const Color(0xFFFFF1D6), icon: Icons.help),
      'unfavorable' => (fg: const Color(0xFFB3261E), bg: const Color(0xFFFDE3E1), icon: Icons.cancel),
      'postpone' => (fg: const Color(0xFF2F5FB3), bg: const Color(0xFFE3EDFF), icon: Icons.event_repeat),
      _ => (fg: const Color(0xFF6B7280), bg: const Color(0xFFEEF0F4), icon: Icons.remove_circle_outline),
    };

class ActivitiesCard extends StatelessWidget {
  final Day day;
  final String lang;
  final bool tomorrow;
  const ActivitiesCard({super.key, required this.day, required this.lang, this.tomorrow = false});

  @override
  Widget build(BuildContext context) {
    if (day.activities.isEmpty) return const SizedBox.shrink();
    return Section(
      title: tr(lang, tomorrow ? 'good_day_to_tomorrow' : 'good_day_to'),
      child: Column(children: [
        for (final (i, a) in day.activities.indexed) ...[
          if (i > 0) const Divider(height: 1, color: Color(0xFFE8ECF3)),
          _ActivityRow(a: a, lang: lang),
        ],
      ]),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  final Activity a;
  final String lang;
  const _ActivityRow({required this.a, required this.lang});

  @override
  Widget build(BuildContext context) {
    final st = verdictStyle(a.verdict);
    final reason = hasKey('ar_${a.reason}') ? tr(lang, 'ar_${a.reason}') : '';
    final when = a.when != null && a.verdict != 'unknown' && hasKey('when_${a.when}') ? tr(lang, 'when_${a.when}') : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: const Color(0xFFEFF4FD), borderRadius: BorderRadius.circular(12)),
          child: Icon(activityIcons[a.id] ?? Icons.event, color: const Color(0xFF2F6FE0), size: 22),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr(lang, 'act_${a.id}'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
            Text(when == null ? reason : '$reason · $when', style: const TextStyle(fontSize: 12.5, color: inkSoft)),
          ]),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: st.bg, borderRadius: BorderRadius.circular(20)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(st.icon, size: 15, color: st.fg),
            const SizedBox(width: 4),
            Text(tr(lang, 'verdict_${a.verdict}'), style: TextStyle(color: st.fg, fontWeight: FontWeight.w800, fontSize: 12)),
          ]),
        ),
      ]),
    );
  }
}

/// Compact verdict dots for the 7-day list.
class ActivityDots extends StatelessWidget {
  final Day day;
  final String lang;
  const ActivityDots({super.key, required this.day, required this.lang});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 6, runSpacing: 4, children: [
        for (final a in day.activities)
          Tooltip(
            message: '${tr(lang, 'act_${a.id}')}: ${tr(lang, 'verdict_${a.verdict}')}',
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: verdictStyle(a.verdict).bg, borderRadius: BorderRadius.circular(8)),
              child: Icon(activityIcons[a.id] ?? Icons.event, size: 16, color: verdictStyle(a.verdict).fg),
            ),
          ),
      ]);
}

// ---------------------------------------------------------------- fabrics

class FabricChips extends StatelessWidget {
  final List<Fabric> fabrics;
  final String lang;
  const FabricChips({super.key, required this.fabrics, required this.lang});

  @override
  Widget build(BuildContext context) {
    if (fabrics.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr(lang, 'fabrics_title'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final f in fabrics)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: f.use == 'avoid' ? const Color(0xFFFDE3E1) : const Color(0xFFEFF4FD),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(
                f.use == 'avoid' ? '${tr(lang, 'fabric_avoid')}: ${tr(lang, 'fab_${f.id}')}' : tr(lang, 'fab_${f.id}'),
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: f.use == 'avoid' ? const Color(0xFFB3261E) : ink),
              ),
              Text(tr(lang, 'fabr_${f.reason}'), style: const TextStyle(fontSize: 11.5, color: inkSoft)),
            ]),
          ),
      ]),
    ]);
  }
}

// ------------------------------------------------------- tomorrow vs today

/// Comparison sentences ("3° warmer than today"), delta in the user's unit.
List<String> compareLines(VsPrevious? v, String lang, Settings s) {
  if (v == null) return const [];
  return [
    for (final m in v.messages)
      if (hasKey('cmp_${m.key}'))
        tr(lang, 'cmp_${m.key}', {
          'delta': m.params['delta'] is num
              ? ((m.params['delta'] as num) * (s.fahrenheit ? 1.8 : 1)).round()
              : '',
        }),
  ];
}

class VsTodayRow extends StatelessWidget {
  final VsPrevious? vs;
  final String lang;
  final Settings settings;
  const VsTodayRow({super.key, required this.vs, required this.lang, required this.settings});

  IconData _icon(String key) => switch (key) {
        'warmer' || 'much_warmer' => Icons.arrow_upward,
        'colder' || 'much_colder' => Icons.arrow_downward,
        'similar_temp' => Icons.drag_handle,
        'rain_starts' || 'rain_continues' => Icons.umbrella,
        'rain_stops' => Icons.wb_sunny_outlined,
        'windier' || 'calmer' => Icons.air,
        'cloudier' => Icons.cloud_outlined,
        'sunnier' => Icons.wb_sunny_outlined,
        _ => Icons.checkroom,
      };

  @override
  Widget build(BuildContext context) {
    final v = vs;
    if (v == null || v.messages.isEmpty) return const SizedBox.shrink();
    final lines = compareLines(v, lang, settings);
    final keys = v.messages.where((m) => hasKey('cmp_${m.key}')).map((m) => m.key).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr(lang, 'vs_today'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (i, l) in lines.indexed)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: const Color(0xFFEFF4FD), borderRadius: BorderRadius.circular(12)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(_icon(keys[i]), size: 16, color: const Color(0xFF2F6FE0)),
              const SizedBox(width: 6),
              Flexible(child: Text(l, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
            ]),
          ),
      ]),
    ]);
  }
}

/// "+3°" / "−2°" / "=" badge for the 7-day list.
class DeltaBadge extends StatelessWidget {
  final VsPrevious? vs;
  final Settings settings;
  const DeltaBadge({super.key, required this.vs, required this.settings});

  @override
  Widget build(BuildContext context) {
    final d = vs?.tempDelta;
    if (d == null) return const SizedBox.shrink();
    final v = (d * (settings.fahrenheit ? 1.8 : 1)).round();
    final similar = vs!.tempTrend == 'similar';
    final color = similar ? inkSoft : (d > 0 ? const Color(0xFFD9480F) : const Color(0xFF2F6FE0));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(8)),
      child: Text(similar ? '≈' : '\u2066${v > 0 ? '+' : '−'}${v.abs()}°\u2069',
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: color)),
    );
  }
}
