import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:kreuz_finder/data/database/app_database.dart';
import 'package:kreuz_finder/data/datasources/sqlite_cross_data_source.dart';
import 'package:kreuz_finder/data/repositories/sqlite_cross_repository.dart';
import 'package:kreuz_finder/domain/entities/cross_document.dart';
import 'package:kreuz_finder/domain/entities/cross_photo.dart';
import 'package:kreuz_finder/domain/entities/cross_record.dart';

void main() {
  late Database database;
  late SqliteCrossRepository repository;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await database.execute('PRAGMA foreign_keys = ON');
    final appDatabase = AppDatabase.forTesting(database);
    await appDatabase.initializeForTesting();
    repository = SqliteCrossRepository(SqliteCrossDataSource(appDatabase));
  });

  tearDown(() => database.close());

  test('seeds the default administrator and condition colors', () async {
    final users = await repository.getUsers();
    final conditions = await repository.getConditions();

    expect(users, hasLength(1));
    expect(users.single.username, 'admin');
    expect(users.single.isAdmin, isTrue);
    expect(conditions.map((condition) => condition.name), [
      'Sehr gut',
      'Gut',
      'Renovierungsbedürftig',
      'Beschädigt',
      'Entfernt',
    ]);
    expect(conditions.map((condition) => condition.color), [
      '#2E7D32',
      '#8BC34A',
      '#F9A825',
      '#D32F2F',
      '#757575',
    ]);
  });

  test('registers local users and verifies their passwords', () async {
    final userId = await repository.registerUser(
      username: 'new.user',
      fullName: 'Neue Person',
      password: 'SicheresPasswort8',
      privacyNoticeVersion: '1.0',
      privacyNoticeAcceptedAt: DateTime.utc(2026, 12, 12),
    );
    final user = await repository.getUser(userId);
    final storedRow = (await database.query(
      'Users',
      where: 'id = ?',
      whereArgs: [userId],
    )).single;

    expect(user?.isAdmin, isFalse);
    expect(user?.privacyNoticeVersion, '1.0');
    expect(user?.privacyNoticeAcceptedAt, DateTime.utc(2026, 12, 12));
    final authenticatedUser = await repository.authenticateUser(
      username: 'NEW.USER',
      password: 'SicheresPasswort8',
    );
    expect(authenticatedUser?.id, userId);
    expect(
      await repository.authenticateUser(
        username: 'new.user',
        password: 'falsches Passwort',
      ),
      isNull,
    );
    expect(storedRow['passwordHash'], isNot('SicheresPasswort8'));
    expect(
      () => repository.registerUser(
        username: 'NEW.USER',
        fullName: 'Duplikat',
        password: 'SicheresPasswort8',
        privacyNoticeVersion: '1.0',
        privacyNoticeAcceptedAt: DateTime.utc(2026, 12, 12),
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('links the first Supabase admin to the existing local admin', () async {
    final localAdmin = (await repository.getUsers()).single;

    final cloudAdmin = await repository.upsertCloudUser(
      supabaseUserId: '00000000-0000-0000-0000-000000000001',
      email: 'admin@example.com',
      fullName: 'Cloud Administrator',
      role: 'admin',
      privacyNoticeVersion: '1.1',
      privacyNoticeAcceptedAt: DateTime.utc(2026, 12, 12),
    );

    expect(cloudAdmin.id, localAdmin.id);
    expect(cloudAdmin.username, 'admin');
    expect(cloudAdmin.email, 'admin@example.com');
    expect(cloudAdmin.supabaseUserId, '00000000-0000-0000-0000-000000000001');
    expect(cloudAdmin.fullName, 'Cloud Administrator');
    expect(cloudAdmin.privacyNoticeVersion, '1.1');
    expect(await repository.getUsers(), hasLength(1));
  });

  test('reuses a local identity for a returning Supabase user', () async {
    const supabaseUserId = '00000000-0000-0000-0000-000000000002';
    final firstSignIn = await repository.upsertCloudUser(
      supabaseUserId: supabaseUserId,
      email: 'person@example.com',
      fullName: 'Neue Person',
      role: 'user',
    );
    final returningSignIn = await repository.upsertCloudUser(
      supabaseUserId: supabaseUserId,
      email: 'person@example.com',
      fullName: 'Aktualisierter Name',
      role: 'user',
    );

    expect(returningSignIn.id, firstSignIn.id);
    expect(returningSignIn.fullName, 'Aktualisierter Name');
    expect(returningSignIn.supabaseUserId, supabaseUserId);
    expect(await repository.getUsers(), hasLength(2));
  });

  test('migrates a version 1 database and keeps existing crosses', () async {
    final oldDatabase = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      await oldDatabase.execute(
        'CREATE TABLE Crosses (id INTEGER PRIMARY KEY, title TEXT NOT NULL, municipality TEXT NOT NULL)',
      );
      await oldDatabase.execute(
        'CREATE TABLE Photos (id INTEGER PRIMARY KEY, crossId INTEGER, photoPath TEXT, caption TEXT, createdAt TEXT, sortOrder INTEGER)',
      );
      await oldDatabase.execute(
        'CREATE TABLE Users (id INTEGER PRIMARY KEY, fullname TEXT)',
      );
      await oldDatabase.insert('Crosses', {
        'title': 'Bestand bleibt erhalten',
        'municipality': 'Dorfheim',
      });

      await migrateKreuzFinderDatabase(oldDatabase, 1);

      final columns = await oldDatabase.rawQuery('PRAGMA table_info(Crosses)');
      final columnNames = columns.map((column) => column['name']).toSet();
      expect(
        columnNames,
        containsAll([
          'constructionYear',
          'material',
          'inscription',
          'caretaker',
          'lastRenovatedAt',
          'altitude',
          'gpsAccuracy',
          'notes',
          'municipalityId',
          'cloudId',
          'cloudOwnerId',
          'cloudRevision',
        ]),
      );
      expect(
        (await oldDatabase.query('Crosses')).single['title'],
        'Bestand bleibt erhalten',
      );
      expect(
        await oldDatabase.query(
          "sqlite_master",
          where: "type = 'table' AND name IN (?, ?, ?)",
          whereArgs: ['Documents', 'Municipalities', 'HistoryEntries'],
        ),
        hasLength(3),
      );
      expect(
        (await oldDatabase.rawQuery('PRAGMA table_info(Photos)'))
            .map((column) => column['name']),
        contains('isPrimary'),
      );
    } finally {
      await oldDatabase.close();
    }
  });

  test(
    'adds privacy acceptance fields when migrating a version 6 database',
    () async {
      final oldDatabase = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      try {
        await oldDatabase.execute('''
        CREATE TABLE Users (
          id INTEGER PRIMARY KEY,
          username TEXT NOT NULL,
          fullname TEXT NOT NULL,
          role TEXT NOT NULL,
          passwordSalt TEXT,
          passwordHash TEXT,
          createdAt TEXT NOT NULL
        )
      ''');
        await oldDatabase.insert('Users', {
          'username': 'admin',
          'fullname': 'Admin',
          'role': 'admin',
          'createdAt': DateTime.utc(2026).toIso8601String(),
        });

        await migrateKreuzFinderDatabase(oldDatabase, 6);

        final columns = (await oldDatabase.rawQuery('PRAGMA table_info(Users)'))
            .map((column) => column['name'])
            .toSet();
        expect(
          columns,
          containsAll(['privacyNoticeVersion', 'privacyNoticeAcceptedAt']),
        );
        await oldDatabase.update(
          'Users',
          {
            'privacyNoticeVersion': '1.0',
            'privacyNoticeAcceptedAt': DateTime.utc(2026).toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [1],
        );
        expect(
          (await oldDatabase.query('Users')).single['privacyNoticeVersion'],
          '1.0',
        );
      } finally {
        await oldDatabase.close();
      }
    },
  );

  test(
    'saves and edits a cross with ordered photos and stable photo dates',
    () async {
      final condition = (await repository.getConditions()).first;
      final user = (await repository.getUsers()).single;
      final crossId = await repository.saveCross(
        title: 'Feldkreuz',
        description: '',
        type: 'Feldkreuz',
        municipality: 'Dorfheim',
        conditionId: condition.id,
        latitude: 48.123,
        longitude: 11.456,
        userId: user.id,
        photos: const [
          CrossPhoto(
            photoPath: '/photos/uuid_20261211_154500.jpg',
            caption: 'Ansicht',
          ),
        ],
        constructionYear: 1884,
        material: 'Stein',
        inscription: 'Gott schütze & bewahre',
        caretaker: 'Anna Beispiel',
        notes: 'Sockel leicht verwittert',
        lastRenovatedAt: DateTime.utc(2022, 5, 6),
        altitude: 512.4,
        gpsAccuracy: 3.2,
        documents: [
          CrossDocument(
            documentPath: '/documents/chronik.pdf',
            fileName: 'chronik.pdf',
            mimeType: 'application/pdf',
            createdAt: DateTime.utc(2020, 1, 2),
          ),
        ],
      );
      final original = (await repository.getCross(crossId))!;
      expect(original.cloudId, isNotNull);
      final originalPhoto = original.photos.single;
      final originalDocument = original.documents.single;
      final originalPhotoRow = (await database.query(
        'Photos',
        where: 'id = ?',
        whereArgs: [originalPhoto.id],
      )).single;

      await repository.saveCross(
        id: crossId,
        title: 'Feldkreuz Dorfstraße',
        description: 'Inschrift am Sockel',
        type: 'Feldkreuz',
        municipality: 'Dorfheim',
        conditionId: condition.id,
        latitude: 48.123,
        longitude: 11.456,
        userId: user.id,
        photos: [
          const CrossPhoto(photoPath: '/photos/uuid_2.jpg', caption: 'Sockel'),
          CrossPhoto(
            id: originalPhoto.id,
            photoPath: originalPhoto.photoPath,
            caption: 'Gesamtansicht',
          ),
        ],
        constructionYear: original.constructionYear,
        material: original.material,
        inscription: original.inscription,
        caretaker: original.caretaker,
        notes: original.notes,
        lastRenovatedAt: original.lastRenovatedAt,
        altitude: original.altitude,
        gpsAccuracy: original.gpsAccuracy,
        documents: [originalDocument],
      );

      final edited = (await repository.getCross(crossId))!;
      final photoRows = await database.query(
        'Photos',
        where: 'crossId = ?',
        whereArgs: [crossId],
        orderBy: 'sortOrder',
      );
      expect(edited.title, 'Feldkreuz Dorfstraße');
      expect(edited.cloudId, original.cloudId);
      expect(edited.description, 'Inschrift am Sockel');
      expect(edited.photos.map((photo) => photo.caption), [
        'Sockel',
        'Gesamtansicht',
      ]);
      expect(edited.photos[1].id, originalPhoto.id);
      expect(edited.photos.first.isPrimary, isTrue);
      expect(edited.constructionYear, 1884);
      expect(edited.material, 'Stein');
      expect(edited.inscription, 'Gott schütze & bewahre');
      expect(edited.caretaker, 'Anna Beispiel');
      expect(edited.notes, 'Sockel leicht verwittert');
      expect(edited.lastRenovatedAt, DateTime.utc(2022, 5, 6));
      expect(edited.altitude, 512.4);
      expect(edited.gpsAccuracy, 3.2);
      expect(edited.documents.single.id, originalDocument.id);
      expect(edited.documents.single.fileName, 'chronik.pdf');
      expect(photoRows[1]['createdAt'], originalPhotoRow['createdAt']);
      expect(
        (await repository.getMunicipalities()).map(
          (municipality) => municipality.name,
        ),
        ['Dorfheim'],
      );
      await repository.saveMunicipality(
        previousName: 'Dorfheim',
        name: 'Dorfheim',
        district: 'Landkreis Altötting',
      );
      expect(
        (await repository.getMunicipalities()).single.district,
        'Landkreis Altötting',
      );
      final history = await repository.getHistoryEntries(crossId);
      expect(
        history.map((entry) => entry.action),
        contains('Datensatz erstellt'),
      );
      expect(history.map((entry) => entry.action), contains('Titel geändert'));
      expect(
        history.map((entry) => entry.action),
        contains('Foto hinzugefügt'),
      );
      await expectLater(
        repository.deleteCondition(condition.id),
        throwsA(isA<StateError>()),
      );

      await repository.deleteCross(crossId);
      expect(await repository.getCross(crossId), isNull);
      expect(await database.query('Photos'), isEmpty);
      expect(await database.query('Documents'), isEmpty);
      await repository.deleteCondition(condition.id);
    },
  );

  test(
    'saves blank monument details without adding an empty municipality',
    () async {
      final condition = (await repository.getConditions()).first;
      final user = (await repository.getUsers()).single;

      final crossId = await repository.saveCross(
        title: '',
        description: '',
        type: '',
        municipality: '',
        conditionId: condition.id,
        latitude: 48,
        longitude: 11,
        userId: user.id,
        photos: const [CrossPhoto(photoPath: '/photos/optional-details.jpg')],
        constructionYear: null,
        material: null,
        inscription: null,
        caretaker: null,
        notes: null,
        lastRenovatedAt: null,
        altitude: null,
        gpsAccuracy: null,
        documents: const [],
      );

      final cross = (await repository.getCross(crossId))!;
      expect(cross.title, isEmpty);
      expect(cross.type, isEmpty);
      expect(cross.municipality, isEmpty);
      expect(
        await database.query(
          'Municipalities',
          where: 'name = ?',
          whereArgs: [''],
        ),
        isEmpty,
      );
    },
  );

  test('protects the last administrator from demotion or deletion', () async {
    final administrator = (await repository.getUsers()).single;

    await expectLater(
      repository.saveUser(
        id: administrator.id,
        username: administrator.username,
        fullName: administrator.fullName,
        role: 'user',
      ),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      repository.deleteUser(administrator.id),
      throwsA(isA<StateError>()),
    );
  });

  test('applies a cloud cross and preserves its owner and revision', () async {
    final condition = (await repository.getConditions()).first;
    final owner = await repository.ensureCloudOwner(
      supabaseUserId: '00000000-0000-0000-0000-000000000001',
      fullName: 'Cloud Eigentümer',
    );
    final cross = CrossRecord(
      id: 0,
      title: 'Cloud-Kreuz',
      description: 'Aus der Cloud',
      type: 'Feldkreuz',
      municipality: 'Dorfheim',
      condition: condition,
      latitude: 48.123,
      longitude: 11.456,
      createdAt: DateTime.utc(2024, 1, 2),
      updatedAt: DateTime.utc(2025, 3, 4),
      userId: owner.id,
      creatorName: owner.fullName,
      photos: const [],
      cloudId: '00000000-0000-0000-0000-000000000002',
      cloudOwnerId: owner.supabaseUserId,
      cloudRevision: 7,
    );

    final localId = await repository.applyCloudCross(
      cross: cross,
      cloudRevision: cross.cloudRevision,
    );
    final applied = (await repository.getCross(localId))!;

    expect(applied.title, 'Cloud-Kreuz');
    expect(applied.cloudId, cross.cloudId);
    expect(applied.cloudOwnerId, cross.cloudOwnerId);
    expect(applied.cloudRevision, 7);
    expect(applied.userId, owner.id);
  });
}
