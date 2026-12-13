import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

import 'dart:typed_data';

import 'package:kreuz_finder/core/services/photo_storage_service.dart';
import 'package:kreuz_finder/core/services/document_storage_service.dart';
import 'package:kreuz_finder/domain/entities/app_user.dart';
import 'package:kreuz_finder/domain/entities/condition.dart';
import 'package:kreuz_finder/domain/entities/cross_document.dart';
import 'package:kreuz_finder/domain/entities/cross_photo.dart';
import 'package:kreuz_finder/domain/entities/cross_record.dart';
import 'package:kreuz_finder/domain/entities/municipality.dart';
import 'package:kreuz_finder/domain/repositories/cross_repository.dart';
import 'package:kreuz_finder/state/app_controller.dart';

void main() {
  final owner = AppUser(
    id: 1,
    username: 'anna',
    fullName: 'Anna Beispiel',
    role: 'user',
    createdAt: DateTime.utc(2026),
  );
  final other = AppUser(
    id: 2,
    username: 'bernd',
    fullName: 'Bernd Beispiel',
    role: 'user',
    createdAt: DateTime.utc(2026),
  );
  final condition = Condition(id: 1, name: 'Gut', color: '#8BC34A');

  CrossRecord cross({
    required int id,
    required String title,
    required int userId,
    required DateTime createdAt,
  }) {
    final user = userId == owner.id ? owner : other;
    return CrossRecord(
      id: id,
      title: title,
      description: '',
      type: 'Feldkreuz',
      municipality: id == 1 ? 'Dorfheim' : 'Waldkirchen',
      condition: condition,
      latitude: 48.0 + id,
      longitude: 11,
      createdAt: createdAt,
      updatedAt: createdAt,
      userId: userId,
      creatorName: user.fullName,
      photos: const [CrossPhoto(photoPath: '/photos/test.jpg')],
    );
  }

  late _FakeRepository repository;
  late AppController controller;

  setUp(() {
    repository = _FakeRepository(
      users: [owner, other],
      crosses: [
        cross(
          id: 1,
          title: 'Altes Feldkreuz',
          userId: owner.id,
          createdAt: DateTime.utc(2025),
        ),
        cross(
          id: 2,
          title: 'Wegkreuz am Wald',
          userId: other.id,
          createdAt: DateTime.utc(2026),
        ),
      ],
    );
    controller = AppController(
      repository,
      _FakePhotoStorage(),
      _FakeDocumentStorage(),
    );
  });

  test('searches creator and applies filters and selected sorting', () async {
    await controller.load();
    controller.setSearch('bernd beispiel');
    expect(controller.filteredCrosses.map((item) => item.id), [2]);

    controller.setSearch('');
    controller.setFilters(municipality: 'Dorfheim');
    expect(controller.filteredCrosses.map((item) => item.id), [1]);

    controller.setFilters(municipality: '', sort: CrossSort.oldest);
    expect(controller.filteredCrosses.map((item) => item.id), [1, 2]);
  });

  test('only the owner or an administrator can edit a record', () async {
    await controller.load();
    await controller.signIn(owner.username, 'Test1234');

    expect(controller.canEdit(controller.crosses[0]), isTrue);
    expect(controller.canEdit(controller.crosses[1]), isFalse);
    await expectLater(
      controller.saveCross(
        id: 2,
        title: 'Unbefugt',
        description: '',
        type: 'Feldkreuz',
        municipality: 'Waldkirchen',
        conditionId: condition.id,
        latitude: 48,
        longitude: 11,
        photos: const [CrossPhoto(photoPath: '/photos/test.jpg')],
      ),
      throwsA(isA<StateError>()),
    );
    expect(repository.savedCrosses, 0);
  });

  test('saves a cross when monument details are blank', () async {
    await controller.load();
    await controller.signIn(owner.username, 'Test1234');

    await controller.saveCross(
      title: '',
      description: '',
      type: '',
      municipality: '',
      conditionId: condition.id,
      latitude: 48,
      longitude: 11,
      photos: const [CrossPhoto(photoPath: '/photos/test.jpg')],
    );

    expect(repository.savedCrosses, 1);
  });

  test('calculates the distance in meters between GPS coordinates', () async {
    await controller.load();
    final meters = controller.distanceTo(
      controller.crosses.first,
      controller.crosses.first.latitude - 1,
      controller.crosses.first.longitude,
    );
    expect(meters, closeTo(111195, 100));
  });

  test('registers new accounts as regular users and signs them in', () async {
    await controller.registerUser(
      username: 'charlie',
      fullName: 'Charlie Beispiel',
      password: 'NeuesPasswort8',
      privacyNoticeVersion: '1.0',
    );

    expect(controller.currentUser?.username, 'charlie');
    expect(controller.currentUser?.isAdmin, isFalse);
    expect(controller.users.map((user) => user.username), contains('charlie'));
  });

  test('rejects short passwords during registration', () async {
    await expectLater(
      controller.registerUser(
        username: 'charlie',
        fullName: 'Charlie Beispiel',
        password: 'short',
        privacyNoticeVersion: '1.0',
      ),
      throwsA(isA<ArgumentError>()),
    );
    expect(controller.currentUser, isNull);
  });

  test('records privacy notice acceptance for the signed-in user', () async {
    await controller.signIn(owner.username, 'Test1234');
    await controller.acceptPrivacyNotice('1.0');

    expect(controller.currentUser?.privacyNoticeVersion, '1.0');
    expect(controller.currentUser?.privacyNoticeAcceptedAt, isNotNull);
  });
}

