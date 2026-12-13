import 'photo_storage_service.dart';
import 'photo_storage_factory_stub.dart'
    if (dart.library.io) 'photo_storage_factory_io.dart'
    if (dart.library.js_interop) 'photo_storage_factory_web.dart'
    as implementation;

PhotoStorageService createPhotoStorageService() =>
    implementation.createPhotoStorageService();
