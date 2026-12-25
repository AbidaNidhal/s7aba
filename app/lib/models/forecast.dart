// Typed view of the collector's JSON (schema/location.schema.json, v1).
// Parsing is tolerant: unknown fields are ignored, missing ones become null.

double? _d(dynamic v) => v is num ? v.toDouble() : null;
int? _i(dynamic v) => v is num ? v.toInt() : null;
List<T> _list<T>(dynamic v, T Function(Map<String, dynamic>) f) =>
    v is List ? v.whereType<Map<String, dynamic>>().map(f).toList() : <T>[];
Map<String, String> _names(dynamic v) => v is Map
    ? v.map((k, val) => MapEntry(k.toString(), val?.toString() ?? ''))
    : <String, String>{};

/// Local Tunisian wall-clock time parsed from "2026-12-03T07:00+01:00".
/// Display uses the string's own hour, so the phone's timezone never shifts it.
class LocalTime {
  final DateTime instant;
  final int hour;
  final int minute;
  final String date; // yyyy-mm-dd as written
  LocalTime(this.instant, this.hour, this.minute, this.date);

  static LocalTime? parse(dynamic s) {
    if (s is! String || s.length < 16) return null;
    final dt = DateTime.tryParse(s);
    if (dt == null) return null;
    return LocalTime(dt, int.parse(s.substring(11, 13)), int.parse(s.substring(14, 16)), s.substring(0, 10));
  }

  String get hhmm => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

class Place {
  final String id;
  final Map<String, String> names;
  final double lat, lon;
  final String governorate;
  final DateTime? generatedAt;
  final String status; // fresh | stale | unavailable
  final bool official;
  Place({required this.id, required this.names, required this.lat, required this.lon,
      required this.governorate, this.generatedAt, this.status = 'fresh', this.official = false});

  factory Place.fromJson(Map<String, dynamic> j) => Place(
        id: j['id'] as String,
        names: _names(j['names']),
        lat: _d(j['lat']) ?? 0,
        lon: _d(j['lon']) ?? 0,
        governorate: (j['governorate'] ?? '') as String,
        generatedAt: j['generated_at'] is String ? DateTime.tryParse(j['generated_at']) : null,
        status: (j['status'] ?? 'fresh') as String,
        official: j['official'] == true,
      );

  String name(String lang) => names[lang]?.isNotEmpty == true ? names[lang]! : (names['fr'] ?? id);
}

class Attribution {
  final String id, name, text, url, license;
  final String? textAr;
  Attribution(this.id, this.name, this.text, this.url, this.license, this.textAr);
  factory Attribution.fromJson(Map<String, dynamic> j) => Attribution(
      j['id'] ?? '', j['name'] ?? '', j['text'] ?? '', j['url'] ?? '', j['license'] ?? '', j['text_ar']);
}

class ForecastIndex {
  final DateTime generatedAt;
  final String warningsUrl;
  final List<Attribution> attribution;
  final List<Place> places;
  ForecastIndex(this.generatedAt, this.warningsUrl, this.attribution, this.places);

  factory ForecastIndex.fromJson(Map<String, dynamic> j) {
    if (j['schema_version'] != 1) throw const FormatException('Unsupported schema version');
    return ForecastIndex(
      DateTime.parse(j['generated_at'] as String),
      (j['official_warnings_url'] ?? 'https://www.meteo.tn/') as String,
      _list(j['attribution'], Attribution.fromJson),
      _list(j['locations'], Place.fromJson),
    );
  }
}

class HourPoint {
  final LocalTime time;
  final double? temp, feels, precipProb, precipMm, wind, gust, uv;
  final String? level;
  final String condition;
  final bool? isDay;
  HourPoint(this.time, this.temp, this.feels, this.level, this.precipProb, this.precipMm,
      this.wind, this.gust, this.uv, this.condition, this.isDay);

