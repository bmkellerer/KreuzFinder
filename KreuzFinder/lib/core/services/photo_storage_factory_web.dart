import 'photo_storage_service.dart';
import 'web_photo_storage_service.dart';

PhotoStorageService createPhotoStorageService() => WebPhotoStorageService();
