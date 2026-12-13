import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'photo_storage_service.dart';

class LocalPhotoStorageService implements PhotoStorageService {
  LocalPhotoStorageService({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;
  final Uuid _uuid = const Uuid();

  @override
  Future<List<XFile>> pickFromGallery() {
    return _picker.pickMultiImage(imageQuality: 88, maxWidth: 2400);
  }

  @override
  Future<XFile?> takePhoto() {
    return _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 88,
      maxWidth: 2400,
    );
  }

  @override
  Future<String> saveImage(XFile image) async {
    final directory = await _photosDirectory();
    final extension = p.extension(image.name).toLowerCase();
    final safeExtension = RegExp(r'^\.[a-z0-9]{1,5}$').hasMatch(extension)
        ? extension
        : '.jpg';
    final now = DateTime.now();
    final timestamp =
        '${now.year.toString().padLeft(4, '0')}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';
    final filename = '${_uuid.v4()}_$timestamp$safeExtension';
    final destination = File(p.join(directory.path, filename));
    await destination.writeAsBytes(await image.readAsBytes(), flush: true);
    return destination.path;
  }

  @override
  Future<Uint8List?> loadImage(String photoPath) async {
    final file = File(photoPath);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  @override
  Future<void> deleteManagedPhoto(String photoPath) async {
    final directory = await _photosDirectory();
    final normalizedDirectory = p.normalize(directory.path);
    final normalizedPhoto = p.normalize(photoPath);
    if (p.dirname(normalizedPhoto) != normalizedDirectory) return;
    final file = File(normalizedPhoto);
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error) {
      throw PhotoStorageException(
        'Fotodatei konnte nicht gelöscht werden: ${error.message}',
      );
    }
  }

  Future<Directory> _photosDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'appdata', 'photos'));
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory;
  }
}
