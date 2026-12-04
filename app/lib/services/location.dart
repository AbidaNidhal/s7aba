import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';

import '../models/forecast.dart';

double haversineKm(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dp = rad(lat2 - lat1), dl = rad(lon2 - lon1);
  final a = math.pow(math.sin(dp / 2), 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dl / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

class NearestPlace {
  final Place place;
  final double distanceKm;
  NearestPlace(this.place, this.distanceKm);
}

/// The forecast is computed for fixed points (governorate seats and major
/// towns). GPS only chooses the nearest point; the app shows the distance so
/// it never pretends to have a forecast for the exact position.
NearestPlace? nearest(double lat, double lon, List<Place> places) {
  NearestPlace? best;
  for (final p in places) {
    final d = haversineKm(lat, lon, p.lat, p.lon);
    if (best == null || d < best.distanceKm) best = NearestPlace(p, d);
  }
  return best;
}

/// Coarse, foreground-only position. Returns null if the user declines or
/// location is off: the app then keeps the manually chosen place.
Future<Position?> currentPosition() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
    return await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)),
    );
  } catch (_) {
    return null;
  }
}
