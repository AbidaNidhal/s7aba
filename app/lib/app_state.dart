import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'models/forecast.dart';
import 'services/location.dart';
import 'services/repository.dart';
import 'services/settings.dart';

enum LoadState { loading, ready, error }

/// Holds what the screens show. Cached data is shown first, then replaced
/// by fresher network data when it arrives.
class AppState extends ChangeNotifier {
  final Settings settings;
  final ForecastRepository repo;
  AppState(this.settings, this.repo);

  static const defaultPlace = 'tunis';

  LoadState state = LoadState.loading;
  ForecastIndex? index;
  LocationForecast? forecast;
  String? error;          // DataUnavailable.reason when nothing could be shown
  bool offline = false;   // network failed, showing cache
  double? gpsDistanceKm;  // set when the place was chosen by GPS
  bool gpsFailed = false;

  String get placeId => settings.placeId ?? defaultPlace;

  Future<void> start() async {
    index = await repo.cachedIndex();
    forecast = await repo.cachedLocation(placeId);
    if (forecast != null) state = LoadState.ready;
    notifyListeners();
    if (settings.useGps) await locate(save: false);
    await refresh();
  }

  Future<void> refresh() async {
    if (forecast == null) {
      state = LoadState.loading;
      notifyListeners();
    }
    try {
      index = await repo.fetchIndex();
      forecast = await repo.fetchLocation(placeId);
      offline = false;
      error = null;
      state = LoadState.ready;
    } on DataUnavailable catch (e) {
      forecast ??= await repo.cachedLocation(placeId);
      offline = forecast != null;
      error = e.reason;
      state = forecast != null ? LoadState.ready : LoadState.error;
    }
    notifyListeners();
  }

  Future<void> choosePlace(String id) async {
    gpsDistanceKm = null;
    await settings.update((s) {
      s.placeId = id;
      s.useGps = false;
    });
    forecast = await repo.cachedLocation(id);
    notifyListeners();
    await refresh();
  }

  /// Picks the nearest forecast point. Returns false if no position.
  Future<bool> locate({bool save = true}) async {
    final places = index?.places ?? const <Place>[];
    final pos = await currentPosition();
    if (pos == null || places.isEmpty) {
      gpsFailed = true;
      notifyListeners();
      return false;
    }
    final n = nearest(pos.latitude, pos.longitude, places)!;
    gpsFailed = false;
    gpsDistanceKm = n.distanceKm;
    await settings.update((s) {
      s.placeId = n.place.id;
      s.useGps = true;
    });
    if (forecast?.place.id != n.place.id) forecast = await repo.cachedLocation(n.place.id);
    notifyListeners();
    if (save) await refresh();
    return true;
  }

  /// Day the home screen shows: today, or tomorrow after 20:00 (the question
  /// in the evening is what to wear tomorrow).
  ({Day? day, bool tomorrow}) focusDay() {
    final f = forecast;
    if (f == null) return (day: null, tomorrow: false);
    final now = tunisNow();
    final evening = now.hour >= 20;
    final target = evening ? now.add(const Duration(days: 1)) : now;
    final d = f.dayFor(tunisDate(target));
    if (d != null) return (day: d, tomorrow: evening);
    return (day: f.dayFor(tunisDate(now)), tomorrow: false);
  }

  /// Weather for the current hour from the hourly series (the "current"
  /// block is only right at publish time).
  HourPoint? nowPoint() {
    final f = forecast;
    if (f == null) return null;
    final now = clock();
    for (final h in f.hourly) {
      final diff = now.difference(h.time.instant);
      if (!diff.isNegative && diff < const Duration(hours: 1)) return h;
    }
    final c = f.current;
    if (c != null && now.difference(c.time.instant).abs() < const Duration(hours: 2)) return c;
    return null;
  }

  List<HourPoint> nextHours(int n) {
    final f = forecast;
    if (f == null) return const [];
    final from = clock().subtract(const Duration(hours: 1));
    return f.hourly.where((h) => h.time.instant.isAfter(from)).take(n).toList();
  }

  Duration? get age => forecast == null ? null : clock().difference(forecast!.generatedAt);
}