  static HourPoint? fromJson(Map<String, dynamic> j) {
    final t = LocalTime.parse(j['time']);
    if (t == null) return null;
    return HourPoint(t, _d(j['temp']), _d(j['feels']), j['level'] as String?, _d(j['precip_prob']),
        _d(j['precip_mm']), _d(j['wind']), _d(j['gust']), _d(j['uv']),
        (j['condition'] ?? 'unknown') as String, j['is_day'] as bool?);
  }
}

class Carry {
  final String item;
  final List<String> when;
  Carry(this.item, this.when);
}

class Fabric {
  final String id, use, reason; // use: prefer | avoid
  Fabric(this.id, this.use, this.reason);
}

class Activity {
  final String id, verdict, reason; // verdict: favorable | uncertain | unfavorable | postpone | unknown
  final String? when;
  final Map<String, dynamic> params;
  Activity(this.id, this.verdict, this.reason, this.when, this.params);
  factory Activity.fromJson(Map<String, dynamic> j) =>
      Activity(j['id'] as String, j['verdict'] as String, j['reason'] as String, j['when'] as String?, j);
}

/// Comparison with the day before (from the collector's vs_previous_day).
class VsPrevious {
  final List<Message> messages;
  final String? tempTrend; // warmer | colder | similar
  final double? tempDelta; // °C, signed
  final bool tempMuch;
  final int? levelChange;
  final String? rain, wind, sky;
  VsPrevious(this.messages, this.tempTrend, this.tempDelta, this.tempMuch, this.levelChange, this.rain, this.wind,
      this.sky);

  static VsPrevious? fromJson(dynamic j) {
    if (j is! Map<String, dynamic>) return null;
    final t = j['temp'] as Map<String, dynamic>?;
    return VsPrevious(_list(j['messages'], Message.fromJson), t?['trend'] as String?, _d(t?['delta']),
        t?['much'] == true, _i(j['level_change']), j['rain'] as String?, j['wind'] as String?, j['sky'] as String?);
  }
}

class Outfit {
  final String level, top, bottom, outer, footwear;
  final List<String> modifiers;
  final Carry? carry;
  final List<Fabric> fabrics;
  Outfit(this.level, this.top, this.bottom, this.outer, this.footwear, this.modifiers, this.carry,
      [this.fabrics = const []]);

  factory Outfit.fromJson(Map<String, dynamic> j) {
    final c = j['carry'];
    return Outfit(
      j['level'] as String,
      j['top'] as String,
      j['bottom'] as String,
      j['outer'] as String,
      j['footwear'] as String,
      (j['modifiers'] as List? ?? []).cast<String>(),
      c is Map<String, dynamic> ? Carry(c['item'] as String, (c['when'] as List).cast<String>()) : null,
      _list(j['fabrics'], (f) => Fabric(f['id'] as String, f['use'] as String, f['reason'] as String)),
    );
  }

  bool has(String m) => modifiers.contains(m);
}

class Accessory {
  final String id, reason;
  final Map<String, dynamic> params;
  Accessory(this.id, this.reason, this.params);
  factory Accessory.fromJson(Map<String, dynamic> j) => Accessory(j['id'] as String, j['reason'] as String, j);
}

class Message {
  final String key;
  final Map<String, dynamic> params;
  Message(this.key, this.params);
  factory Message.fromJson(Map<String, dynamic> j) => Message(j['key'] as String, j);
}

class OfficialSlot {
  final LocalTime time;
  final double? temp, tmin, tmax, wind, gust;
  final String? windDir;
  final Map<String, String> label;
  final String condition;
  final int rainLevel;
  OfficialSlot(this.time, this.temp, this.tmin, this.tmax, this.wind, this.gust, this.windDir,
      this.label, this.condition, this.rainLevel);

  static OfficialSlot? fromJson(Map<String, dynamic> j) {
    final t = LocalTime.parse(j['time']);
    if (t == null) return null;
    return OfficialSlot(t, _d(j['temp']), _d(j['tmin']), _d(j['tmax']), _d(j['wind']), _d(j['gust']),
        j['wind_dir'] as String?, _names(j['label']), (j['condition'] ?? 'unknown') as String,
        _i(j['rain_level']) ?? 0);
  }

  String labelIn(String lang) => label[lang]?.isNotEmpty == true ? label[lang]! : (label['fr'] ?? '');
}

/// One part of the day (morning, afternoon, evening) as the engine judged it.
class Period {
  final String name, level;
  final double feels;
  Period(this.name, this.feels, this.level);
}

class Day {
  final String date;
  final bool available;
  final String condition;
  final double? tempMin, tempMax, feelsMin, feelsMax;
  final Outfit? outfit;
  final Map<String, dynamic> rain, sun, wind;
  final List<Accessory> accessories;
  final List<Message> messages;
  final String mascot;
  final String confidence;
  final List<String> confidenceNotes;
  final List<OfficialSlot> official;
  final List<Activity> activities;
  final VsPrevious? vsPrevious;
  final List<Period> periods; // in day order

  Day({required this.date, required this.available, required this.condition, this.tempMin,
      this.tempMax, this.feelsMin, this.feelsMax, this.outfit, required this.rain, required this.sun,
      required this.wind, required this.accessories, required this.messages, required this.mascot,
      required this.confidence, required this.confidenceNotes, required this.official,
      this.activities = const [], this.vsPrevious, this.periods = const []});

