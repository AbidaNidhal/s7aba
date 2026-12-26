import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:workmanager/workmanager.dart';

import '../config.dart';
import '../home_widget/home_screen_widget.dart';
import '../l10n/strings.dart';
import '../models/forecast.dart';
import '../services/repository.dart';
import '../services/settings.dart';
import 'habit_store.dart';
import 'reminder_text.dart';

const _task = 's7aba.refresh';

/// Runs without the app on screen: downloads the forecast and writes the
/// next reminders and the home screen widget again.
@pragma('vm:entry-point')
void backgroundRefresh() {
  Workmanager().executeTask((_, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    final settings = Settings();
    await settings.load();
    final homeWidget = HomeScreenWidget();
    final widget = await homeWidget.installed();
    if (!settings.reminder && !widget) return true;
    final habits = HabitStore();
    await habits.load();
    final repo = ForecastRepository();
    final place = settings.placeId ?? defaultPlace;
    LocationForecast? forecast;
    var ok = true;
    try {
      forecast = await repo.fetchLocation(place);
    } on DataUnavailable {
      forecast = await repo.cachedLocation(place);
      ok = false; // WorkManager tries again later
    }
    final lang = settings.backgroundLang;
    if (settings.reminder) await Reminders().schedule(forecast: forecast, settings: settings, habits: habits, lang: lang);
    if (widget) await homeWidget.update(forecast: forecast, settings: settings, habits: habits, lang: lang);
    return ok;
  });
}

/// Daily reminder on the phone. No server and no push service: the phone
/// writes its own notifications.
class Reminders {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
  bool get _android => defaultTargetPlatform == TargetPlatform.android;

  Future<void> _init() async {
    if (_ready) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_s7aba'),
        // Ask only when the user turns the reminder on.
        iOS: DarwinInitializationSettings(
            requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
    );
    _ready = true;
  }

  /// Asks the phone for permission. False if the user refuses.
  Future<bool> requestPermission() async {
    if (!supported) return false;
    await _init();
    if (_android) {
      return await _plugin
              .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
              ?.requestNotificationsPermission() ??
          false;
    }
    return await _plugin
            .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(alert: true, sound: true) ??
        false;
  }

  /// Replaces all planned reminders with the current plan.
  Future<void> schedule({
    required LocationForecast? forecast,
    required Settings settings,
    required HabitStore habits,
    required String lang,
  }) async {
    if (!supported) return;
    await _init();
    final notes = planReminders(forecast: forecast, settings: settings, habits: habits, lang: lang, now: DateTime.now());
    // Fixed ids: writing id 0..6 again replaces the earlier plan.
    for (final (id, n) in notes.indexed) {
      await _plugin.zonedSchedule(
        id: id,
        title: n.title,
        body: n.body,
        scheduledDate: tz.TZDateTime.from(n.at, tz.UTC),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'daily_outfit',
            tr(lang, 'reminder'),
            channelDescription: tr(lang, 'reminder_note'),
            category: AndroidNotificationCategory.reminder,
            styleInformation: BigTextStyleInformation(n.body), // the full text, not one cut line
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        // Some minutes late is fine for clothes, and needs no alarm permission.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  Future<void> enableBackgroundRefresh() async {
    if (!supported || !_android) return;
    await Workmanager().initialize(backgroundRefresh);
    await Workmanager().registerPeriodicTask(
      _task,
      _task,
      frequency: const Duration(hours: 3),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  Future<void> cancel() async {
    if (!supported) return;
    await _init();
    await _plugin.cancelAll();
    // The background task stays: the home screen widget can need it.
  }
}
