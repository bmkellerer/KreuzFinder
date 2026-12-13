import '../../domain/entities/app_user.dart';
import '../../domain/entities/condition.dart';
import '../../domain/entities/cross_document.dart';
import '../../domain/entities/cross_photo.dart';
import '../../domain/entities/cross_record.dart';
import '../../domain/entities/history_entry.dart';
import '../../domain/entities/municipality.dart';
import '../../domain/repositories/cross_repository.dart';
import '../datasources/cross_local_data_source.dart';

class SqliteCrossRepository implements CrossRepository {
  const SqliteCrossRepository(this._dataSource);

  final CrossLocalDataSource _dataSource;

  @override
  Future<List<AppUser>> getUsers() => _dataSource.getUsers();

  @override
  Future<AppUser?> getUser(int id) => _dataSource.getUser(id);

  @override
  Future<AppUser?> authenticateUser({
    required String username,
    required String password,
  }) => _dataSource.authenticateUser(username: username, password: password);

  @override
  Future<AppUser> upsertCloudUser({
    required String supabaseUserId,
    required String email,
    required String fullName,
    required String role,
    String? privacyNoticeVersion,
    DateTime? privacyNoticeAcceptedAt,
  }) => _dataSource.upsertCloudUser(
    supabaseUserId: supabaseUserId,
    email: email,
    fullName: fullName,
    role: role,
    privacyNoticeVersion: privacyNoticeVersion,
    privacyNoticeAcceptedAt: privacyNoticeAcceptedAt,
  );

  @override
  Future<AppUser> ensureCloudOwner({
    required String supabaseUserId,
    required String fullName,
  }) => _dataSource.ensureCloudOwner(
    supabaseUserId: supabaseUserId,
    fullName: fullName,
  );

  @override
  Future<int> registerUser({
    required String username,
    required String fullName,
    required String password,
    required String privacyNoticeVersion,
    required DateTime privacyNoticeAcceptedAt,
  }) => _dataSource.registerUser(
    username: username,
    fullName: fullName,
    password: password,
    privacyNoticeVersion: privacyNoticeVersion,
    privacyNoticeAcceptedAt: privacyNoticeAcceptedAt,
  );

  @override
  Future<int> saveUser({
    int? id,
    required String username,
    required String fullName,
    required String role,
    String? password,
  }) => _dataSource.saveUser(
    id: id,
    username: username,
    fullName: fullName,
    role: role,
    password: password,
  );

  @override
  Future<void> acceptPrivacyNotice({
    required int userId,
    required String version,
    required DateTime acceptedAt,
  }) => _dataSource.acceptPrivacyNotice(
    userId: userId,
    version: version,
    acceptedAt: acceptedAt,
  );

  @override
  Future<void> deleteUser(int id) => _dataSource.deleteUser(id);

  @override
  Future<List<Condition>> getConditions() => _dataSource.getConditions();

  @override
  Future<void> saveCondition({
    int? id,
    required String name,
    required String color,
  }) => _dataSource.saveCondition(id: id, name: name, color: color);

  @override
  Future<void> deleteCondition(int id) => _dataSource.deleteCondition(id);

  @override
  Future<List<Municipality>> getMunicipalities() =>
      _dataSource.getMunicipalities();

  @override
  Future<void> saveMunicipality({
    String? previousName,
    required String name,
    required String district,
  }) => _dataSource.saveMunicipality(
    previousName: previousName,
    name: name,
    district: district,
  );

  @override
  Future<void> deleteMunicipality(String name) =>
      _dataSource.deleteMunicipality(name);

  @override
  Future<List<CrossRecord>> getCrosses() => _dataSource.getCrosses();

  @override
  Future<CrossRecord?> getCross(int id) => _dataSource.getCross(id);

  @override
  Future<CrossRecord?> getCrossByCloudId(String cloudId) =>
      _dataSource.getCrossByCloudId(cloudId);

  @override
  Future<CrossRecord> setCrossCloudIdentity({
    required int id,
    required String cloudId,
    required String cloudOwnerId,
  }) => _dataSource.setCrossCloudIdentity(
    id: id,
    cloudId: cloudId,
    cloudOwnerId: cloudOwnerId,
  );

  @override
  Future<void> setCrossCloudRevision({
    required int id,
    required int cloudRevision,
  }) => _dataSource.setCrossCloudRevision(
    id: id,
    cloudRevision: cloudRevision,
  );

  @override
  Future<int> applyCloudCross({
    required CrossRecord cross,
    required int cloudRevision,
  }) => _dataSource.applyCloudCross(
    cross: cross,
    cloudRevision: cloudRevision,
  );

  @override
  Future<List<HistoryEntry>> getHistoryEntries(int crossId) =>
      _dataSource.getHistoryEntries(crossId);

  @override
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
  }) => _dataSource.saveCross(
    id: id,
    cloudOwnerId: cloudOwnerId,
    title: title,
    description: description,
    type: type,
    municipality: municipality,
    conditionId: conditionId,
    latitude: latitude,
    longitude: longitude,
    userId: userId,
    photos: photos,
    constructionYear: constructionYear,
    material: material,
    inscription: inscription,
    caretaker: caretaker,
    notes: notes,
    lastRenovatedAt: lastRenovatedAt,
    documents: documents,
    altitude: altitude,
    gpsAccuracy: gpsAccuracy,
  );

  @override
  Future<void> deleteCross(int id) => _dataSource.deleteCross(id);
}
