class CrossDocument {
  const CrossDocument({
    this.id,
    required this.documentPath,
    required this.fileName,
    required this.mimeType,
    required this.createdAt,
  });

  final int? id;
  final String documentPath;
  final String fileName;
  final String mimeType;
  final DateTime createdAt;
}
