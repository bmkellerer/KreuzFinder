import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/document_storage_service.dart';
import '../core/services/photo_storage_service.dart';
import 'app_controller.dart';

final appControllerProvider = ChangeNotifierProvider<AppController>((ref) {
  throw StateError('Der AppController wurde nicht eingerichtet.');
});

final photoStorageProvider = Provider<PhotoStorageService>((ref) {
  throw StateError('Der Fotospeicher wurde nicht eingerichtet.');
});

final documentStorageProvider = Provider<DocumentStorageService>((ref) {
  throw StateError('Der Dokumentenspeicher wurde nicht eingerichtet.');
});
