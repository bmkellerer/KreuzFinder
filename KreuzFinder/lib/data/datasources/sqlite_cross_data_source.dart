import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/app_user.dart';
import '../../domain/entities/condition.dart';
import '../../domain/entities/cross_document.dart';
import '../../domain/entities/cross_photo.dart';
import '../../domain/entities/cross_record.dart';
import '../../domain/entities/history_entry.dart';
import '../../domain/entities/municipality.dart';
import 'cross_local_data_source.dart';
import '../database/app_database.dart';
import '../../core/services/password_service.dart';

class SqliteCrossDataSource implements CrossLocalDataSource {
  SqliteCrossDataSource(this._database);

  static const _uuid = Uuid();
  final AppDatabase _database;

  @override
  Future<List<AppUser>> getUsers() async {
    final rows = await (await _database.database).query(
      'Users',
      orderBy: 'fullname COLLATE NOCASE',
    );
    return rows.map(_userFromRow).toList();
  }

  @override
  Future<AppUser?> getUser(int id) async {
    final rows = await (await _database.database).query(
      'Users',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _userFromRow(rows.first);
  }

  @override
  Future<AppUser?> authenticateUser({
    required String username,
    required String password,
  }) async {
    final rows = await (await _database.database).query(
      'Users',
      where: 'username = ? COLLATE NOCASE',
      whereArgs: [username.trim()],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final salt = row['passwordSalt'] as String?;
    final hash = row['passwordHash'] as String?;
    if (salt == null || hash == null) return null;
    const passwordService = PasswordService();
    if (!passwordService.verifyPassword(password, salt, hash)) return null;
    return _userFromRow(row);
  }

  @override
  Future<AppUser> upsertCloudUser({
    required String supabaseUserId,
    required String email,
    required String fullName,
    required String role,
    String? privacyNoticeVersion,
    DateTime? privacyNoticeAcceptedAt,
  }) async {
    if (supabaseUserId.trim().isEmpty ||
        email.trim().isEmpty ||
        fullName.trim().isEmpty ||
        (role != 'user' && role != 'admin')) {
      throw ArgumentError('Das Supabase-Benutzerprofil ist ungültig.');
    }

    final db = await _database.database;
    final existing = await db.query(
      'Users',
      where: 'supabaseUserId = ?',
      whereArgs: [supabaseUserId],
      limit: 1,
    );
    final values = <String, Object?>{
      'email': email.trim(),
      'fullname': fullName.trim(),
      'role': role,
    };
    if (privacyNoticeVersion != null && privacyNoticeAcceptedAt != null) {
      values['privacyNoticeVersion'] = privacyNoticeVersion;
      values['privacyNoticeAcceptedAt'] = privacyNoticeAcceptedAt
          .toIso8601String();
    }

    if (existing.isNotEmpty) {
      final id = existing.first['id'] as int;
      await db.update('Users', values, where: 'id = ?', whereArgs: [id]);
      final updated = await db.query(
        'Users',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      return _userFromRow(updated.single);
    }

    if (role == 'admin') {
      final localAdmin = await db.query(
        'Users',
        where:
            'username = ? COLLATE NOCASE '
            'AND role = ? AND supabaseUserId IS NULL',
        whereArgs: ['admin', 'admin'],
        limit: 1,
      );
      if (localAdmin.isNotEmpty) {
        final id = localAdmin.first['id'] as int;
        await db.update(
          'Users',
          {...values, 'supabaseUserId': supabaseUserId},
          where: 'id = ?',
          whereArgs: [id],
        );
        final updated = await db.query(
          'Users',
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        return _userFromRow(updated.single);
      }
    }

    final secureRandom = math.Random.secure();
    const characters =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!@#%';
    final localOnlyPassword = List.generate(
      64,
      (_) => characters[secureRandom.nextInt(characters.length)],
    ).join();
    const passwordService = PasswordService();
    final salt = passwordService.createSalt();
    final localId = await db.insert('Users', {
      ...values,
      'username': 'cloud-${supabaseUserId.toLowerCase()}',
      'passwordSalt': salt,
      'passwordHash': passwordService.hashPassword(localOnlyPassword, salt),
      'supabaseUserId': supabaseUserId,
      'privacyNoticeVersion': privacyNoticeVersion,
      'privacyNoticeAcceptedAt': privacyNoticeAcceptedAt?.toIso8601String(),
      'createdAt': DateTime.now().toIso8601String(),
    });
    final created = await db.query(
      'Users',
      where: 'id = ?',
      whereArgs: [localId],
      limit: 1,
    );
    return _userFromRow(created.single);
  }

  @override
  Future<AppUser> ensureCloudOwner({
    required String supabaseUserId,
    required String fullName,
  }) async {
    final normalizedId = supabaseUserId.trim();
    final normalizedName = fullName.trim();
    if (normalizedId.isEmpty || normalizedName.isEmpty) {
      throw ArgumentError('Die Cloud-Eigentümerdaten sind ungültig.');
    }

    final db = await _database.database;
    final existing = await db.query(
      'Users',
      where: 'supabaseUserId = ?',
      whereArgs: [normalizedId],
      limit: 1,
    );
    if (existing.isNotEmpty) return _userFromRow(existing.single);

    final secureRandom = math.Random.secure();
    const characters =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!@#%';
    final localOnlyPassword = List.generate(
      64,
      (_) => characters[secureRandom.nextInt(characters.length)],
    ).join();
    const passwordService = PasswordService();
    final salt = passwordService.createSalt();
    final id = await db.insert('Users', {
      'username': 'cloud-${normalizedId.toLowerCase()}',
      'fullname': normalizedName,
      'role': 'user',
      'passwordSalt': salt,
      'passwordHash': passwordService.hashPassword(localOnlyPassword, salt),
      'supabaseUserId': normalizedId,
      'createdAt': DateTime.now().toIso8601String(),
    });
    final created = await db.query(
      'Users',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return _userFromRow(created.single);
  }

  @override
  Future<int> registerUser({
    required String username,
    required String fullName,
    required String password,
    required String privacyNoticeVersion,
    required DateTime privacyNoticeAcceptedAt,
  }) async {
    final normalizedUsername = username.trim();
    final normalizedFullName = fullName.trim();
    if (normalizedUsername.isEmpty || normalizedFullName.isEmpty) {
      throw ArgumentError(
        'Benutzername und vollständiger Name sind erforderlich.',
      );
    }
    if (password.length < 8) {
      throw ArgumentError('Das Passwort muss mindestens 8 Zeichen lang sein.');
    }

    final db = await _database.database;
    final duplicate = await db.query(
      'Users',
      columns: ['id'],
      where: 'username = ? COLLATE NOCASE',
      whereArgs: [normalizedUsername],
      limit: 1,
    );
    if (duplicate.isNotEmpty) {
      throw StateError('Dieser Benutzername ist bereits vergeben.');
    }

    const passwordService = PasswordService();
    final salt = passwordService.createSalt();
    return db.insert('Users', {
      'username': normalizedUsername,
      'fullname': normalizedFullName,
      'role': 'user',
      'passwordSalt': salt,
      'passwordHash': passwordService.hashPassword(password, salt),
      'privacyNoticeVersion': privacyNoticeVersion,
      'privacyNoticeAcceptedAt': privacyNoticeAcceptedAt.toIso8601String(),
      'createdAt': DateTime.now().toIso8601String(),
    });
  }

  @override
  Future<int> saveUser({
    int? id,
    required String username,
    required String fullName,
    required String role,
    String? password,
  }) async {
    final db = await _database.database;
    final duplicateQuery = id == null
        ? 'username = ? COLLATE NOCASE'
        : 'username = ? COLLATE NOCASE AND id != ?';
    final duplicate = await db.query(
      'Users',
      columns: ['id'],
      where: duplicateQuery,
      whereArgs: id == null ? [username.trim()] : [username.trim(), id],
      limit: 1,
    );
    if (duplicate.isNotEmpty) {
      throw StateError('Dieser Benutzername ist bereits vergeben.');
    }
    final values = {
      'username': username.trim(),
      'fullname': fullName.trim(),
      'role': role,
    };
    if (id == null) {
      const passwordService = PasswordService();
      final salt = passwordService.createSalt();
      values['passwordSalt'] = salt;
      values['passwordHash'] = passwordService.hashPassword(password!, salt);
      return db.insert('Users', {
        ...values,
        'createdAt': DateTime.now().toIso8601String(),
      });
    }
    if (password != null && password.isNotEmpty) {
      const passwordService = PasswordService();
      final salt = passwordService.createSalt();
      values['passwordSalt'] = salt;
      values['passwordHash'] = passwordService.hashPassword(password, salt);
    }
    final existing = await db.query(
      'Users',
      columns: ['role'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (existing.isNotEmpty &&
        existing.first['role'] == 'admin' &&
        role != 'admin') {
      final administrators = await db.query(
        'Users',
        columns: ['id'],
        where: 'role = ?',
        whereArgs: ['admin'],
      );
      if (administrators.length <= 1) {
        throw StateError('Mindestens ein Administrator muss bestehen bleiben.');
      }
    }
    await db.update('Users', values, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  @override
  Future<void> acceptPrivacyNotice({
    required int userId,
    required String version,
    required DateTime acceptedAt,
  }) async {
    final updated = await (await _database.database).update(
      'Users',
      {
        'privacyNoticeVersion': version,
        'privacyNoticeAcceptedAt': acceptedAt.toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [userId],
    );
    if (updated != 1) {
      throw StateError(
        'Das Benutzerkonto für die Bestätigung wurde nicht gefunden.',
      );
    }
  }

  @override
  Future<void> deleteUser(int id) async {
    final db = await _database.database;
    final users = await db.query('Users', where: 'id = ?', whereArgs: [id]);
    if (users.isEmpty) return;
    if (users.first['role'] == 'admin') {
      final administrators = await db.query(
        'Users',
        columns: ['id'],
        where: 'role = ?',
        whereArgs: ['admin'],
      );
      if (administrators.length <= 1) {
        throw StateError('Mindestens ein Administrator muss bestehen bleiben.');
      }
    }
    final crosses = await db.query(
      'Crosses',
      where: 'userId = ?',
      whereArgs: [id],
    );
    if (crosses.isNotEmpty) {
      throw StateError(
        'Benutzer mit erfassten Kreuzen können nicht gelöscht werden.',
      );
    }
    await db.delete('Users', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<List<Condition>> getConditions() async {
    final rows = await (await _database.database).query(
      'Conditions',
      orderBy: 'id',
    );
    return rows
        .map(
          (row) => Condition(
            id: row['id'] as int,
            name: row['name'] as String,
            color: row['color'] as String,
          ),
        )
        .toList();
  }

  @override
  Future<void> saveCondition({
    int? id,
    required String name,
    required String color,
  }) async {
    final db = await _database.database;
    final values = {'name': name.trim(), 'color': color.toUpperCase()};
    if (id == null) {
      await db.insert('Conditions', values);
      return;
    }
    await db.update('Conditions', values, where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> deleteCondition(int id) async {
    final db = await _database.database;
    final used = await db.query(
      'Crosses',
      columns: ['id'],
      where: 'conditionId = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (used.isNotEmpty) {
      throw StateError('Dieser Zustand wird von erfassten Kreuzen verwendet.');
    }
    final conditions = await db.query('Conditions', columns: ['id']);
    if (conditions.length <= 1) {
      throw StateError('Mindestens ein Zustand muss bestehen bleiben.');
    }
    await db.delete('Conditions', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<List<Municipality>> getMunicipalities() async {
    final rows = await (await _database.database).query(
      'Municipalities',
      orderBy: 'name COLLATE NOCASE',
    );
    return rows
        .map(
          (row) => Municipality(
            name: row['name'] as String,
            district: row['district'] as String,
          ),
        )
        .toList();
  }

  @override
  Future<void> saveMunicipality({
    String? previousName,
    required String name,
    required String district,
  }) async {
    final db = await _database.database;
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) {
      throw ArgumentError('Der Gemeindename darf nicht leer sein.');
    }
    if (previousName == null) {
      await db.insert('Municipalities', {
        'name': normalizedName,
        'district': district.trim(),
      });
      return;
    }
    await db.transaction((transaction) async {
      final used = await transaction.query(
        'Crosses',
        columns: ['id'],
        where: 'municipality = ? COLLATE NOCASE',
        whereArgs: [previousName],
        limit: 1,
      );
      if (used.isNotEmpty) {
        await transaction.rawUpdate(
          'UPDATE Crosses SET municipality = ? WHERE municipality = ? COLLATE NOCASE',
          [normalizedName, previousName],
        );
      }
      await transaction.update(
        'Municipalities',
        {'name': normalizedName, 'district': district.trim()},
        where: 'name = ? COLLATE NOCASE',
        whereArgs: [previousName],
      );
    });
  }

  @override
  Future<void> deleteMunicipality(String name) async {
    final db = await _database.database;
    final used = await db.query(
      'Crosses',
      columns: ['id'],
      where: 'municipality = ? COLLATE NOCASE',
      whereArgs: [name],
      limit: 1,
    );
    if (used.isNotEmpty) {
      throw StateError('Diese Gemeinde wird von erfassten Kreuzen verwendet.');
    }
    await db.delete(
      'Municipalities',
      where: 'name = ? COLLATE NOCASE',
      whereArgs: [name],
    );
  }

  @override
  Future<List<CrossRecord>> getCrosses() async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT Crosses.*, Conditions.name AS conditionName,
             Conditions.color AS conditionColor, Users.fullname AS creatorName
      FROM Crosses
      JOIN Conditions ON Conditions.id = Crosses.conditionId
      JOIN Users ON Users.id = Crosses.userId
      ORDER BY Crosses.createdAt DESC
    ''');
    return _recordsFromRows(db, rows);
  }

  @override
  Future<CrossRecord?> getCross(int id) async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      '''
      SELECT Crosses.*, Conditions.name AS conditionName,
             Conditions.color AS conditionColor, Users.fullname AS creatorName
      FROM Crosses
      JOIN Conditions ON Conditions.id = Crosses.conditionId
      JOIN Users ON Users.id = Crosses.userId
      WHERE Crosses.id = ?
    ''',
      [id],
    );
    if (rows.isEmpty) return null;
    return (await _recordsFromRows(db, rows)).first;
  }

  @override
  Future<CrossRecord?> getCrossByCloudId(String cloudId) async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      '''
      SELECT Crosses.*, Conditions.name AS conditionName,
             Conditions.color AS conditionColor, Users.fullname AS creatorName
      FROM Crosses
      JOIN Conditions ON Conditions.id = Crosses.conditionId
      JOIN Users ON Users.id = Crosses.userId
      WHERE Crosses.cloudId = ?
      ''',
      [cloudId],
    );
    if (rows.isEmpty) return null;
    return (await _recordsFromRows(db, rows)).single;
  }

  @override
  Future<CrossRecord> setCrossCloudIdentity({
    required int id,
    required String cloudId,
    required String cloudOwnerId,
  }) async {
    final db = await _database.database;
    final updated = await db.update(
      'Crosses',
      {'cloudId': cloudId, 'cloudOwnerId': cloudOwnerId},
      where: 'id = ? AND (cloudId IS NULL OR cloudId = ?) '
          'AND cloudOwnerId IS NULL',
      whereArgs: [id, cloudId],
    );
    if (updated != 1) {
      final existing = await getCross(id);
      if (existing?.cloudId == cloudId &&
          existing?.cloudOwnerId == cloudOwnerId) {
        return existing!;
      }
      throw StateError(
        'Die Cloud-ID des Kreuzes konnte nicht gesetzt werden.',
      );
    }
    final cross = await getCross(id);
    if (cross == null) {
      throw StateError('Das Kreuz für die Cloud-Synchronisierung fehlt.');
    }
    return cross;
  }

  @override
  Future<void> setCrossCloudRevision({
    required int id,
    required int cloudRevision,
  }) async {
    final updated = await (await _database.database).update(
      'Crosses',
      {'cloudRevision': cloudRevision},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated != 1) {
      throw StateError('Die lokale Cloud-Version konnte nicht aktualisiert werden.');
    }
  }

  @override
  Future<int> applyCloudCross({
    required CrossRecord cross,
    required int cloudRevision,
  }) async {
    final cloudId = cross.cloudId;
    final cloudOwnerId = cross.cloudOwnerId;
    if (cloudId == null || cloudOwnerId == null) {
      throw ArgumentError('Cloud-ID und Cloud-Eigentümer sind erforderlich.');
    }

    final db = await _database.database;
    return db.transaction((transaction) async {
      await transaction.insert('Municipalities', {
        'name': cross.municipality,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      final municipality = await transaction.query(
        'Municipalities',
        columns: ['id'],
        where: 'name = ? COLLATE NOCASE',
        whereArgs: [cross.municipality],
        limit: 1,
      );
      if (municipality.isEmpty) {
        throw StateError('Die Gemeinde des Cloud-Kreuzes konnte nicht angelegt werden.');
      }

      final existing = await transaction.query(
        'Crosses',
        columns: ['id'],
        where: 'cloudId = ?',
        whereArgs: [cloudId],
        limit: 1,
      );
      final values = <String, Object?>{
        'title': cross.title,
        'description': cross.description,
        'notes': cross.notes ?? '',
        'type': cross.type,
        'municipality': cross.municipality,
        'municipalityId': municipality.single['id'],
        'conditionId': cross.condition.id,
        'latitude': cross.latitude,
        'longitude': cross.longitude,
        'createdAt': cross.createdAt.toIso8601String(),
        'updatedAt': cross.updatedAt.toIso8601String(),
        'userId': cross.userId,
        'constructionYear': cross.constructionYear,
        'material': cross.material,
        'inscription': cross.inscription,
        'caretaker': cross.caretaker,
        'lastRenovatedAt': cross.lastRenovatedAt?.toIso8601String(),
        'altitude': cross.altitude,
        'gpsAccuracy': cross.gpsAccuracy,
        'cloudId': cloudId,
        'cloudOwnerId': cloudOwnerId,
        'cloudRevision': cloudRevision,
      };
      if (existing.isEmpty) {
        return transaction.insert('Crosses', values);
      }
      final id = existing.single['id'] as int;
      final updated = await transaction.update(
        'Crosses',
        values,
        where: 'id = ?',
        whereArgs: [id],
      );
      if (updated != 1) {
        throw StateError('Das lokale Cloud-Kreuz konnte nicht aktualisiert werden.');
      }
      return id;
    });
  }

  @override
  Future<List<HistoryEntry>> getHistoryEntries(int crossId) async {
    final rows = await (await _database.database).rawQuery(
      '''
      SELECT HistoryEntries.*, Users.fullname AS userName
      FROM HistoryEntries
      JOIN Users ON Users.id = HistoryEntries.userId
      WHERE crossId = ?
      ORDER BY createdAt DESC, id DESC
      ''',
      [crossId],
    );
    return rows
        .map(
          (row) => HistoryEntry(
            id: row['id'] as int,
            crossId: row['crossId'] as int,
            action: row['action'] as String,
            oldValue: row['oldValue'] as String?,
            newValue: row['newValue'] as String?,
            userId: row['userId'] as int,
            userName: row['userName'] as String,
            createdAt: DateTime.parse(row['createdAt'] as String),
          ),
        )
        .toList();
  }

  Future<List<CrossRecord>> _recordsFromRows(
    Database db,
    List<Map<String, Object?>> rows,
  ) async {
    final records = <CrossRecord>[];
    for (final row in rows) {
      final photoRows = await db.query(
        'Photos',
        where: 'crossId = ?',
        whereArgs: [row['id']],
        orderBy: 'sortOrder, id',
      );
      final documentRows = await db.query(
        'Documents',
        where: 'crossId = ?',
        whereArgs: [row['id']],
        orderBy: 'id',
      );
      records.add(
        CrossRecord(
          id: row['id'] as int,
          title: row['title'] as String,
          description: row['description'] as String,
          notes: row['notes'] as String?,
          type: row['type'] as String,
          municipality: row['municipality'] as String,
          municipalityId: row['municipalityId'] as int?,
          condition: Condition(
            id: row['conditionId'] as int,
            name: row['conditionName'] as String,
            color: row['conditionColor'] as String,
          ),
          latitude: (row['latitude'] as num).toDouble(),
          longitude: (row['longitude'] as num).toDouble(),
          createdAt: DateTime.parse(row['createdAt'] as String),
          updatedAt: DateTime.parse(row['updatedAt'] as String),
          userId: row['userId'] as int,
          creatorName: row['creatorName'] as String,
          constructionYear: row['constructionYear'] as int?,
          material: row['material'] as String?,
          inscription: row['inscription'] as String?,
          caretaker: row['caretaker'] as String?,
          lastRenovatedAt: row['lastRenovatedAt'] == null
              ? null
              : DateTime.parse(row['lastRenovatedAt'] as String),
          altitude: (row['altitude'] as num?)?.toDouble(),
          gpsAccuracy: (row['gpsAccuracy'] as num?)?.toDouble(),
          cloudId: row['cloudId'] as String?,
          cloudOwnerId: row['cloudOwnerId'] as String?,
          cloudRevision: (row['cloudRevision'] as num?)?.toInt() ?? 0,
          photos: photoRows
              .map(
                (photo) => CrossPhoto(
                  id: photo['id'] as int,
                  photoPath: photo['photoPath'] as String,
                  caption: photo['caption'] as String,
                  isPrimary: photo['isPrimary'] == 1,
                ),
              )
              .toList(),
          documents: documentRows
              .map(
                (document) => CrossDocument(
                  id: document['id'] as int,
                  documentPath: document['documentPath'] as String,
                  fileName: document['fileName'] as String,
                  mimeType: document['mimeType'] as String,
                  createdAt: DateTime.parse(document['createdAt'] as String),
                ),
              )
              .toList(),
        ),
      );
    }
    return records;
  }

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
  }) async {
    final db = await _database.database;
    final now = DateTime.now().toIso8601String();
    return db.transaction((transaction) async {
      final municipalityName = municipality.trim();
      int? municipalityId;
      if (municipalityName.isNotEmpty) {
        await transaction.insert('Municipalities', {
          'name': municipalityName,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        final municipalityRows = await transaction.query(
          'Municipalities',
          columns: ['id'],
          where: 'name = ? COLLATE NOCASE',
          whereArgs: [municipalityName],
          limit: 1,
        );
        if (municipalityRows.isEmpty) {
          throw StateError('Die Gemeinde konnte nicht gespeichert werden.');
        }
        municipalityId = municipalityRows.first['id'] as int;
      }
      final values = {
        'title': title.trim(),
        'description': description.trim(),
        'notes': notes?.trim() ?? '',
        'type': type,
        'municipality': municipalityName,
        'municipalityId': municipalityId,
        'conditionId': conditionId,
        'latitude': latitude,
        'longitude': longitude,
        'updatedAt': now,
        'constructionYear': constructionYear,
        'material': material,
        'inscription': inscription,
        'caretaker': caretaker,
        'lastRenovatedAt': lastRenovatedAt?.toIso8601String(),
        'altitude': altitude,
        'gpsAccuracy': gpsAccuracy,
      };
      final oldRows = id == null
          ? const <Map<String, Object?>>[]
          : await transaction.query(
              'Crosses',
              where: 'id = ?',
              whereArgs: [id],
              limit: 1,
            );
      if (id != null && oldRows.isEmpty) {
        throw StateError('Das zu bearbeitende Kreuz existiert nicht mehr.');
      }
      final oldValues = oldRows.isEmpty ? null : oldRows.first;
      final crossId =
          id ??
          await transaction.insert('Crosses', {
            ...values,
            'createdAt': now,
            'userId': userId,
            'cloudId': _uuid.v4(),
            'cloudOwnerId': cloudOwnerId,
            'cloudRevision': 0,
          });
      final photoCreatedAt = <int, String>{};
      final documentCreatedAt = <int, String>{};
      final oldPhotos = <String, Map<String, Object?>>{};
      final oldDocuments = <String, Map<String, Object?>>{};
      final requestedPrimaryIndex = photos.indexWhere(
        (photo) => photo.isPrimary,
      );
      final primaryIndex = requestedPrimaryIndex < 0
          ? 0
          : requestedPrimaryIndex;
      if (id != null) {
        final updated = await transaction.update(
          'Crosses',
          values,
          where: 'id = ?',
          whereArgs: [id],
        );
        if (updated != 1) {
          throw StateError('Das zu bearbeitende Kreuz existiert nicht mehr.');
        }
        final existingPhotos = await transaction.query(
          'Photos',
          columns: ['id', 'createdAt', 'photoPath', 'caption'],
          where: 'crossId = ?',
          whereArgs: [id],
        );
        for (final photo in existingPhotos) {
          photoCreatedAt[photo['id'] as int] = photo['createdAt'] as String;
          oldPhotos[photo['photoPath'] as String] = photo;
        }
        final existingDocuments = await transaction.query(
          'Documents',
          columns: ['id', 'createdAt', 'documentPath', 'fileName'],
          where: 'crossId = ?',
          whereArgs: [id],
        );
        for (final document in existingDocuments) {
          documentCreatedAt[document['id'] as int] =
              document['createdAt'] as String;
          oldDocuments[document['documentPath'] as String] = document;
        }
        await transaction.delete(
          'Photos',
          where: 'crossId = ?',
          whereArgs: [id],
        );
        await transaction.delete(
          'Documents',
          where: 'crossId = ?',
          whereArgs: [id],
        );
      }
      if (oldValues == null) {
        await _addHistory(
          transaction,
          crossId: crossId,
          userId: userId,
          action: 'Datensatz erstellt',
          newValue: title.trim(),
          createdAt: now,
        );
      } else {
        const labels = {
          'title': 'Titel',
          'description': 'Beschreibung',
          'notes': 'Bemerkungen',
          'type': 'Kreuztyp',
          'municipality': 'Gemeinde',
          'conditionId': 'Zustand',
          'constructionYear': 'Baujahr',
          'material': 'Material',
          'inscription': 'Inschrift',
          'caretaker': 'Eigentümer/Pflegeperson',
          'lastRenovatedAt': 'Letzte Renovierung',
          'altitude': 'Höhe über NN',
          'gpsAccuracy': 'GPS-Genauigkeit',
        };
        for (final entry in labels.entries) {
          final oldValue = oldValues[entry.key]?.toString();
          final newValue = values[entry.key]?.toString();
          if (oldValue == newValue) continue;
          await _addHistory(
            transaction,
            crossId: crossId,
            userId: userId,
            action: '${entry.value} geändert',
            oldValue: oldValue,
            newValue: newValue,
            createdAt: now,
          );
        }
        final oldLocation =
            '${oldValues['latitude']}, ${oldValues['longitude']}';
        final newLocation = '$latitude, $longitude';
        if (oldLocation != newLocation) {
          await _addHistory(
            transaction,
            crossId: crossId,
            userId: userId,
            action: 'GPS-Position geändert',
            oldValue: oldLocation,
            newValue: newLocation,
            createdAt: now,
          );
        }
      }
      for (var index = 0; index < photos.length; index++) {
        final photo = photos[index];
        final previousPhoto = oldPhotos[photo.photoPath];
        if (oldValues != null && previousPhoto == null) {
          await _addHistory(
            transaction,
            crossId: crossId,
            userId: userId,
            action: 'Foto hinzugefügt',
            newValue: photo.caption.isEmpty ? 'Foto' : photo.caption,
            createdAt: now,
          );
        } else if (previousPhoto != null &&
            previousPhoto['caption'] != photo.caption.trim()) {
          await _addHistory(
            transaction,
            crossId: crossId,
            userId: userId,
            action: 'Bildbeschreibung geändert',
            oldValue: previousPhoto['caption'] as String?,
            newValue: photo.caption.trim(),
            createdAt: now,
          );
        }
        final isPrimary = index == primaryIndex;
        if (previousPhoto != null &&
            (previousPhoto['isPrimary'] == 1) != isPrimary) {
          await _addHistory(
            transaction,
            crossId: crossId,
            userId: userId,
            action: isPrimary ? 'Hauptbild festgelegt' : 'Hauptbild geändert',
            oldValue: previousPhoto['caption'] as String? ?? 'Foto',
            newValue: isPrimary ? photo.caption.trim() : null,
            createdAt: now,
          );
        }
        await transaction.insert('Photos', {
          if (photo.id != null && photoCreatedAt.containsKey(photo.id))
            'id': photo.id,
          'crossId': crossId,
          'photoPath': photo.photoPath,
          'caption': photo.caption.trim(),
          'createdAt': photo.id == null ? now : photoCreatedAt[photo.id] ?? now,
          'sortOrder': index,
          'isPrimary': isPrimary ? 1 : 0,
        });
      }
      if (oldValues != null) {
        final currentPhotoPaths = photos
            .map((photo) => photo.photoPath)
            .toSet();
        for (final oldPhoto in oldPhotos.entries) {
          if (currentPhotoPaths.contains(oldPhoto.key)) continue;
          await _addHistory(
            transaction,
            crossId: crossId,
            userId: userId,
            action: 'Foto gelöscht',
            oldValue: oldPhoto.value['caption'] as String? ?? 'Foto',
            createdAt: now,
          );
        }
      }
      for (final document in documents) {
        if (oldValues != null &&
            !oldDocuments.containsKey(document.documentPath)) {
          await _addHistory(
            transaction,
            crossId: crossId,
            userId: userId,
            action: 'Dokument hinzugefügt',
            newValue: document.fileName,
            createdAt: now,
          );
        }
        await transaction.insert('Documents', {
          if (document.id != null && documentCreatedAt.containsKey(document.id))
            'id': document.id,
          'crossId': crossId,
          'documentPath': document.documentPath,
          'fileName': document.fileName,
          'mimeType': document.mimeType,
          'createdAt': document.id == null
              ? document.createdAt.toIso8601String()
              : documentCreatedAt[document.id] ??
                    document.createdAt.toIso8601String(),
        });
      }
      if (oldValues != null) {
        final currentDocumentPaths = documents
            .map((document) => document.documentPath)
            .toSet();
        for (final oldDocument in oldDocuments.entries) {
          if (currentDocumentPaths.contains(oldDocument.key)) continue;
          await _addHistory(
            transaction,
            crossId: crossId,
            userId: userId,
            action: 'Dokument entfernt',
            oldValue: oldDocument.value['fileName'] as String?,
            createdAt: now,
          );
        }
      }
      return crossId;
    });
  }

  Future<void> _addHistory(
    DatabaseExecutor transaction, {
    required int crossId,
    required int userId,
    required String action,
    required String createdAt,
    String? oldValue,
    String? newValue,
  }) async {
    await transaction.insert('HistoryEntries', {
      'crossId': crossId,
      'action': action,
      'oldValue': oldValue,
      'newValue': newValue,
      'userId': userId,
      'createdAt': createdAt,
    });
  }

  @override
  Future<void> deleteCross(int id) async {
    await (await _database.database).delete(
      'Crosses',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  AppUser _userFromRow(Map<String, Object?> row) => AppUser(
    id: row['id'] as int,
    username: row['username'] as String,
    fullName: row['fullname'] as String,
    role: row['role'] as String,
    createdAt: DateTime.parse(row['createdAt'] as String),
    privacyNoticeVersion: row['privacyNoticeVersion'] as String?,
    privacyNoticeAcceptedAt: row['privacyNoticeAcceptedAt'] == null
        ? null
        : DateTime.parse(row['privacyNoticeAcceptedAt'] as String),
    email: row['email'] as String?,
    supabaseUserId: row['supabaseUserId'] as String?,
  );
}
