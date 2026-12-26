import 'package:flutter/widgets.dart';

import 'config.dart';
import 'habits/feedback.dart';
import 'habits/habit_store.dart';
import 'habits/reminders.dart';
import 'home_widget/home_screen_widget.dart';
import 'l10n/language.dart';
import 'models/forecast.dart';
import 'outfit/personal.dart';
import 'services/location.dart';
import 'services/repository.dart';
import 'services/settings.dart';

enum LoadState { loading, ready, error }

/// Holds what the screens show. Cached data is shown first, then replaced
/// by fresher network data when it arrives.
class AppState extends ChangeNotifier {
  final Settings settings;
  final ForecastRepository repo;
  final HabitStore habits;
  final FeedbackPlayer feedback;
  final Reminders reminders;
  final HomeScreenWidget homeWidget;
  AppState(this.settings, this.repo, {HabitStore? habits, FeedbackPlayer? feedback, Reminders? reminders, HomeScreenWidget? homeWidget})
      : habits = habits ?? HabitStore(),
        feedback = feedback ?? FeedbackPlayer(settings),
        reminders = reminders ?? Reminders(),
        homeWidget = homeWidget ?? HomeScreenWidget() {
    // Place, language, units, time or answers changed: rewrite the plans.
    settings.addListener(_replan);
    this.habits.addListener(_replan);
  }

  LoadState state = LoadState.loading;
  ForecastIndex? index;
  LocationForecast? forecast;
  String? error;          // DataUnavailable.reason when nothing could be shown
  bool offline = false;   // network failed, showing cache
  double? gpsDistanceKm;  // set when the place was chosen by GPS
  bool gpsFailed = false;

  String get lang => resolveLanguage(settings.language, WidgetsBinding.instance.platformDispatcher.locales);

  String get placeId => settings.placeId ?? defaultPlace;

  Future<void> start() async {
    index = await repo.cachedIndex();
    forecast = await repo.cachedLocation(placeId);
    if (forecast != null) state = LoadState.ready;
    notifyListeners();
    if (settings.useGps) await locate(save: false);
    await refresh();
    // For the reminder and the home screen widget. The task stops at once if
    // the user has neither.
    await _quietly(reminders.enableBackgroundRefresh);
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
    _replan();
  }

  /// The app comes back on screen, for example from the home screen widget.
  Future<void> resumed() async {
    notifyListeners(); // the hour or the day can be different now
    if (state != LoadState.loading && (age == null || age! > const Duration(hours: 1))) await refresh();
  }

  void _replan() {
    planReminders();
    updateHomeWidget();
  }

  // ------------------------------------------------------ home screen widget

  Future<void> _drawing = Future.value();

  void updateHomeWidget() {
    if (state == LoadState.loading) return; // keep the last plan until there is a new one
    _drawing = _drawing.then((_) => _quietly(() async {
          await _saveLanguage();
          await homeWidget.update(forecast: forecast, settings: settings, habits: habits, lang: lang);
        }));
  }

  /// The background update has no screen to read the language from.
  Future<void> _saveLanguage() async {
    if (settings.backgroundLang != lang) await settings.update((s) => s.backgroundLang = lang);
  }

  // ---------------------------------------------------------------- reminder

  Future<void> _planning = Future.value();

  /// Writes the next reminders again. Calls run one after the other, so an
  /// older plan never overwrites a newer one.
  void planReminders() {
    if (!settings.reminder) return;
    _planning = _planning.then((_) => _quietly(() async {
          if (!settings.reminder) return;
          await _saveLanguage();
          await reminders.schedule(forecast: forecast, settings: settings, habits: habits, lang: lang);
        }));
  }

  /// Turns the daily reminder on or off. False if the phone refuses
  /// notifications; the setting then stays off.
  Future<bool> setReminder(bool on) async {
    if (on) {
      var allowed = false;
      await _quietly(() async => allowed = await reminders.requestPermission());
      if (!allowed) return false;
      await settings.update((s) => s.reminder = true);
      await _quietly(reminders.enableBackgroundRefresh);
    } else {
      await settings.update((s) => s.reminder = false);
      await _planning; // a plan still being written must not outlive the switch
      await _quietly(reminders.cancel);
    }
    return true;
  }

  /// A failure in notifications or in the widget must not stop the weather screen.
  Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint('background feature: $e');
    }
  }

  // ------------------------------------------------------------------ advice

  /// The day with this person's clothing correction.
  Day personal(Day day) => personalise(day, habits.offsetFor(day.date));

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

  /// Day the home screen shows: today, or tomorrow after [eveningHour] (the question
  /// in the evening is what to wear tomorrow).
  ({Day? day, bool tomorrow}) focusDay() {
    final f = forecast;
    if (f == null) return (day: null, tomorrow: false);
    final now = tunisNow();
    final evening = now.hour >= eveningHour;
    final target = evening ? now.add(const Duration(days: 1)) : now;
    final d = f.dayFor(tunisDate(target));
    if (d != null) return (day: personal(d), tomorrow: evening);
    final today = f.dayFor(tunisDate(now));
    return (day: today == null ? null : personal(today), tomorrow: false);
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
