import '../models/forecast.dart';

/// Tip ids by the weather they fit. Texts are `tip_<id>` in strings.dart.
const tipsAnyDay = ['fold_knits', 'air_wool', 'inside_out'];
const tipsRain = ['newspaper_shoes', 'open_umbrella', 'rain_beads'];
const tipsSun = ['reapply', 'dense_fabric', 'shade_first'];
const tipsCold = ['thin_layers', 'damp_cotton', 'cover_neck'];
const tipsHot = ['loose_fit', 'drink_early', 'wash_sweat'];

/// The day's single tip. It fits the weather and changes from day to day, and
/// the same day always gives the same tip: opening the app again shows
/// nothing new.
String tipFor(Day day) {
  final rain = day.rainDecision;
  final feelsMin = day.feelsMin, feelsMax = day.feelsMax;
  final pool = [
    if (rain != 'none' && rain != 'unknown') ...tipsRain,
    if (day.sun['sunscreen'] != null) ...tipsSun,
    if (feelsMin != null && feelsMin <= 10) ...tipsCold,
    if (feelsMax != null && feelsMax >= 27) ...tipsHot,
    ...tipsAnyDay,
  ];
  final n = DateTime.parse('${day.date}T00:00:00Z').millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
  return pool[n % pool.length];
}
