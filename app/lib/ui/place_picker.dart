import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../l10n/strings.dart';
import '../models/forecast.dart';
import 'theme.dart';

String _fold(String s) {
  const map = {'é': 'e', 'è': 'e', 'ê': 'e', 'à': 'a', 'â': 'a', 'î': 'i', 'ï': 'i', 'ô': 'o', 'û': 'u', 'ç': 'c'};
  return s.toLowerCase().split('').map((c) => map[c] ?? c).join();
}

/// Places matching a query in any of the three languages.
List<Place> searchPlaces(List<Place> all, String q) {
  final k = _fold(q.trim());
  final list = k.isEmpty ? [...all] : all.where((p) => p.names.values.any((n) => _fold(n).contains(k)) || p.id.contains(k)).toList();
  list.sort((a, b) => a.name('fr').compareTo(b.name('fr')));
  return list;
}

Future<void> showPlacePicker(BuildContext context, AppState app, String lang) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PlacePicker(app: app, lang: lang),
    );

class _PlacePicker extends StatefulWidget {
  final AppState app;
  final String lang;
  const _PlacePicker({required this.app, required this.lang});
  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  String q = '';
  bool locating = false;

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang, app = widget.app;
    final places = searchPlaces(app.index?.places ?? const [], q);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .8,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewInsetsOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr(lang, 'choose_place'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(
            decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search), hintText: tr(lang, 'search_place'), border: const OutlineInputBorder()),
            onChanged: (v) => setState(() => q = v),
          ),
          const SizedBox(height: 8),
          ListTile(
            leading: locating ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.my_location),
            title: Text(tr(lang, 'use_my_location'), style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(app.gpsFailed ? tr(lang, 'location_failed') : tr(lang, 'location_explain'),
                style: const TextStyle(fontSize: 12, color: inkSoft)),
            onTap: locating
                ? null
                : () async {
                    setState(() => locating = true);
                    final ok = await app.locate();
                    if (!context.mounted) return;
                    setState(() => locating = false);
                    if (ok) Navigator.pop(context);
                  },
          ),
          const Divider(),
          Expanded(
            child: ListView.builder(
              itemCount: places.length,
              itemBuilder: (_, i) {
                final p = places[i];
                final selected = p.id == app.placeId;
                return ListTile(
                  leading: Icon(selected ? Icons.check_circle : Icons.place_outlined, color: selected ? Theme.of(context).colorScheme.primary : null),
                  title: Text(p.name(lang), style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text([p.names['fr'], p.names['ar']].where((n) => n != null && n != p.name(lang)).join(' · ')),
                  onTap: () {
                    app.choosePlace(p.id);
                    Navigator.pop(context);
                  },
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
