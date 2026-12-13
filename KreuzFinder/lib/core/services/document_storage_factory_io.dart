import 'document_storage_service.dart';
import 'local_document_storage_service.dart';

DocumentStorageService createDocumentStorageService() =>
    LocalDocumentStorageService();
