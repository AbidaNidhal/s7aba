import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../l10n/strings.dart';
import '../services/settings.dart';
import 'habit_cards.dart';
import 'place_picker.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsScreen extends StatelessWidget {
  final AppState app;
  final String lang;
  const SettingsScreen({super.key, required this.app, required this.lang});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([app, app.settings, app.habits]),
      builder: (context, _) {
        final s = app.settings;
        final l = s.language ?? lang;
        Widget chips<T>(List<T> values, T current, String Function(T) label, void Function(T) set) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in values)
                  ChoiceChip(label: Text(label(v)), selected: v == current, onSelected: (_) => s.update((x) => set(v))),
              ],
            );
        return Scaffold(
          appBar: AppBar(title: Text(tr(l, 'settings'))),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            Section(
              title: tr(l, 'choose_place'),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(s.useGps ? Icons.my_location : Icons.place),
                title: Text(app.forecast?.place.name(l) ?? app.placeId, style: const TextStyle(fontWeight: FontWeight.w800)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showPlacePicker(context, app, l),
              ),
            ),
            const SizedBox(height: 12),
            Section(
              title: tr(l, 'language'),
              child: chips<String?>([null, 'ar', 'fr', 'en'], s.language,
                  (v) => v == null ? tr(l, 'lang_system') : const {'ar': 'العربية', 'fr': 'Français', 'en': 'English'}[v]!,
                  (v) => s.language = v),
            ),
            const SizedBox(height: 12),
            Section(
              title: tr(l, 'presentation'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr(l, 'personal_note'), style: const TextStyle(fontSize: 12.5, color: inkSoft)),
                const SizedBox(height: 10),
                chips(Settings.presentations, s.presentation, (v) => tr(l, 'pres_$v'), (v) => s.presentation = v),
                const SizedBox(height: 16),
                Text(tr(l, 'style'), style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                chips(Settings.styles, s.style, (v) => tr(l, 'style_$v'), (v) => s.style = v),
              ]),
            ),
            const SizedBox(height: 12),
            HomeWidgetSettings(app: app, lang: l),
            HabitSettings(app: app, lang: l),
            const SizedBox(height: 12),
            Section(
              title: tr(l, 'units'),
              child: chips([false, true], s.fahrenheit, (v) => v ? '°F' : '°C', (v) => s.fahrenheit = v),
            ),
            const SizedBox(height: 12),
            Section(
              title: tr(l, 'how_it_works'),
              child: Text(tr(l, 'how_it_works_text'), style: const TextStyle(fontSize: 13.5, height: 1.4)),
            ),
            const SizedBox(height: 12),
            Section(
              title: tr(l, 'about_sources'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final a in app.index?.attribution ?? const [])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text([(l == 'ar' && a.textAr != null) ? a.textAr! : a.text, if (a.license.isNotEmpty) a.license].join('\n')),
                    trailing: a.url.isEmpty ? null : const Icon(Icons.open_in_new, size: 18),
                    onTap: a.url.isEmpty ? null : () => openUrl(a.url),
                  ),
                const SizedBox(height: 6),
                Text(tr(l, 'app_advice_note'), style: const TextStyle(fontSize: 12.5, color: inkSoft)),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

/// Offers the home screen widget, only where the launcher accepts the request.
class HomeWidgetSettings extends StatefulWidget {
  final AppState app;
  final String lang;
  const HomeWidgetSettings({super.key, required this.app, required this.lang});

  @override
  State<HomeWidgetSettings> createState() => _HomeWidgetSettingsState();
}

class _HomeWidgetSettingsState extends State<HomeWidgetSettings> {
  late final Future<bool> _canPin = widget.app.homeWidget.canPin().catchError((_) => false);

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _canPin,
        builder: (context, can) => can.data != true
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Section(
                  title: tr(widget.lang, 'widget_title'),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr(widget.lang, 'widget_note'), style: const TextStyle(fontSize: 12.5, color: inkSoft)),
                    const SizedBox(height: 10),
                    FilledButton.tonalIcon(
                      onPressed: widget.app.homeWidget.pin,
                      icon: const Icon(Icons.add_to_home_screen),
                      label: Text(tr(widget.lang, 'widget_add')),
                    ),
                  ]),
                ),
              ),
      );
}
