// Checks a downloaded copy of the published data (not run in CI).
//   S7ABA_LIVE_DIR=/path/to/v1 flutter test test/live_data_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:s7aba/l10n/strings.dart';
import 'package:s7aba/models/forecast.dart';
import 'package:s7aba/outfit/wardrobe.dart';

void main() {
  final dir = Platform.environment['S7ABA_LIVE_DIR'];
  test('live published data parses and every key has text', () {
    final idx = ForecastIndex.fromJson(jsonDecode(File('$dir/index.json').readAsStringSync()));
    expect(idx.places.length, 28);
    final missing = <String>{};
    var official = 0;
    for (final p in idx.places) {
      final f = LocationForecast.fromJson(jsonDecode(File('$dir/locations/${p.id}.json').readAsStringSync()));
      expect(f.days.length, greaterThanOrEqualTo(7), reason: p.id);
      expect(f.hourly, isNotEmpty, reason: p.id);
      if (f.hasOfficial) official++;
      for (final d in f.days.where((d) => d.available)) {
        final keys = [
          'level_${d.outfit!.level}', 'cond_${d.condition}',
          for (final m in d.messages) 'msg_${m.key}',
          for (final m in d.messages) 'msgT_${m.key}',
          for (final a in d.accessories) 'why_${a.reason}',
          for (final a in d.activities) ...['act_${a.id}', 'verdict_${a.verdict}', 'ar_${a.reason}'],
          for (final fb in d.outfit!.fabrics) ...['fab_${fb.id}', 'fabr_${fb.reason}'],
          for (final m in d.vsPrevious?.messages ?? const <Message>[]) 'cmp_${m.key}',
          for (final n in d.confidenceNotes) 'note_$n',
          for (final g in planFor(d.outfit!, 'womenswear', 'elegant').garments) 'g_$g',
        ];
        missing.addAll(keys.where((k) => !hasKey(k)));
      }
    }
    expect(missing, isEmpty);
    expect(official, 25);
  }, skip: dir == null ? 'set S7ABA_LIVE_DIR' : false);
}
