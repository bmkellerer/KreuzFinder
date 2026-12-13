import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/services/password_service.dart';

Future<void> migrateKreuzFinderDatabase(
  DatabaseExecutor db,
  int oldVersion,
) async {
  if (oldVersion < 2) {
    await db.execute('''
      CREATE TABLE Municipalities (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE COLLATE NOCASE
      )
    ''');
  }
  if (oldVersion < 3) {
    await db.execute('ALTER TABLE Crosses ADD COLUMN constructionYear INTEGER');
    await db.execute('ALTER TABLE Crosses ADD COLUMN material TEXT');
    await db.execute('ALTER TABLE Crosses ADD COLUMN inscription TEXT');
    await db.execute('ALTER TABLE Crosses ADD COLUMN caretaker TEXT');
    await db.execute('ALTER TABLE Crosses ADD COLUMN lastRenovatedAt TEXT');
    await db.execute('''
      CREATE TABLE Documents (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        crossId INTEGER NOT NULL REFERENCES Crosses(id) ON DELETE CASCADE,
        documentPath TEXT NOT NULL,
        fileName TEXT NOT NULL,
        mimeType TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )
    ''');
  }
  if (oldVersion < 4) {
    await db.execute('ALTER TABLE Crosses ADD COLUMN altitude REAL');
    await db.execute('ALTER TABLE Crosses ADD COLUMN gpsAccuracy REAL');
    await db.execute(
      "ALTER TABLE Municipalities ADD COLUMN district TEXT NOT NULL DEFAULT ''",
    );
    await db.execute('''
      CREATE TABLE HistoryEntries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        crossId INTEGER NOT NULL REFERENCES Crosses(id) ON DELETE CASCADE,
        action TEXT NOT NULL,
        oldValue TEXT,
        newValue TEXT,
        userId INTEGER NOT NULL REFERENCES Users(id),
        createdAt TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX HistoryEntries_crossId_idx ON HistoryEntries(crossId, createdAt DESC)',
    );
  }
  if (oldVersion < 5) {
    await db.execute(
      'ALTER TABLE Crosses ADD COLUMN municipalityId INTEGER REFERENCES Municipalities(id)',
    );
    await db.execute(
      "ALTER TABLE Crosses ADD COLUMN notes TEXT NOT NULL DEFAULT ''",
    );
    await db.execute(
      'ALTER TABLE Photos ADD COLUMN isPrimary INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute('''
      INSERT OR IGNORE INTO Municipalities (name, district)
      SELECT DISTINCT municipality, ''
      FROM Crosses
      WHERE TRIM(municipality) != ''
    ''');
    await db.execute('''
      UPDATE Crosses
      SET municipalityId = (
        SELECT Municipalities.id
        FROM Municipalities
        WHERE Municipalities.name = Crosses.municipality COLLATE NOCASE
      )
    ''');
    await db.execute(
      'CREATE INDEX Crosses_municipalityId_idx ON Crosses(municipalityId)',
    );
  }
  if (oldVersion < 6) {
    final columns = await db.rawQuery('PRAGMA table_info(Users)');
    final columnNames = columns
        .map((column) => column['name'] as String)
        .toSet();
    if (!columnNames.contains('passwordSalt')) {
      await db.execute('ALTER TABLE Users ADD COLUMN passwordSalt TEXT');
    }
    if (!columnNames.contains('passwordHash')) {
      await db.execute('ALTER TABLE Users ADD COLUMN passwordHash TEXT');
    }
    if (columnNames.contains('username') && columnNames.contains('role')) {
      const passwordService = PasswordService();
      final users = await db.query('Users');
      for (final user in users) {
        final id = user['id'] as int?;
        if (id == null) continue;
        final role = user['role'] as String?;
        if (role != 'admin') continue;
        const password = 'Admin123!';
        final salt = passwordService.createSalt();
        await db.update(
          'Users',
          {
            'passwordSalt': salt,
            'passwordHash': passwordService.hashPassword(password, salt),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    }
  }
  if (oldVersion < 7) {
    final columns = await db.rawQuery('PRAGMA table_info(Users)');
    final columnNames = columns
        .map((column) => column['name'] as String)
        .toSet();
    if (!columnNames.contains('privacyNoticeVersion')) {
      await db.execute(
        'ALTER TABLE Users ADD COLUMN privacyNoticeVersion TEXT',
      );
    }
    if (!columnNames.contains('privacyNoticeAcceptedAt')) {
      await db.execute(
        'ALTER TABLE Users ADD COLUMN privacyNoticeAcceptedAt TEXT',
      );
    }
  }
  if (oldVersion < 8) {
    final columns = await db.rawQuery('PRAGMA table_info(Users)');
    final columnNames = columns
        .map((column) => column['name'] as String)
        .toSet();
    if (!columnNames.contains('email')) {
      await db.execute('ALTER TABLE Users ADD COLUMN email TEXT');
    }
    if (!columnNames.contains('supabaseUserId')) {
      await db.execute('ALTER TABLE Users ADD COLUMN supabaseUserId TEXT');
    }
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS Users_supabaseUserId_idx '
      'ON Users(supabaseUserId)',
    );
  }
  if (oldVersion < 9) {
    final columns = await db.rawQuery('PRAGMA table_info(Crosses)');
    if (columns.isEmpty) return;
    final columnNames = columns
        .map((column) => column['name'] as String)
        .toSet();
    if (!columnNames.contains('cloudId')) {
      await db.execute('ALTER TABLE Crosses ADD COLUMN cloudId TEXT');
    }
    if (!columnNames.contains('cloudOwnerId')) {
      await db.execute('ALTER TABLE Crosses ADD COLUMN cloudOwnerId TEXT');
    }
    if (!columnNames.contains('cloudRevision')) {
      await db.execute(
        'ALTER TABLE Crosses ADD COLUMN cloudRevision INTEGER NOT NULL DEFAULT 0',
      );
    }
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS Crosses_cloudId_idx ON Crosses(cloudId)',
    );
  }
}

class AppDatabase {
  AppDatabase._();

  AppDatabase.forTesting(Database database) : _database = database;

  static final AppDatabase instance = AppDatabase._();
  Database? _database;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null) return existing;
    final databasePath = kIsWeb
        ? 'kreuzfinder.sqlite'
        : p.join(
            (await getApplicationSupportDirectory()).path,
            'kreuzfinder.sqlite',
          );
    final opened = await openDatabase(
      databasePath,
      version: 9,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _createSchema,
      onUpgrade: (db, oldVersion, _) =>
          migrateKreuzFinderDatabase(db, oldVersion),
    );
    _database = opened;
    return opened;
  }

  Future<void> initializeForTesting() async {
    await _createSchema(await database, 9);
  }

  Future<void> _createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE Users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT NOT NULL UNIQUE COLLATE NOCASE,
        fullname TEXT NOT NULL,
        role TEXT NOT NULL CHECK (role IN ('user', 'admin')),
        passwordSalt TEXT NOT NULL,
        passwordHash TEXT NOT NULL,
        privacyNoticeVersion TEXT,
        privacyNoticeAcceptedAt TEXT,
        email TEXT,
        supabaseUserId TEXT UNIQUE,
        createdAt TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE Conditions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        color TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE Municipalities (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE COLLATE NOCASE,
        district TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute('''
      CREATE TABLE Crosses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        type TEXT NOT NULL,
        municipality TEXT NOT NULL,
        municipalityId INTEGER REFERENCES Municipalities(id),
        conditionId INTEGER NOT NULL REFERENCES Conditions(id),
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL,
        userId INTEGER NOT NULL REFERENCES Users(id),
        constructionYear INTEGER,
        material TEXT,
        inscription TEXT,
        caretaker TEXT,
        lastRenovatedAt TEXT,
        altitude REAL,
        gpsAccuracy REAL,
        notes TEXT NOT NULL DEFAULT '',
        cloudId TEXT UNIQUE,
        cloudOwnerId TEXT,
        cloudRevision INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE Documents (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        crossId INTEGER NOT NULL REFERENCES Crosses(id) ON DELETE CASCADE,
        documentPath TEXT NOT NULL,
        fileName TEXT NOT NULL,
        mimeType TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE HistoryEntries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        crossId INTEGER NOT NULL REFERENCES Crosses(id) ON DELETE CASCADE,
        action TEXT NOT NULL,
        oldValue TEXT,
        newValue TEXT,
        userId INTEGER NOT NULL REFERENCES Users(id),
        createdAt TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE Photos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        crossId INTEGER NOT NULL REFERENCES Crosses(id) ON DELETE CASCADE,
        photoPath TEXT NOT NULL,
        caption TEXT NOT NULL DEFAULT '',
        createdAt TEXT NOT NULL,
        sortOrder INTEGER NOT NULL DEFAULT 0,
        isPrimary INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute(
      'CREATE INDEX Crosses_municipality_idx ON Crosses(municipality)',
    );
    await db.execute(
      'CREATE INDEX Crosses_municipalityId_idx ON Crosses(municipalityId)',
    );
    await db.execute(
      'CREATE INDEX Crosses_condition_idx ON Crosses(conditionId)',
    );
    await db.execute(
      'CREATE INDEX Photos_crossId_idx ON Photos(crossId, sortOrder)',
    );
    await db.execute(
      'CREATE INDEX HistoryEntries_crossId_idx ON HistoryEntries(crossId, createdAt DESC)',
    );

    final now = DateTime.now().toIso8601String();
    final conditions = [
      ['Sehr gut', '#2E7D32'],
      ['Gut', '#8BC34A'],
      ['Renovierungsbedürftig', '#F9A825'],
      ['Beschädigt', '#D32F2F'],
      ['Entfernt', '#757575'],
    ];
    for (final condition in conditions) {
      await db.insert('Conditions', {
        'name': condition[0],
        'color': condition[1],
      });
    }
    const passwordService = PasswordService();
    const adminPassword = 'Admin123!';
    final adminSalt = passwordService.createSalt();
    await db.insert('Users', {
      'username': 'admin',
      'fullname': 'Administrator',
      'role': 'admin',
      'passwordSalt': adminSalt,
      'passwordHash': passwordService.hashPassword(adminPassword, adminSalt),
      'createdAt': now,
    });
  }
}
