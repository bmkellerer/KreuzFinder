import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:idb_shim/idb_browser.dart';
import 'package:path/path.dart' as p;
import 'package:universal_html/html.dart' as html;
import 'package:uuid/uuid.dart';

import 'document_storage_service.dart';

class WebDocumentStorageService implements DocumentStorageService {
  static const _databaseName = 'kreuzfinder_documents';
  static const _storeName = 'documents';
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
    final extension = p.extension(document.fileName).toLowerCase();
    final safeExtension = RegExp(r'^\.[a-z0-9]{1,8}$').hasMatch(extension)
        ? extension
        : '';
    final key = '${_uuid.v4()}$safeExtension';
    final database = await _openDatabase;
    final transaction = database.transaction(_storeName, idbModeReadWrite);
    await transaction.objectStore(_storeName).put(document.bytes, key);
    await transaction.completed;
    return key;
  }

  @override
  Future<Uint8List?> loadDocument(String documentPath) async {
    final database = await _openDatabase;
    final transaction = database.transaction(_storeName, idbModeReadOnly);
    final value = await transaction
        .objectStore(_storeName)
        .getObject(documentPath);
    await transaction.completed;
    return switch (value) {
      null => null,
      Uint8List bytes => bytes,
      List<int> bytes => Uint8List.fromList(bytes),
      _ => throw StateError(
        'Das gespeicherte Dokument hat ein ungültiges Format.',
      ),
    };
  }

  @override
  Future<void> deleteManagedDocument(String documentPath) async {
    final database = await _openDatabase;
    final transaction = database.transaction(_storeName, idbModeReadWrite);
    await transaction.objectStore(_storeName).delete(documentPath);
    await transaction.completed;
  }

  @override
  Future<void> exportFile({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    final blob = html.Blob([bytes], mimeType);
    final objectUrl = html.Url.createObjectUrlFromBlob(blob);
    final anchor = html.AnchorElement(href: objectUrl)
      ..download = _safeFileName(fileName)
      ..style.display = 'none';
    final body = html.document.body;
    if (body == null) {
      html.Url.revokeObjectUrl(objectUrl);
      throw StateError('Der Browser kann den Dateidownload nicht starten.');
    }
    body.append(anchor);
    anchor.click();
    anchor.remove();
    Future<void>.delayed(
      const Duration(seconds: 1),
      () => html.Url.revokeObjectUrl(objectUrl),
    );
  }

  String _safeFileName(String fileName) {
    final sanitized = fileName.replaceAll(RegExp(r'[/\\]'), '_').trim();
    return sanitized.isEmpty ? 'dokument' : sanitized;
  }
}
