// Map urls for the session screens (js maps.js mapsUrl / mapsDirUrl / hasPin). Kept here so bill does not import places_social.
library;

bool hasCourtPin(double? lat, double? lng) => lat != null && lng != null && lat.isFinite && lng.isFinite;

String courtMapUrl(double lat, double lng) =>
    'https://www.google.com/maps/search/?api=1&query=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';

String courtDirUrl(double lat, double lng) =>
    'https://www.google.com/maps/dir/?api=1&destination=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';
