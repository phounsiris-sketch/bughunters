import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// Seam over image_picker (tests give a fake). Picks one image from the gallery (or camera) as bytes; null = cancelled.
abstract class PhotoPicker {
  Future<Uint8List?> pick({bool camera = false});
}

class DevicePhotoPicker implements PhotoPicker {
  final ImagePicker _p = ImagePicker();
  @override
  Future<Uint8List?> pick({bool camera = false}) async {
    final f = await _p.pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: 2000, imageQuality: 90);
    return f?.readAsBytes();
  }
}

final photoPickerProvider = Provider<PhotoPicker>((ref) => DevicePhotoPicker());
