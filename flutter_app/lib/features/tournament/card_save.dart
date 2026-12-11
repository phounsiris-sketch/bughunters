/// "Save image" of the share cards: PNG into the phone gallery with gal (Android 10+ needs no permission, iOS add-only access)
library;

import 'package:flutter/foundation.dart';
import 'package:gal/gal.dart';

/// Test hook: replaces the gallery write
@visibleForTesting
Future<void> Function(Uint8List bytes, String name)? cardSaveOverride;

/// Saves [bytes] (PNG) to the gallery; true when saved, false when the user denied access or it failed
Future<bool> saveCardPng(Uint8List bytes) async {
  final name = 'godsmash-card-${DateTime.now().millisecondsSinceEpoch}.png';
  try {
    final o = cardSaveOverride;
    if (o != null) {
      await o(bytes, name);
      return true;
    }
    await Gal.putImageBytes(bytes, name: name);
    return true;
  } catch (_) {
    return false;
  }
}
