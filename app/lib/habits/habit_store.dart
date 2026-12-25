import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Answer to "how was today's outfit?". [other] = the person wore something
/// else, so the answer says nothing about the advice.
enum Comfort { cold, right, warm, other }

/// What the user ticks and answers. Stored on the phone only.
class HabitStore extends ChangeNotifier {
  static const _kBag = 'habits.bag';
  static const _kAnswers = 'habits.answers';

  /// Bag ticks are only useful around their date.
  static const keepBagDays = 7;

  /// One answer moves the advice by 1 °C, at most 4 °C (about one clothing
  /// level) in each direction.
  static const maxOffset = 4.0;

  final Map<String, Set<String>> _bag = {};
  final Map<String, Comfort> _answers = {};

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _bag.clear();
    _answers.clear();
    final bag = _decode(p.getString(_kBag));
    for (final e in bag.entries) {
      if (e.value is List) _bag[e.key] = (e.value as List).whereType<String>().toSet();
    }
    final answers = _decode(p.getString(_kAnswers));
    for (final e in answers.entries) {
      final c = Comfort.values.asNameMap()[e.value];
      if (c != null) _answers[e.key] = c;
    }
    notifyListeners();
  }

  static Map<String, dynamic> _decode(String? s) {
    if (s == null) return const {};
    try {
      final j = jsonDecode(s);
      return j is Map<String, dynamic> ? j : const {};
    } on FormatException {
      return const {};
    }
  }

  // --------------------------------------------------------------- bag check

  Set<String> packed(String date) => _bag[date] ?? const {};

  Future<void> setPacked(String date, String item, bool value) async {
    final items = _bag.putIfAbsent(date, () => {});
    value ? items.add(item) : items.remove(item);
    final dates = _bag.keys.toList()..sort();
    while (dates.length > keepBagDays) {
      _bag.remove(dates.removeAt(0));
    }
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setString(_kBag, jsonEncode(_bag.map((k, v) => MapEntry(k, v.toList()))));
  }

  // ----------------------------------------------------------------- comfort

  Comfort? answer(String date) => _answers[date];

  /// Newest first.
  List<MapEntry<String, Comfort>> get answers => _answers.entries.toList()..sort((a, b) => b.key.compareTo(a.key));

  Future<void> setAnswer(String date, Comfort c) async {
    _answers[date] = c;
    notifyListeners();
    await _saveAnswers();
  }

  Future<void> deleteAnswers() async {
    _answers.clear();
    notifyListeners();
    await _saveAnswers();
  }

  Future<void> _saveAnswers() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kAnswers, jsonEncode(_answers.map((k, v) => MapEntry(k, v.name))));
  }

  /// Personal correction in °C for the advice of [date]: only answers from
  /// earlier days count, so an answer never rewrites the day it is about.
  double offsetFor(String date) {
    var offset = 0.0;
    for (final e in answers.reversed) {
      if (e.key.compareTo(date) >= 0) break;
      if (e.value == Comfort.cold) offset -= 1;
      if (e.value == Comfort.warm) offset += 1;
      offset = offset.clamp(-maxOffset, maxOffset);
    }
    return offset;
  }

  /// "date,answer" lines, oldest first.
  String exportCsv() => ['date,answer', for (final e in answers.reversed) '${e.key},${e.value.name}'].join('\n');
}
