import 'document_storage_service.dart';
import 'web_document_storage_service.dart';

DocumentStorageService createDocumentStorageService() =>
    WebDocumentStorageService();
