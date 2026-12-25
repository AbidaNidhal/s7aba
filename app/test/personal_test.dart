import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:s7aba/models/forecast.dart';
import 'package:s7aba/outfit/personal.dart';

Day _day({
  double morning = 18,
  double afternoon = 21,
  double evening = 18,
  String rain = 'none',
  String outer = 'none',
  String footwear = 'sneakers',
  List<String> modifiers = const [],
  List<Map<String, dynamic>> accessories = const [],
  List<Map<String, dynamic>> messages = const [],
}) {
  Map<String, dynamic> period(double f) => {'feels': f, 'level': clothingLevels[levelIndexFor(f)].id};
  final base = clothingLevels[levelIndexFor(afternoon)];
  return Day.fromJson({
    'date': '2026-12-25',
    'available': true,
    'outfit': {
      'level': base.id, 'top': base.top, 'bottom': base.bottom, 'outer': outer, 'footwear': footwear,
      'modifiers': modifiers, 'carry': null,
    },
    'periods': {'morning': period(morning), 'afternoon': period(afternoon), 'evening': period(evening)},
    'rain': {'decision': rain},
    'accessories': accessories,
    'messages': messages,
  });
}

List<String> _ids(Day d) => d.accessories.map((a) => a.id).toList();
List<String> _keys(Day d) => d.messages.map((m) => m.key).toList();

void main() {
  test('tables match the collector rules file', () {
    final toml = File('../collector/s7aba/engine/rules.toml').readAsStringSync();
    String value(String block, String key) => RegExp('^$key\\s*=\\s*"?([^"\\s#]+)"?', multiLine: true).firstMatch(block)!.group(1)!;
    final blocks = toml.split('[[thermal.levels]]').skip(1).map((b) => b.split('\n[').first).toList();
    expect(blocks.length, clothingLevels.length);
    for (final (i, b) in blocks.indexed) {
      final l = clothingLevels[i];
      expect([value(b, 'id'), double.parse(value(b, 'min_feels')), value(b, 'top'), value(b, 'bottom'), value(b, 'outer')],
          [l.id, l.minFeels, l.top, l.bottom, l.outer]);
    }
    expect(double.parse(value(toml, 'scarf_feels')), scarfFeels);
    expect(double.parse(value(toml, 'gloves_feels')), glovesFeels);
    expect(value(toml, 'sandals_min_level'), sandalsMinLevel);
    expect(value(toml, 'boots_max_level'), bootsMaxLevel);
  });

  test('same result as the collector on every sample day when the shift is tiny', () {
    // An offset too small to cross a limit must give back the published advice.
    var days = 0;
    for (final f in Directory('assets/sample/v1/locations').listSync().whereType<File>()) {
      final lf = LocationForecast.fromJson(jsonDecode(f.readAsStringSync()));
      for (final d in lf.days.where((d) => d.available && d.periods.isNotEmpty)) {
        if (d.periods.any((p) => clothingLevels.any((l) => (p.feels - l.minFeels).abs() < 0.06))) continue;
        final p = personalise(d, 0.001);
        final a = d.outfit!, b = p.outfit!;
        expect([b.level, b.top, b.bottom, b.outer, b.footwear, b.carry?.item, b.carry?.when],
            [a.level, a.top, a.bottom, a.outer, a.footwear, a.carry?.item, a.carry?.when], reason: '${f.path} ${d.date}');
        expect(_ids(p), _ids(d), reason: '${f.path} ${d.date}');
        expect(_keys(p), _keys(d), reason: '${f.path} ${d.date}');
        days++;
      }
    }
    expect(days, greaterThan(100));
  });

  test('a person who feels the cold gets warmer clothes, same weather', () {
    final d = _day();
    final p = personalise(d, -2);
    expect(d.outfit!.level, 'everyday');
    expect(p.outfit!.level, 'long_sleeves');
    expect(p.outfit!.carry!.item, 'light_jacket');
    expect(_ids(p), ['jacket']);
    expect([p.tempMin, p.tempMax, p.official], [d.tempMin, d.tempMax, d.official]);
  });

  test('rain protection survives any correction', () {
    final d = _day(rain: 'raincoat', outer: 'raincoat', footwear: 'waterproof_shoes', modifiers: ['waterproof'], accessories: [
      {'id': 'raincoat', 'reason': 'rain_heavy'},
    ]);
    final p = personalise(d, 4);
    expect(p.outfit!.outer, 'raincoat');
    expect(p.outfit!.footwear, 'waterproof_shoes');
    expect(_ids(p), contains('raincoat'));
  });

  test('scarf and gloves follow the correction', () {
    expect(_ids(personalise(_day(morning: 12, afternoon: 16, evening: 13), -3)), contains('scarf'));
    final cold = _day(morning: 9, afternoon: 12, evening: 9, accessories: [
      {'id': 'scarf', 'reason': 'cold', 'feels': 9},
    ]);
    expect(_ids(personalise(cold, 3)), isNot(contains('scarf')));
  });

  test('the "perfect day" line goes when the corrected outfit needs a layer', () {
    final d = _day(morning: 21, messages: [
      {'key': 'perfect_day'},
    ], evening: 21);
    final p = personalise(d, -4);
    expect(p.outfit!.level, 'long_sleeves');
    expect(_keys(p), ['perfect_day']); // 17: long sleeves, no layer to carry
    expect(_keys(personalise(_day(morning: 18, evening: 21, messages: [
      {'key': 'perfect_day'},
    ]), -2)), ['carry_morning', 'rain_none']);
  });

  test('unknown rules version: published advice is kept', () {
    final d = Day.fromJson({
      'date': '2026-12-25',
      'available': true,
      'outfit': {'level': 'sweater', 'top': 'sweater', 'bottom': 'trousers', 'outer': 'none', 'footwear': 'sneakers'},
      'periods': {'morning': {'feels': 25.0, 'level': 'sweater'}},
    });
    expect(identical(personalise(d, -3), d), isTrue);
  });
}
