import 'condition.dart';
import 'cross_document.dart';
import 'cross_photo.dart';

class CrossRecord {
  const CrossRecord({
    required this.id,
    required this.title,
    required this.description,
    required this.type,
    required this.municipality,
    required this.condition,
    required this.latitude,
    required this.longitude,
    required this.createdAt,
    required this.updatedAt,
    required this.userId,
    required this.creatorName,
    required this.photos,
    this.municipalityId,
    this.notes,
    this.constructionYear,
    this.material,
    this.inscription,
    this.caretaker,
    this.lastRenovatedAt,
    this.altitude,
    this.gpsAccuracy,
    this.documents = const [],
    this.cloudId,
    this.cloudOwnerId,
    this.cloudRevision = 0,
  });

  final int id;
  final String title;
  final String description;
  final String type;
  final String municipality;
  final int? municipalityId;
  final Condition condition;
  final double latitude;
  final double longitude;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int userId;
  final String creatorName;
  final List<CrossPhoto> photos;
  final String? notes;
  final int? constructionYear;
  final String? material;
  final String? inscription;
  final String? caretaker;
  final DateTime? lastRenovatedAt;
  final double? altitude;
  final double? gpsAccuracy;
  final List<CrossDocument> documents;
  final String? cloudId;
  final String? cloudOwnerId;
  final int cloudRevision;

  int get photoCount => photos.length;
  CrossPhoto? get mainPhoto => photos.isEmpty
      ? null
      : photos.firstWhere(
          (photo) => photo.isPrimary,
          orElse: () => photos.first,
        );
}
