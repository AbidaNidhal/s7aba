import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../habits/habit_store.dart';
import '../models/forecast.dart';
import '../services/settings.dart';
import 'widget_plan.dart';

/// The Android home screen widget (Kotlin: OutfitWidget). iOS has none yet.
class HomeScreenWidget {
  static const _provider = 'tn.s7aba.app.OutfitWidget';

  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// True if the user has put the widget on a home screen.
  Future<bool> installed() async => supported && (await HomeWidget.getInstalledWidgets()).isNotEmpty;

  /// True if the launcher lets the app offer the widget itself.
  Future<bool> canPin() async => supported && (await HomeWidget.isRequestPinWidgetSupported() ?? false);

  Future<void> pin() => HomeWidget.requestPinWidget(qualifiedAndroidName: _provider);

  /// Writes the plan of the next hours and draws the widget again.
  Future<void> update({
    required LocationForecast? forecast,
    required Settings settings,
    required HabitStore habits,
    required String lang,
  }) async {
    if (!supported) return;
    final plan = widgetPlan(forecast: forecast, settings: settings, habits: habits, lang: lang, now: DateTime.now());
    await HomeWidget.saveWidgetData<String>('plan', jsonEncode(plan));
    await HomeWidget.updateWidget(qualifiedAndroidName: _provider);
  }
}
