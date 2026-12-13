import 'dart:typed_data';

abstract interface class DocumentStorageService {
  Future<List<PickedDocumentFile>> pickDocuments();
  Future<String> saveDocument(PickedDocumentFile document);
  Future<Uint8List?> loadDocument(String documentPath);
  Future<void> deleteManagedDocument(String documentPath);
  Future<void> exportFile({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  });
}

class PickedDocumentFile {
  const PickedDocumentFile({
    required this.fileName,
    required this.mimeType,
    required this.bytes,
  });

  final String fileName;
  final String mimeType;
  final Uint8List bytes;
}

class DocumentStorageException implements Exception {
  const DocumentStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}

String mimeTypeForDocument(String fileName) {
  final extension = fileName.split('.').last.toLowerCase();
  return switch (extension) {
    'pdf' => 'application/pdf',
    'doc' => 'application/msword',
    'docx' =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'txt' => 'text/plain',
    _ => 'application/octet-stream',
  };
}
