import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import 'document_storage_service.dart';

class LocalDocumentStorageService implements DocumentStorageService {
  LocalDocumentStorageService();

  static const _allowedExtensions = [
    'pdf',
    'doc',
    'docx',
    'jpg',
    'jpeg',
    'png',
    'txt',
  ];

  final Uuid _uuid = const Uuid();

  @override
  Future<List<PickedDocumentFile>> pickDocuments() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Historische Dokumente auswählen',
      type: FileType.custom,
      allowedExtensions: _allowedExtensions,
    );
    return Future.wait(
      files.map((file) async {
        final bytes = await file.readAsBytes();
        return PickedDocumentFile(
          fileName: _safeFileName(file.name),
          mimeType: mimeTypeForDocument(file.name),
          bytes: bytes,
        );
      }),
    );
  }

  @override
  Future<String> saveDocument(PickedDocumentFile document) async {
    final directory = await _documentsDirectory();
    final extension = p.extension(document.fileName).toLowerCase();
    final safeExtension = RegExp(r'^\.[a-z0-9]{1,8}$').hasMatch(extension)
        ? extension
        : '';
    final path = p.join(directory.path, '${_uuid.v4()}$safeExtension');
    try {
      await File(path).writeAsBytes(document.bytes, flush: true);
    } on FileSystemException catch (error) {
      throw DocumentStorageException(
        'Dokument konnte nicht gespeichert werden: ${error.message}',
      );
    }
    return path;
  }

  @override
  Future<Uint8List?> loadDocument(String documentPath) async {
    final file = File(documentPath);
    if (!await file.exists()) return null;
    try {
      return await file.readAsBytes();
    } on FileSystemException catch (error) {
      throw DocumentStorageException(
        'Dokument konnte nicht gelesen werden: ${error.message}',
      );
    }
  }

  @override
  Future<void> deleteManagedDocument(String documentPath) async {
    final directory = await _documentsDirectory();
    final normalizedDirectory = p.normalize(directory.path);
    final normalizedDocument = p.normalize(documentPath);
    if (p.dirname(normalizedDocument) != normalizedDirectory) return;
    try {
      final file = File(normalizedDocument);
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error) {
      throw DocumentStorageException(
        'Dokument konnte nicht gelöscht werden: ${error.message}',
      );
    }
  }

  @override
  Future<void> exportFile({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            name: _safeFileName(fileName),
            mimeType: mimeType,
          ),
        ],
        fileNameOverrides: [_safeFileName(fileName)],
        subject: fileName,
      ),
    );
  }

  Future<Directory> _documentsDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'appdata', 'documents'));
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory;
  }

  String _safeFileName(String fileName) {
    final sanitized = fileName.replaceAll(RegExp(r'[/\\]'), '_').trim();
    return sanitized.isEmpty ? 'dokument' : sanitized;
  }
}
