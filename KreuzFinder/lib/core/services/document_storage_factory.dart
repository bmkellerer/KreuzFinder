import 'document_storage_service.dart';
import 'document_storage_factory_stub.dart'
    if (dart.library.io) 'document_storage_factory_io.dart'
    if (dart.library.js_interop) 'document_storage_factory_web.dart'
    as implementation;

DocumentStorageService createDocumentStorageService() =>
    implementation.createDocumentStorageService();
