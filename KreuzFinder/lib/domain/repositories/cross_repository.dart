import '../entities/app_user.dart';
import '../entities/condition.dart';
import '../entities/cross_document.dart';
import '../entities/cross_photo.dart';
import '../entities/cross_record.dart';
import '../entities/history_entry.dart';
import '../entities/municipality.dart';

abstract interface class CrossRepository {
  Future<List<AppUser>> getUsers();
  Future<AppUser?> getUser(int id);
  Future<AppUser?> authenticateUser({
    required String username,
    required String password,
  });
  Future<AppUser> upsertCloudUser({
    required String supabaseUserId,
    required String email,
    required String fullName,
    required String role,
    String? privacyNoticeVersion,
    DateTime? privacyNoticeAcceptedAt,
  });
  Future<AppUser> ensureCloudOwner({
    required String supabaseUserId,
    required String fullName,
  });
  Future<int> registerUser({
    required String username,
    required String fullName,
    required String password,
    required String privacyNoticeVersion,
    required DateTime privacyNoticeAcceptedAt,
  });
  Future<int> saveUser({
    int? id,
    required String username,
    required String fullName,
    required String role,
    String? password,
  });
  Future<void> acceptPrivacyNotice({
    required int userId,
    required String version,
    required DateTime acceptedAt,
  });
  Future<void> deleteUser(int id);

  Future<List<Condition>> getConditions();
  Future<void> saveCondition({
    int? id,
    required String name,
    required String color,
  });
  Future<void> deleteCondition(int id);
  Future<List<Municipality>> getMunicipalities();
  Future<void> saveMunicipality({
    String? previousName,
    required String name,
    required String district,
  });
  Future<void> deleteMunicipality(String name);
  Future<List<CrossRecord>> getCrosses();
  Future<CrossRecord?> getCross(int id);
  Future<CrossRecord?> getCrossByCloudId(String cloudId);
  Future<CrossRecord> setCrossCloudIdentity({
    required int id,
    required String cloudId,
    required String cloudOwnerId,
  });
  Future<void> setCrossCloudRevision({
    required int id,
    required int cloudRevision,
  });
  Future<int> applyCloudCross({
    required CrossRecord cross,
    required int cloudRevision,
  });
  Future<List<HistoryEntry>> getHistoryEntries(int crossId);
  Future<int> saveCross({
    int? id,
    String? cloudOwnerId,
    required String title,
    required String description,
    required String type,
    required String municipality,
    required int conditionId,
    required double latitude,
    required double longitude,
    required int userId,
    required List<CrossPhoto> photos,
    required int? constructionYear,
    required String? material,
    required String? inscription,
    required String? caretaker,
    required String? notes,
    required DateTime? lastRenovatedAt,
    required List<CrossDocument> documents,
    required double? altitude,
    required double? gpsAccuracy,
  });
  Future<void> deleteCross(int id);
}
