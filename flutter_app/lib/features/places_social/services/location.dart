import 'package:geolocator/geolocator.dart';

import '../logic/geo.dart';

/// "Where am I" once: null when location is off or refused (screens degrade: no distance, no nearest-first).
/// Asked only when a screen needs it (the web asks once on the Public tab). Low accuracy is enough for "nearest court".
Future<LatLngPoint?> locateMe({bool precise = false}) async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
    final last = precise ? null : await Geolocator.getLastKnownPosition();
    final p = last ??
        await Geolocator.getCurrentPosition(
          locationSettings: LocationSettings(accuracy: precise ? LocationAccuracy.high : LocationAccuracy.medium, timeLimit: const Duration(seconds: 12)),
        );
    return LatLngPoint(p.latitude, p.longitude);
  } catch (_) {
    return null;
  }
}
