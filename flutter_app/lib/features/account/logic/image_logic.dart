/// js/storage.js: resize an image and keep it as a data URL (no Firebase Storage). Pure on bytes, so it is tested.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Firestore doc limit helper (rules: data < 900000 chars)
const int maxDataUrlChars = 900000;

String toDataUrl(Uint8List bytes, {String mime = 'image/jpeg'}) => 'data:$mime;base64,${base64Encode(bytes)}';

/// The bytes of "data:image/...;base64,xxx"; null for anything else
Uint8List? bytesFromDataUrl(String? url) {
  if (url == null || !url.startsWith('data:image/')) return null;
  final i = url.indexOf('base64,');
  if (i < 0) return null;
  try {
    return base64Decode(url.substring(i + 7));
  } catch (_) {
    return null;
  }
}

/// js resizeImageToDataUrl: longest side [maxSize], white background, JPEG 80. Throws FormatException when not an image.
String resizeToDataUrl(Uint8List bytes, int maxSize, {int quality = 80}) {
  final src = img.decodeImage(bytes);
  if (src == null) throw const FormatException('Could not open the image');
  final scale = maxSize / (src.width > src.height ? src.width : src.height);
  var out = src;
  if (scale < 1) {
    out = img.copyResize(src, width: (src.width * scale).round(), height: (src.height * scale).round());
  }
  return toDataUrl(Uint8List.fromList(img.encodeJpg(_flatten(out), quality: quality)));
}

/// js readAvatarImage: centre-cropped square, 256 px, JPEG 85
String avatarToDataUrl(Uint8List bytes) {
  final src = img.decodeImage(bytes);
  if (src == null) throw const FormatException('Could not open the image');
  final side = src.width < src.height ? src.width : src.height;
  final crop = img.copyCrop(src, x: (src.width - side) ~/ 2, y: (src.height - side) ~/ 2, width: side, height: side);
  final out = img.copyResize(crop, width: 256, height: 256);
  return toDataUrl(Uint8List.fromList(img.encodeJpg(_flatten(out), quality: 85)));
}

/// QR codes stay sharp enough to scan (js readQrImage)
String qrToDataUrl(Uint8List bytes) => resizeToDataUrl(bytes, 600);

img.Image _flatten(img.Image i) {
  if (!i.hasAlpha) return i;
  final bg = img.Image(width: i.width, height: i.height, numChannels: 3);
  img.fill(bg, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(bg, i);
  return bg;
}

/// js isImgRef
bool isImgRef(Object? v) => v is String && v.startsWith('img:');
