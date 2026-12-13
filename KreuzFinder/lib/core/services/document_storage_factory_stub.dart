import 'dart:typed_data';

import 'document_storage_service.dart';

DocumentStorageService createDocumentStorageService() =>
    _UnsupportedDocumentStorageService();

class _UnsupportedDocumentStorageService implements DocumentStorageService {
  Never _unsupported() => throw UnsupportedError(
    'Für diese Plattform ist kein Dokumentenspeicher konfiguriert.',
  );

  @override
  Future<void> deleteManagedDocument(String documentPath) async =>
      _unsupported();

  @override
  Future<void> exportFile({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async => _unsupported();

  @override
  Future<Uint8List?> loadDocument(String documentPath) async => _unsupported();

  @override
  Future<List<PickedDocumentFile>> pickDocuments() async => _unsupported();

  @override
  Future<String> saveDocument(PickedDocumentFile document) async =>
      _unsupported();
}
