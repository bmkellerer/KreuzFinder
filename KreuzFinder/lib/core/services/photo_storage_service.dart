import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

abstract interface class PhotoStorageService {
  Future<List<XFile>> pickFromGallery();
  Future<XFile?> takePhoto();
  Future<String> saveImage(XFile image);
  Future<Uint8List?> loadImage(String photoPath);
  Future<void> deleteManagedPhoto(String photoPath);
}

class PhotoStorageException implements Exception {
  const PhotoStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}
