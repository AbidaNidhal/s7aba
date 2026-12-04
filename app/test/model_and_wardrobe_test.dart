import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:s7aba/l10n/strings.dart';
import 'package:s7aba/models/forecast.dart';
import 'package:s7aba/outfit/wardrobe.dart';
import 'package:s7aba/services/location.dart';
import 'package:s7aba/ui/place_picker.dart';

Map<String, dynamic> _json(String p) => jsonDecode(File(p).readAsStringSync()) as Map<String, dynamic>;

Outfit _o(String level, String top, String bottom, String outer, String shoes, [List<String> mods = const []]) =>
    Outfit(level, top, bottom, outer, shoes, mods, null);

void main() {
  final locFiles = Directory('assets/sample/v1/locations').listSync().whereType<File>().toList();

  test('index and every sample location parse', () {
    final idx = ForecastIndex.fromJson(_json('assets/sample/v1/index.json'));
    expect(idx.places.length, 28);
    expect(locFiles.length, 28);
    for (final f in locFiles) {
      final lf = LocationForecast.fromJson(_json(f.path));
      expect(lf.days, isNotEmpty, reason: f.path);
      expect(lf.hourly, isNotEmpty, reason: f.path);
    }
  });

  test('local time keeps the Tunisian wall clock', () {
    final t = LocalTime.parse('2026-12-03T07:00+01:00')!;
    expect(t.hhmm, '07:00');
    expect(t.instant.toUtc().hour, 6);
  });

  test('unsupported schema version is rejected', () {
    expect(() => LocationForecast.fromJson({'schema_version': 2}), throwsFormatException);
  });

  test('every key the sample data uses has text in ar, fr, en', () {
    final missing = <String>{};
    for (final f in locFiles) {
      final lf = LocationForecast.fromJson(_json(f.path));
      for (final d in lf.days.where((d) => d.available)) {
        final keys = [
          'level_${d.outfit!.level}',
          'cond_${d.condition}',
          for (final m in d.messages) 'msg_${m.key}',
          for (final a in d.accessories) ...['why_${a.reason}', a.id == 'jacket' ? 'g_${a.params['item']}' : 'acc_${a.id}'],
          for (final n in d.confidenceNotes) 'note_$n',
          for (final p in ['neutral', 'menswear', 'womenswear'])
            for (final s in ['casual', 'smart', 'sporty', 'elegant', 'modest', 'minimal'])
              for (final g in planFor(d.outfit!, p, s).garments) 'g_$g',
        ];
        missing.addAll(keys.where((k) => !hasKey(k)));
      }
    }
    expect(missing, isEmpty);
  });

  test('every garment the wardrobe can produce has an image and a name', () {
    const levels = {
      'very_light': ['tshirt_light', 'shorts', 'none', 'sandals'],
      'everyday': ['tshirt', 'light_trousers', 'none', 'sneakers'],
      'long_sleeves': ['long_sleeve', 'trousers', 'none', 'sneakers'],
      'sweater': ['sweater', 'trousers', 'light_jacket', 'sneakers'],
      'heavy_winter': ['sweater', 'warm_trousers', 'warm_jacket', 'boots'],
    };
    for (final e in levels.entries) {
      for (final mods in [<String>[], ['avoid_flowy'], ['waterproof']]) {
        final o = _o(e.key, e.value[0], e.value[1], e.value[2], e.value[3], mods);
        for (final p in ['neutral', 'menswear', 'womenswear']) {
          for (final s in ['casual', 'smart', 'sporty', 'elegant', 'modest', 'minimal']) {
            for (final g in planFor(o, p, s).garments) {
              expect(File('assets/items/$g.svg').existsSync(), isTrue, reason: g);
              expect(hasKey('g_$g'), isTrue, reason: g);
            }
          }
        }
      }
    }
  });

  group('wardrobe', () {
    test('neutral never shows skirts or dresses', () {
      for (final s in ['casual', 'smart', 'sporty', 'elegant', 'modest', 'minimal']) {
        final g = planFor(_o('very_light', 'tshirt_light', 'shorts', 'none', 'sandals'), 'neutral', s).garments;
        expect(g.any((x) => x.contains('skirt') || x == 'dress'), isFalse, reason: s);
      }
    });

    test('womenswear elegant on a warm calm day is a dress', () {
      expect(planFor(_o('everyday', 'tshirt', 'light_trousers', 'none', 'sneakers'), 'womenswear', 'elegant').garments,
          ['dress', 'loafers']);
    });

    test('gusty day replaces skirts with trousers', () {
      final g = planFor(_o('everyday', 'tshirt', 'light_trousers', 'none', 'sneakers', ['avoid_flowy']), 'womenswear', 'elegant')
          .garments;
      expect(g.any((x) => x.contains('skirt') || x == 'dress'), isFalse);
    });

    test('style never changes the warmth: outer layer is kept', () {
      for (final p in ['neutral', 'menswear', 'womenswear']) {
        for (final s in ['casual', 'smart', 'sporty', 'elegant', 'modest', 'minimal']) {
          final g = planFor(_o('heavy_winter', 'sweater', 'warm_trousers', 'warm_jacket', 'boots'), p, s).garments;
          expect(g.any((x) => x == 'warm_jacket' || x == 'coat'), isTrue, reason: '$p/$s');
          expect(g, contains('boots'));
        }
      }
    });

    test('raincoat survives every style', () {
      final o = _o('light_jacket', 'long_sleeve', 'trousers', 'raincoat', 'waterproof_shoes', ['waterproof']);
      for (final s in ['casual', 'smart', 'sporty', 'elegant', 'modest', 'minimal']) {
        final g = planFor(o, 'womenswear', s).garments;
        expect(g, containsAll(['raincoat', 'waterproof_shoes']));
      }
    });

    test('alternative differs from the main plan or is null', () {
      final o = _o('everyday', 'tshirt', 'light_trousers', 'none', 'sneakers');
      final a = alternativeFor(o, 'menswear', 'casual');
      expect(a, isNotNull);
      expect(a, isNot(planFor(o, 'menswear', 'casual')));
    });
  });

  test('every activity, verdict, reason and fabric the engine can emit has text', () {
    // Read the ids straight from the Python engine so the two cannot drift.
    final act = File('../collector/s7aba/engine/activities.py').readAsStringSync();
    final fab = File('../collector/s7aba/engine/fabrics.py').readAsStringSync();
    final keys = <String>{
      for (final m in RegExp(r'_v\("(\w+)", "(\w+)"').allMatches(act)) ...['verdict_${m[1]}', 'ar_${m[2]}'],
      for (final m in RegExp(r'"(\w+)"').allMatches(RegExp(r'ORDER = \[([^\]]*)\]').firstMatch(act)![1]!)) 'act_${m[1]}',
      for (final w in ['morning', 'afternoon', 'evening', 'lunch', 'dinner']) 'when_$w',
      for (final m in RegExp(r'add\("(\w+)", "(\w+)"').allMatches(fab)) ...['fab_${m[1]}', 'fabr_${m[2]}'],
    };
    expect(keys.where((k) => k.startsWith('act_')).length, 9);
    expect(keys.where((k) => k.startsWith('fab_')).length, greaterThan(8));
    expect(keys.where((k) => !hasKey(k)).toList(), isEmpty);
    for (final k in keys) {
      for (final l in supportedLanguages) {
        expect(tr(l, k), isNot(k), reason: '$k/$l');
      }
    }
  });

  test('every mascot message has a tomorrow wording and every comparison key has text', () {
    final engine = File('../collector/s7aba/engine/recommend.py').readAsStringSync();
    final msgKeys = {
      for (final m in RegExp(r'"key": "(\w+)"').allMatches(engine)) m[1]!,
      for (final w in ['windy', 'very_windy', 'dangerous']) 'wind_$w',
      for (final p in ['morning', 'afternoon', 'evening']) 'carry_$p',
    }..removeWhere((k) => k.endsWith('_'));
    for (final k in msgKeys) {
      expect(hasKey('msg_$k'), isTrue, reason: k);
      expect(hasKey('msgT_$k'), isTrue, reason: k);
    }
    final cmp = File('../schema/location.schema.json').readAsStringSync();
    final keys = jsonDecode(cmp)[r'$defs']['day']['properties']['vs_previous_day']['oneOf'][1]['properties']['messages']
        ['items']['properties']['key']['enum'] as List;
    for (final k in keys) {
      expect(hasKey('cmp_$k'), isTrue, reason: k);
    }
  });

  test('nearest point and search', () {
    final idx = ForecastIndex.fromJson(_json('assets/sample/v1/index.json'));
    final n = nearest(36.86, 10.19, idx.places)!; // near Ariana / Tunis
    expect(['tunis', 'ariana'], contains(n.place.id));
    expect(n.distanceKm, lessThan(10));
    expect(searchPlaces(idx.places, 'sfax').map((p) => p.id), contains('sfax'));
    expect(searchPlaces(idx.places, 'صفاقس').map((p) => p.id), contains('sfax'));
    expect(searchPlaces(idx.places, 'medenine').map((p) => p.id), contains('medenine'));
  });
}
