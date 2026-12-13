import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import 'photo_storage_service.dart';

PhotoStorageService createPhotoStorageService() =>
    _UnsupportedPhotoStorageService();

class _UnsupportedPhotoStorageService implements PhotoStorageService {
  @override
  Future<void> deleteManagedPhoto(String photoPath) {
    throw UnsupportedError(
      'Für diese Plattform ist kein Fotospeicher konfiguriert.',
    );
  }

  @override
  Future<List<XFile>> pickFromGallery() {
    throw UnsupportedError(
      'Für diese Plattform ist keine Galerie konfiguriert.',
    );
  }

  @override
  Future<String> saveImage(XFile image) {
    throw UnsupportedError(
      'Für diese Plattform ist kein Fotospeicher konfiguriert.',
    );
  }

  @override
  Future<Uint8List?> loadImage(String photoPath) {
    throw UnsupportedError(
      'Für diese Plattform ist kein Fotospeicher konfiguriert.',
    );
  }

  @override
  Future<XFile?> takePhoto() {
    throw UnsupportedError(
      'Für diese Plattform ist keine Kamera konfiguriert.',
    );
  }
}