  factory Day.fromJson(Map<String, dynamic> j) {
    final conf = (j['confidence'] as Map<String, dynamic>?) ?? {};
    return Day(
      date: j['date'] as String,
      available: j['available'] == true,
      condition: (j['condition'] ?? 'unknown') as String,
      tempMin: _d(j['temp_min']),
      tempMax: _d(j['temp_max']),
      feelsMin: _d(j['feels_min']),
      feelsMax: _d(j['feels_max']),
      outfit: j['outfit'] is Map<String, dynamic> ? Outfit.fromJson(j['outfit']) : null,
      rain: (j['rain'] as Map<String, dynamic>?) ?? {'decision': 'unknown'},
      sun: (j['sun'] as Map<String, dynamic>?) ?? {'decision': 'unknown'},
      wind: (j['wind'] as Map<String, dynamic>?) ?? {'decision': 'unknown'},
      accessories: _list(j['accessories'], Accessory.fromJson),
      messages: _list(j['messages'], Message.fromJson),
      mascot: (j['mascot'] ?? 'unknown') as String,
      confidence: (conf['overall'] ?? 'none') as String,
      confidenceNotes: (conf['notes'] as List? ?? []).cast<String>(),
      official: (j['official'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(OfficialSlot.fromJson)
          .whereType<OfficialSlot>()
          .toList(),
      activities: _list(j['activities'], Activity.fromJson),
      vsPrevious: VsPrevious.fromJson(j['vs_previous_day']),
      periods: _periods(j['periods']),
    );
  }

  static List<Period> _periods(dynamic j) {
    if (j is! Map<String, dynamic>) return const [];
    return [
      for (final name in const ['morning', 'afternoon', 'evening'])
        if (j[name] case {'feels': final num feels, 'level': final String level}) Period(name, feels.toDouble(), level),
    ];
  }

  /// Same day and same weather with another clothing advice.
  Day withAdvice({required Outfit outfit, required List<Accessory> accessories, required List<Message> messages}) => Day(
        date: date,
        available: available,
        condition: condition,
        tempMin: tempMin,
        tempMax: tempMax,
        feelsMin: feelsMin,
        feelsMax: feelsMax,
        outfit: outfit,
        rain: rain,
        sun: sun,
        wind: wind,
        accessories: accessories,
        messages: messages,
        mascot: mascot,
        confidence: confidence,
        confidenceNotes: confidenceNotes,
        official: official,
        activities: activities,
        vsPrevious: vsPrevious,
        periods: periods,
      );

  String get rainDecision => (rain['decision'] ?? 'unknown') as String;
  double? get uvMax => _d(sun['uv_max']);
  bool get uvIsClearSkyBound => sun['clear_sky_bound'] == true;
}

class OfficialPlace {
  final String code;
  final Map<String, String> names;
  final double distanceKm;
  OfficialPlace(this.code, this.names, this.distanceKm);
}

class LocationForecast {
  final Place place;
  final DateTime generatedAt;
  final String? officialUpdatedAt;
  final OfficialPlace? officialPlace;
  final List<Attribution> sources;
  final HourPoint? current;
  final List<HourPoint> hourly;
  final List<Day> days;

  LocationForecast(this.place, this.generatedAt, this.officialUpdatedAt, this.officialPlace,
      this.sources, this.current, this.hourly, this.days);

  factory LocationForecast.fromJson(Map<String, dynamic> j) {
    if (j['schema_version'] != 1) throw const FormatException('Unsupported schema version');
    final op = j['official_place'];
    return LocationForecast(
      Place.fromJson({...(j['location'] as Map<String, dynamic>), 'generated_at': j['generated_at']}),
      DateTime.parse(j['generated_at'] as String),
      j['official_updated_at'] as String?,
      op is Map<String, dynamic>
          ? OfficialPlace(op['code'] as String, _names(op['names']), _d(op['distance_km']) ?? 0)
          : null,
      _list(j['sources'], Attribution.fromJson),
      j['current'] is Map<String, dynamic> ? HourPoint.fromJson(j['current']) : null,
      (j['hourly'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(HourPoint.fromJson)
          .whereType<HourPoint>()
          .toList(),
      _list(j['days'], Day.fromJson),
    );
  }

  bool get hasOfficial => sources.any((s) => s.id == 'inm');

  /// Day for a Tunisian calendar date (yyyy-mm-dd), or null if not covered.
  Day? dayFor(String date) {
    for (final d in days) {
      if (d.date == date) return d;
    }
    return null;
  }
}