class _FakeRepository implements CrossRepository {
  _FakeRepository({required this.users, required this.crosses});

  final List<AppUser> users;
  final List<CrossRecord> crosses;
  int savedCrosses = 0;

  @override
  Future<List<AppUser>> getUsers() async => users;

  @override
  Future<AppUser?> getUser(int id) async {
    for (final user in users) {
      if (user.id == id) return user;
    }
    return null;
  }

  @override
  Future<AppUser?> authenticateUser({
    required String username,
    required String password,
  }) async {
    for (final user in users) {
      if (user.username.toLowerCase() == username.trim().toLowerCase()) {
        return user;
      }
    }
    return null;
  }

  @override
  Future<int> registerUser({
    required String username,
    required String fullName,
    required String password,
    required String privacyNoticeVersion,
    required DateTime privacyNoticeAcceptedAt,
  }) async {
    if (users.any(
      (user) => user.username.toLowerCase() == username.toLowerCase(),
    )) {
      throw StateError('Dieser Benutzername ist bereits vergeben.');
    }
    final id =
        users.fold<int>(0, (max, user) => user.id > max ? user.id : max) + 1;
    users.add(
      AppUser(
        id: id,
        username: username,
        fullName: fullName,
        role: 'user',
        createdAt: DateTime.now(),
        privacyNoticeVersion: privacyNoticeVersion,
        privacyNoticeAcceptedAt: privacyNoticeAcceptedAt,
      ),
    );
    return id;
  }

  @override
  Future<void> acceptPrivacyNotice({
    required int userId,
    required String version,
    required DateTime acceptedAt,
  }) async {
    final index = users.indexWhere((user) => user.id == userId);
    final user = users[index];
    users[index] = AppUser(
      id: user.id,
      username: user.username,
      fullName: user.fullName,
      role: user.role,
      createdAt: user.createdAt,
      privacyNoticeVersion: version,
      privacyNoticeAcceptedAt: acceptedAt,
    );
  }

  @override
  Future<List<Condition>> getConditions() async => [
    const Condition(id: 1, name: 'Gut', color: '#8BC34A'),
  ];

  @override
  Future<List<Municipality>> getMunicipalities() async => const [];

  @override
  Future<List<CrossRecord>> getCrosses() async => crosses;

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
    savedCrosses++;
    return id ?? 3;
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePhotoStorage implements PhotoStorageService {
  @override
  Future<void> deleteManagedPhoto(String photoPath) async {}

  @override
  Future<List<XFile>> pickFromGallery() async => [];

  @override
  Future<Uint8List?> loadImage(String photoPath) async => null;

  @override
  Future<String> saveImage(XFile image) async => image.path;

  @override
  Future<XFile?> takePhoto() async => null;
}

class _FakeDocumentStorage implements DocumentStorageService {
  @override
  Future<void> deleteManagedDocument(String documentPath) async {}

  @override
  Future<void> exportFile({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {}

  @override
  Future<Uint8List?> loadDocument(String documentPath) async => null;

  @override
  Future<List<PickedDocumentFile>> pickDocuments() async => [];

  @override
  Future<String> saveDocument(PickedDocumentFile document) async =>
      '/documents/${document.fileName}';
}
