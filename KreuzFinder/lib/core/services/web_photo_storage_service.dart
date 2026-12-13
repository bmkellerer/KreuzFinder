import 'dart:typed_data';

import 'package:idb_shim/idb_browser.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import 'photo_image_compressor.dart';
import 'photo_storage_service.dart';

class WebPhotoStorageService implements PhotoStorageService {
  WebPhotoStorageService({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  static const _databaseName = 'kreuzfinder_photos';
  static const _storeName = 'photos';

  final ImagePicker _picker;
  final Uuid _uuid = const Uuid();
  Future<Database>? _database;

  Future<Database> get _openDatabase => _database ??= idbFactoryNative.open(
    _databaseName,
    version: 1,
    onUpgradeNeeded: (event) {
      if (!event.database.objectStoreNames.contains(_storeName)) {
        event.database.createObjectStore(_storeName);
      }
    },
  );

  @override
  Future<List<XFile>> pickFromGallery() {
    return _picker.pickMultiImage();
  }

  @override
  Future<XFile?> takePhoto() {
    return _picker.pickImage(source: ImageSource.camera);
  }

  @override
  Future<String> saveImage(XFile image) async {
    final originalBytes = await image.readAsBytes();
    final mimeType = image.mimeType?.toLowerCase();
    final extension = p.extension(image.name).toLowerCase();
    final isJpeg =
        mimeType == 'image/jpeg' ||
        mimeType == 'image/jpg' ||
        (mimeType == null && (extension == '.jpg' || extension == '.jpeg'));
    final storedBytes = isJpeg
        ? compressJpegForStorage(originalBytes)
        : originalBytes;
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
    final key = '${_uuid.v4()}_$timestamp$safeExtension';
    final database = await _openDatabase;
    final transaction = database.transaction(_storeName, idbModeReadWrite);
    await transaction.objectStore(_storeName).put(storedBytes, key);
    await transaction.completed;
    return key;
  }

  @override
  Future<Uint8List?> loadImage(String photoPath) async {
    final database = await _openDatabase;
    final transaction = database.transaction(_storeName, idbModeReadOnly);
    final value = await transaction
        .objectStore(_storeName)
        .getObject(photoPath);
    await transaction.completed;
    return switch (value) {
      null => null,
      Uint8List bytes => bytes,
      List<int> bytes => Uint8List.fromList(bytes),
      _ => throw StateError('Das gespeicherte Foto hat ein ungültiges Format.'),
    };
  }

  @override
  Future<void> deleteManagedPhoto(String photoPath) async {
    final database = await _openDatabase;
    final transaction = database.transaction(_storeName, idbModeReadWrite);
    await transaction.objectStore(_storeName).delete(photoPath);
    await transaction.completed;
  }
}
