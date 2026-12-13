class CrossPhoto {
  const CrossPhoto({
    this.id,
    required this.photoPath,
    this.caption = '',
    this.isPrimary = false,
  });

  final int? id;
  final String photoPath;
  final String caption;
  final bool isPrimary;
}
