import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../models/forecast.dart';

class DataUnavailable implements Exception {
  final String reason; // not_configured | network | invalid
  DataUnavailable(this.reason);
  @override
  String toString() => 'DataUnavailable($reason)';
}

/// Loads the published JSON. Strategy: return the cached copy first (works
/// offline), then refresh from the network. Only JSON that parses is cached,
/// and an older file never replaces a newer cached one.
class ForecastRepository {
  final http.Client _client;
  ForecastRepository({http.Client? client}) : _client = client ?? http.Client();

  static const _kIndex = 'cache.index';
  static String _kLoc(String id) => 'cache.loc.$id';

  Future<String> _fetch(String path) async {
    if (useSample) return rootBundle.loadString('assets/sample/v1/$path');
    if (dataBaseUrl.isEmpty) throw DataUnavailable('not_configured');
    try {
      final r = await _client
          .get(Uri.parse('$dataBaseUrl/$path'), headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) throw DataUnavailable('network');
      return utf8.decode(r.bodyBytes);
    } on DataUnavailable {
      rethrow;
    } catch (_) {
      throw DataUnavailable('network');
    }
  }

  Future<ForecastIndex?> cachedIndex() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString(_kIndex);
    if (s == null) return null;
    try {
      return ForecastIndex.fromJson(jsonDecode(s));
    } catch (_) {
      return null;
    }
  }

  Future<LocationForecast?> cachedLocation(String id) async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString(_kLoc(id));
    if (s == null) return null;
    try {
      return LocationForecast.fromJson(jsonDecode(s));
    } catch (_) {
      return null;
    }
  }

  Future<ForecastIndex> fetchIndex() async {
    final body = await _fetch('index.json');
    final ForecastIndex idx;
    try {
      idx = ForecastIndex.fromJson(jsonDecode(body));
    } catch (_) {
      throw DataUnavailable('invalid');
    }
    final old = await cachedIndex();
    if (old == null || !idx.generatedAt.isBefore(old.generatedAt)) {
      (await SharedPreferences.getInstance()).setString(_kIndex, body);
    }
    return idx;
  }

  Future<LocationForecast> fetchLocation(String id) async {
    final body = await _fetch('locations/$id.json');
    final LocationForecast f;
    try {
      f = LocationForecast.fromJson(jsonDecode(body));
    } catch (_) {
      throw DataUnavailable('invalid');
    }
    final old = await cachedLocation(id);
    if (old != null && f.generatedAt.isBefore(old.generatedAt)) return old;
    (await SharedPreferences.getInstance()).setString(_kLoc(id), body);
    return f;
  }
}
