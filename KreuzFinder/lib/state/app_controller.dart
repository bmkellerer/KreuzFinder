import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/services/photo_storage_service.dart';
import '../domain/entities/app_user.dart';
import '../domain/entities/condition.dart';
import '../domain/entities/cross_document.dart';
import '../domain/entities/cross_photo.dart';
import '../domain/entities/cross_photo_analysis_suggestion.dart';
import '../domain/entities/cross_record.dart';
import '../domain/entities/history_entry.dart';
import '../domain/entities/municipality.dart';
import '../domain/repositories/cross_repository.dart';
import '../core/services/document_storage_service.dart';

enum CrossSort { newest, oldest, alphabetical }

class AppController extends ChangeNotifier {
  AppController(
    this._repository,
    this.photoStorage,
    this.documentStorage, {
    this.supabaseClient,
  }) {
    _authSubscription = supabaseClient?.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.passwordRecovery) {
        isPasswordRecovery = true;
        notifyListeners();
      } else if (state.event == AuthChangeEvent.signedOut) {
        currentUser = null;
        isPasswordRecovery = false;
        notifyListeners();
      }
    });
  }

  final CrossRepository _repository;
  final PhotoStorageService photoStorage;
  final DocumentStorageService documentStorage;
  final SupabaseClient? supabaseClient;

  bool get isCloudAuthEnabled => supabaseClient != null;
  AppUser? currentUser;
  bool isPasswordRecovery = false;
  StreamSubscription<AuthState>? _authSubscription;
  List<AppUser> users = [];
  List<Condition> conditions = [];
  List<Municipality> municipalityRecords = [];
  List<CrossRecord> crosses = [];
  String searchQuery = '';
  String municipalityFilter = '';
  String conditionFilter = '';
  String typeFilter = '';
  CrossSort sort = CrossSort.newest;
  bool isLoading = false;
  bool isSyncing = false;
  DateTime? lastCloudSyncAt;

  List<String> get municipalities => {
    ...municipalityRecords.map((municipality) => municipality.name),
    ...crosses.map((cross) => cross.municipality),
  }.toList()..sort();

  List<CrossRecord> get filteredCrosses {
    final query = searchQuery.trim().toLowerCase();
    final results = crosses.where((cross) {
      if (municipalityFilter.isNotEmpty &&
          cross.municipality != municipalityFilter) {
        return false;
      }
      if (conditionFilter.isNotEmpty &&
          cross.condition.name != conditionFilter) {
        return false;
      }
      if (typeFilter.isNotEmpty && cross.type != typeFilter) return false;
      if (query.isEmpty) return true;
      return [
        cross.title,
        cross.municipality,
        cross.type,
        cross.condition.name,
        cross.creatorName,
        cross.description,
        cross.notes ?? '',
        cross.inscription ?? '',
        cross.caretaker ?? '',
      ].any((value) => value.toLowerCase().contains(query));
    }).toList();

    switch (sort) {
      case CrossSort.newest:
        results.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
      case CrossSort.oldest:
        results.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        break;
      case CrossSort.alphabetical:
        results.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
        break;
    }
    return results;
  }

  Future<void> load() async {
    isLoading = true;
    notifyListeners();
    try {
      users = await _repository.getUsers();
      conditions = await _repository.getConditions();
      municipalityRecords = await _repository.getMunicipalities();
      crosses = await _repository.getCrosses();
      if (municipalityFilter.isNotEmpty &&
          !municipalities.contains(municipalityFilter)) {
        municipalityFilter = '';
      }
      if (conditionFilter.isNotEmpty &&
          !conditions.any((condition) => condition.name == conditionFilter)) {
        conditionFilter = '';
      }
      final client = supabaseClient;
      if (client != null) {
        final authUser = client.auth.currentUser;
        if (authUser == null) {
          currentUser = null;
        } else if (currentUser?.supabaseUserId != authUser.id) {
          currentUser = await _loadCloudUser(authUser);
        } else if (currentUser != null) {
          currentUser =
              await _repository.getUser(currentUser!.id) ??
              await _loadCloudUser(authUser);
        }
      } else if (currentUser != null) {
        currentUser = await _repository.getUser(currentUser!.id);
      }
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signIn(String username, String password) async {
    if (username.trim().isEmpty || password.isEmpty) {
      throw ArgumentError('Benutzername und Passwort sind erforderlich.');
    }
    final client = supabaseClient;
    if (client != null) {
      final response = await client.auth.signInWithPassword(
        email: username.trim(),
        password: password,
      );
      final authUser = response.user;
      if (authUser == null) {
        throw StateError('Die Supabase-Anmeldung ist fehlgeschlagen.');
      }
      currentUser = await _loadCloudUser(authUser);
      users = await _repository.getUsers();
      notifyListeners();
      return;
    }

    final user = await _repository.authenticateUser(
      username: username,
      password: password,
    );
    if (user == null) {
      throw StateError('Benutzername oder Passwort ist falsch.');
    }
    currentUser = user;
    notifyListeners();
  }

  Future<bool> registerUser({
    required String username,
    required String fullName,
    required String password,
    required String privacyNoticeVersion,
  }) async {
    final normalizedUsername = username.trim();
    if (normalizedUsername.isEmpty || fullName.trim().isEmpty) {
      throw ArgumentError('Benutzername/E-Mail und Name sind erforderlich.');
    }
    if (password.length < 8) {
      throw ArgumentError('Das Passwort muss mindestens 8 Zeichen lang sein.');
    }
    if (privacyNoticeVersion.trim().isEmpty) {
      throw ArgumentError('Bitte bestätige zuerst die Datenschutzhinweise.');
    }
    final acceptedAt = DateTime.now();
    final client = supabaseClient;
    if (client != null) {
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(normalizedUsername)) {
        throw ArgumentError('Bitte gib eine gültige E-Mail-Adresse ein.');
      }
      final response = await client.auth.signUp(
        email: normalizedUsername,
        password: password,
        emailRedirectTo: kIsWeb ? Uri.base.origin : null,
        data: {'full_name': fullName.trim()},
      );
      final authUser = response.user;
      if (authUser == null) {
        throw StateError('Das Supabase-Konto konnte nicht erstellt werden.');
      }
      if (response.session == null) return false;
      currentUser = await _loadCloudUser(
        authUser,
        privacyNoticeVersion: privacyNoticeVersion,
        privacyNoticeAcceptedAt: acceptedAt,
      );
      users = await _repository.getUsers();
      notifyListeners();
      return true;
    }

    final id = await _repository.registerUser(
      username: normalizedUsername,
      fullName: fullName,
      password: password,
      privacyNoticeVersion: privacyNoticeVersion,
      privacyNoticeAcceptedAt: acceptedAt,
    );
    final user = await _repository.getUser(id);
    if (user == null) {
      throw StateError('Das neue Benutzerkonto konnte nicht geladen werden.');
    }
    users = await _repository.getUsers();
    currentUser = user;
    notifyListeners();
    return true;
  }

  Future<AppUser> _loadCloudUser(
    User authUser, {
    String? privacyNoticeVersion,
    DateTime? privacyNoticeAcceptedAt,
  }) async {
    final client = supabaseClient;
    if (client == null) {
      throw StateError('Supabase ist nicht konfiguriert.');
    }
    final profile = await client
        .from('profiles')
        .select('full_name, role')
        .eq('id', authUser.id)
        .maybeSingle();
    if (profile == null) {
      throw StateError(
        'Für dein Supabase-Konto fehlt das Profil. '
        'Prüfe, ob die Datenbankmigration ausgeführt wurde.',
      );
    }
    final role = profile['role'];
    if (role != 'user' && role != 'admin') {
      throw StateError('Die Rolle des Supabase-Kontos ist ungültig.');
    }
    final email = authUser.email;
    if (email == null || email.isEmpty) {
      throw StateError('Das Supabase-Konto enthält keine E-Mail-Adresse.');
    }
    final profileName = profile['full_name'];
    final fullName = profileName is String && profileName.trim().isNotEmpty
        ? profileName.trim()
        : email;
    return _repository.upsertCloudUser(
      supabaseUserId: authUser.id,
      email: email,
      fullName: fullName,
      role: role,
      privacyNoticeVersion: privacyNoticeVersion,
      privacyNoticeAcceptedAt: privacyNoticeAcceptedAt,
    );
  }

  Future<void> sendPasswordReset(String email) async {
    final client = supabaseClient;
    if (client == null) {
      throw StateError('Die E-Mail-Passwortzurücksetzung ist nicht verfügbar.');
    }
    await client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: kIsWeb ? Uri.base.origin : null,
    );
  }

  Future<void> completePasswordRecovery(String password) async {
    final client = supabaseClient;
    if (client == null || !isPasswordRecovery) {
      throw StateError('Es ist keine Passwortzurücksetzung aktiv.');
    }
    if (password.length < 8) {
      throw ArgumentError('Das Passwort muss mindestens 8 Zeichen lang sein.');
    }
    await client.auth.updateUser(UserAttributes(password: password));
    isPasswordRecovery = false;
    final authUser = client.auth.currentUser;
    currentUser = authUser == null ? null : await _loadCloudUser(authUser);
    notifyListeners();
  }

  Future<void> acceptPrivacyNotice(String version) async {
    final user = currentUser;
    if (user == null) {
      throw StateError('Bitte melde dich zuerst an.');
    }
    final acceptedAt = DateTime.now();
    await _repository.acceptPrivacyNotice(
      userId: user.id,
      version: version,
      acceptedAt: acceptedAt,
    );
    currentUser = AppUser(
      id: user.id,
      username: user.username,
      fullName: user.fullName,
      role: user.role,
      createdAt: user.createdAt,
      privacyNoticeVersion: version,
      privacyNoticeAcceptedAt: acceptedAt,
      email: user.email,
      supabaseUserId: user.supabaseUserId,
    );
    users = [
      for (final existing in users)
        if (existing.id == user.id) currentUser! else existing,
    ];
    notifyListeners();
  }

  Future<void> signOut() async {
    final client = supabaseClient;
    if (client != null) {
      await client.auth.signOut();
    }
    currentUser = null;
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_authSubscription?.cancel());
    super.dispose();
  }

  bool canEdit(CrossRecord cross) {
    final user = currentUser;
    if (user == null) return false;
    if (user.isAdmin) return true;
    if (isCloudAuthEnabled && cross.cloudOwnerId != null) {
      return cross.cloudOwnerId == user.supabaseUserId;
    }
    return cross.userId == user.id;
  }

  void setSearch(String value) {
    searchQuery = value;
    notifyListeners();
  }

  void setFilters({
    String? municipality,
    String? condition,
    String? type,
    CrossSort? sort,
  }) {
    if (municipality != null) municipalityFilter = municipality;
    if (condition != null) conditionFilter = condition;
    if (type != null) typeFilter = type;
    if (sort != null) this.sort = sort;
    notifyListeners();
  }

  Future<void> saveCross({
    int? id,
    required String title,
    required String description,
    required String type,
    required String municipality,
    required int conditionId,
    required double latitude,
    required double longitude,
    required List<CrossPhoto> photos,
    int? constructionYear,
    String? material,
    String? inscription,
    String? caretaker,
    String? notes,
    DateTime? lastRenovatedAt,
    double? altitude,
    double? gpsAccuracy,
    List<CrossDocument> documents = const [],
    List<PickedDocumentFile> newDocuments = const [],
  }) async {
    final user = currentUser;
    if (user == null) throw StateError('Bitte melde dich zuerst an.');
    if (latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      throw ArgumentError('Die GPS-Koordinaten sind ungültig.');
    }
    if (constructionYear != null &&
        (constructionYear < 1 || constructionYear > DateTime.now().year)) {
      throw ArgumentError('Das Baujahr ist ungültig.');
    }
    if (material != null &&
        !const {'Holz', 'Stein', 'Metall'}.contains(material)) {
      throw ArgumentError('Das ausgewählte Material ist ungültig.');
    }
    if (lastRenovatedAt != null && lastRenovatedAt.isAfter(DateTime.now())) {
      throw ArgumentError(
        'Das Renovierungsdatum darf nicht in der Zukunft liegen.',
      );
    }
    if (gpsAccuracy != null && gpsAccuracy < 0) {
      throw ArgumentError('Die GPS-Genauigkeit darf nicht negativ sein.');
    }
    if (newDocuments.any(
      (document) => document.fileName.trim().isEmpty || document.bytes.isEmpty,
    )) {
      throw ArgumentError('Ein Dokument ist leer oder hat keinen Dateinamen.');
    }
    CrossRecord? existing;
    if (id != null) {
      for (final cross in crosses) {
        if (cross.id == id) {
          existing = cross;
          break;
        }
      }
      if (existing == null || !canEdit(existing)) {
        throw StateError('Du darfst diesen Eintrag nicht bearbeiten.');
      }
    }
    if (photos.isEmpty &&
        !(existing?.cloudId != null && existing!.photos.isEmpty)) {
      throw ArgumentError('Mindestens ein Foto ist erforderlich.');
    }
    final savedDocumentPaths = <String>[];
    final savedDocuments = [...documents];
    try {
      for (final document in newDocuments) {
        final path = await documentStorage.saveDocument(document);
        savedDocumentPaths.add(path);
        savedDocuments.add(
          CrossDocument(
            documentPath: path,
            fileName: document.fileName,
            mimeType: document.mimeType,
            createdAt: DateTime.now(),
          ),
        );
      }
      await _repository.saveCross(
        id: id,
        cloudOwnerId: user.supabaseUserId,
        title: title,
        description: description,
        type: type,
        municipality: municipality,
        conditionId: conditionId,
        latitude: latitude,
        longitude: longitude,
        userId: user.id,
        photos: photos,
        constructionYear: constructionYear,
        material: material,
        inscription: _optionalText(inscription),
        caretaker: _optionalText(caretaker),
        notes: _optionalText(notes),
        lastRenovatedAt: lastRenovatedAt,
        documents: savedDocuments,
        altitude: altitude,
        gpsAccuracy: gpsAccuracy,
      );
    } catch (error) {
      final cleanupFailures = <String>[];
      for (final path in savedDocumentPaths) {
        try {
          await documentStorage.deleteManagedDocument(path);
        } catch (_) {
          cleanupFailures.add(path);
        }
      }
      if (cleanupFailures.isNotEmpty) {
        throw StateError(
          'Der Eintrag konnte nicht gespeichert werden; '
          '${cleanupFailures.length} gespeicherte Dokumentdatei(en) '
          'konnten nicht bereinigt werden. Ursache: $error',
        );
      }
      rethrow;
    }
    final retainedPaths = savedDocuments
        .map((document) => document.documentPath)
        .toSet();
    final failedDocumentPaths = <String>[];
    for (final document in existing?.documents ?? const <CrossDocument>[]) {
      if (retainedPaths.contains(document.documentPath)) continue;
      try {
        await documentStorage.deleteManagedDocument(document.documentPath);
      } catch (_) {
        failedDocumentPaths.add(document.documentPath);
      }
    }
    await load();
    if (failedDocumentPaths.isNotEmpty) {
      throw StateError(
        'Der Eintrag wurde gespeichert, aber ${failedDocumentPaths.length} '
        'entfernte Dokumentdatei(en) konnten nicht gelöscht werden.',
      );
    }
  }

  Future<CrossPhotoAnalysisSuggestion> analyzeCrossPhotos(
    List<XFile> images,
  ) async {
    if (images.isEmpty) {
      throw ArgumentError.value(images, 'images', 'Darf nicht leer sein.');
    }
    final client = supabaseClient;
    if (client == null) {
      throw StateError('Die KI-Auswertung benötigt eine Supabase-Verbindung.');
    }

    const maxImagesPerRequest = 5;
    const maxBytesPerRequest = 8 * 1024 * 1024;
    final results = <CrossPhotoAnalysisSuggestion>[];
    var pendingImages = <Map<String, String>>[];
    var pendingBytes = 0;

    Future<void> sendPendingImages() async {
      if (pendingImages.isEmpty) return;
      final response = await client.functions.invoke(
        'analyze-cross-photos',
        body: {'images': pendingImages},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError('Die KI-Auswertung ist fehlgeschlagen.');
      }
      final data = response.data;
      if (data is! Map) {
        throw const FormatException('Ungültige Antwort der Fotoanalyse.');
      }
      results.add(
        CrossPhotoAnalysisSuggestion.fromJson(Map<String, dynamic>.from(data)),
      );
      pendingImages = [];
      pendingBytes = 0;
    }

    for (final image in images) {
      final bytes = await image.readAsBytes();
      if (bytes.isEmpty) {
        throw StateError('Ein ausgewähltes Foto ist leer.');
      }
      if (bytes.length > maxBytesPerRequest) {
        throw StateError(
          'Ein Foto ist zu groß für die KI-Auswertung. '
          'Wähle ein kleineres Bild aus.',
        );
      }
      if (pendingImages.length == maxImagesPerRequest ||
          pendingBytes + bytes.length > maxBytesPerRequest) {
        await sendPendingImages();
      }
      pendingImages.add({
        'mimeType': _photoMimeType(image),
        'base64': base64Encode(bytes),
      });
      pendingBytes += bytes.length;
    }
    await sendPendingImages();
    return CrossPhotoAnalysisSuggestion.combine(results);
  }

  String _photoMimeType(XFile image) {
    final mimeType = image.mimeType?.toLowerCase();
    if (mimeType == 'image/jpg') return 'image/jpeg';
    if (mimeType != null && mimeType.startsWith('image/')) return mimeType;
    final extension = image.name.split('.').last.toLowerCase();
    return switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      'heif' => 'image/heif',
      _ => throw StateError('Das Bildformat kann nicht analysiert werden.'),
    };
  }

  Future<void> deleteCross(CrossRecord cross) async {
    if (!canEdit(cross)) {
      throw StateError('Du darfst diesen Eintrag nicht löschen.');
    }
    final client = supabaseClient;
    final cloudId = cross.cloudId;
    final cloudOwnerId = cross.cloudOwnerId;
    if (client != null && cloudId != null && cloudOwnerId != null) {
      final userId = currentUser?.supabaseUserId;
      if (userId == null) {
        throw StateError('Die Cloud-Anmeldung ist nicht mehr aktiv.');
      }
      final current = await client
          .from('crosses')
          .select()
          .eq('id', cloudId)
          .maybeSingle();
      if (current != null) {
        final timestamp = DateTime.now().toUtc().toIso8601String();
        final tombstone = Map<String, Object?>.from(current)
          ..['client_updated_at'] = timestamp
          ..['deleted_at'] = timestamp;
        await client.rpc('sync_cross', params: {'p_cross': tombstone});
      }
    }
    await _repository.deleteCross(cross.id);
    final failedPhotoPaths = <String>[];
    for (final photo in cross.photos) {
      try {
        await photoStorage.deleteManagedPhoto(photo.photoPath);
      } on PhotoStorageException {
        failedPhotoPaths.add(photo.photoPath);
      }
    }
    final failedDocumentPaths = <String>[];
    for (final document in cross.documents) {
      try {
        await documentStorage.deleteManagedDocument(document.documentPath);
      } catch (_) {
        failedDocumentPaths.add(document.documentPath);
      }
    }
    await load();
    if (failedPhotoPaths.isNotEmpty || failedDocumentPaths.isNotEmpty) {
      throw StateError(
        'Der Eintrag wurde gelöscht, aber ${failedPhotoPaths.length} Foto(s) '
        'und ${failedDocumentPaths.length} Dokumentdatei(en) konnten nicht entfernt werden.',
      );
    }
  }

  Future<int> syncCloudCrosses() async {
    final client = supabaseClient;
    final user = currentUser;
    final authUserId = client?.auth.currentUser?.id;
    if (client == null || user == null || authUserId == null) {
      throw StateError('Bitte melde dich für die Cloud-Synchronisierung an.');
    }
    if (user.supabaseUserId != authUserId) {
      throw StateError('Das angemeldete Cloud-Konto ist nicht mehr aktuell.');
    }
    if (isSyncing) {
      throw StateError('Eine Cloud-Synchronisierung läuft bereits.');
    }

    isSyncing = true;
    notifyListeners();
    try {
      final remoteConditions = await client
          .from('conditions')
          .select('id, name, color');
      final conditionIds = <String, String>{
        for (final row in remoteConditions)
          row['name'] as String: row['id'] as String,
      };
      final conditionNames = <String, String>{
        for (final row in remoteConditions)
          row['id'] as String: row['name'] as String,
      };
      final profiles = await client.from('profiles').select('id, full_name');
      final ownerNames = <String, String>{
        for (final profile in profiles)
          profile['id'] as String: profile['full_name'] as String,
      };

      for (final localCross in await _repository.getCrosses()) {
        var cross = localCross;
        if (cross.cloudId == null) {
          if (!user.isAdmin) continue;
          cross = await _repository.setCrossCloudIdentity(
            id: cross.id,
            cloudId: const Uuid().v4(),
            cloudOwnerId: authUserId,
          );
        } else if (cross.cloudOwnerId == null) {
          if (!user.isAdmin && cross.userId != user.id) continue;
          cross = await _repository.setCrossCloudIdentity(
            id: cross.id,
            cloudId: cross.cloudId!,
            cloudOwnerId: authUserId,
          );
        }

        if (cross.cloudOwnerId != authUserId && !user.isAdmin) continue;
        final conditionId = conditionIds[cross.condition.name];
        if (conditionId == null) {
          throw StateError(
            'Der Zustand „${cross.condition.name}“ fehlt in Supabase.',
          );
        }
        final payload = <String, Object?>{
          'id': cross.cloudId,
          'owner_id': cross.cloudOwnerId,
          'title': cross.title,
          'description': cross.description,
          'type': cross.type,
          'municipality': cross.municipality,
          'condition_id': conditionId,
          'latitude': cross.latitude,
          'longitude': cross.longitude,
          'created_at': cross.createdAt.toUtc().toIso8601String(),
          'client_updated_at': cross.updatedAt.toUtc().toIso8601String(),
          'construction_year': cross.constructionYear,
          'material': cross.material,
          'inscription': cross.inscription,
          'caretaker': cross.caretaker,
          'last_renovated_at': cross.lastRenovatedAt == null
              ? null
              : _dateOnly(cross.lastRenovatedAt!),
          'altitude': cross.altitude,
          'gps_accuracy': cross.gpsAccuracy,
          'notes': cross.notes ?? '',
          'deleted_at': null,
        };
        final synced = await client.rpc(
          'sync_cross',
          params: {'p_cross': payload},
        );
        if (synced == null || synced is! Map) {
          throw StateError(
            'Supabase hat kein synchronisiertes Kreuz geliefert.',
          );
        }
        final syncedRow = Map<String, dynamic>.from(synced);
        final revision = syncedRow['revision'];
        if (revision is! num) {
          throw StateError('Die Cloud-Version des Kreuzes ist ungültig.');
        }
        await _repository.setCrossCloudRevision(
          id: cross.id,
          cloudRevision: revision.toInt(),
        );
      }

      final remoteCrosses = await client.from('crosses').select();
      var appliedCount = 0;
      for (final rawRow in remoteCrosses) {
        final row = Map<String, dynamic>.from(rawRow);
        final cloudId = row['id'] as String;
        final local = await _repository.getCrossByCloudId(cloudId);
        if (row['deleted_at'] != null) {
          if (local != null) {
            await _repository.deleteCross(local.id);
            for (final photo in local.photos) {
              await photoStorage.deleteManagedPhoto(photo.photoPath);
            }
            for (final document in local.documents) {
              await documentStorage.deleteManagedDocument(
                document.documentPath,
              );
            }
          }
          continue;
        }

        final conditionId = row['condition_id'] as String;
        final conditionName = conditionNames[conditionId];
        if (conditionName == null) {
          throw StateError(
            'Ein Cloud-Kreuz verwendet einen unbekannten Zustand.',
          );
        }
        var localCondition = conditions.where(
          (condition) => condition.name == conditionName,
        );
        if (localCondition.isEmpty) {
          final conditionRow = remoteConditions.firstWhere(
            (condition) => condition['id'] == row['condition_id'],
          );
          await _repository.saveCondition(
            name: conditionName,
            color: conditionRow['color'] as String,
          );
          conditions = await _repository.getConditions();
          localCondition = conditions.where(
            (condition) => condition.name == conditionName,
          );
        }
        if (localCondition.isEmpty) {
          throw StateError(
            'Der Zustand „$conditionName“ konnte nicht geladen werden.',
          );
        }
        final ownerId = row['owner_id'] as String;
        final ownerName = ownerNames[ownerId];
        if (ownerName == null || ownerName.trim().isEmpty) {
          throw StateError('Für einen Cloud-Eigentümer fehlt das Profil.');
        }
        final owner = await _repository.ensureCloudOwner(
          supabaseUserId: ownerId,
          fullName: ownerName,
        );
        final parsedCross = CrossRecord(
          id: local?.id ?? 0,
          title: row['title'] as String,
          description: row['description'] as String? ?? '',
          type: row['type'] as String,
          municipality: row['municipality'] as String,
          condition: localCondition.single,
          latitude: (row['latitude'] as num).toDouble(),
          longitude: (row['longitude'] as num).toDouble(),
          createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
          updatedAt: DateTime.parse(row['client_updated_at'] as String)
              .toLocal(),
          userId: owner.id,
          creatorName: owner.fullName,
          photos: local?.photos ?? const [],
          municipalityId: local?.municipalityId,
          notes: row['notes'] as String?,
          constructionYear: (row['construction_year'] as num?)?.toInt(),
          material: row['material'] as String?,
          inscription: row['inscription'] as String?,
          caretaker: row['caretaker'] as String?,
          lastRenovatedAt: row['last_renovated_at'] == null
              ? null
              : DateTime.parse(row['last_renovated_at'] as String),
          altitude: (row['altitude'] as num?)?.toDouble(),
          gpsAccuracy: (row['gps_accuracy'] as num?)?.toDouble(),
          documents: local?.documents ?? const [],
          cloudId: cloudId,
          cloudOwnerId: ownerId,
          cloudRevision: (row['revision'] as num).toInt(),
        );
        await _repository.applyCloudCross(
          cross: parsedCross,
          cloudRevision: parsedCross.cloudRevision,
        );
        appliedCount++;
      }

      users = await _repository.getUsers();
      crosses = await _repository.getCrosses();
      lastCloudSyncAt = DateTime.now();
      return appliedCount;
    } finally {
      isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> saveUser({
    int? id,
    required String username,
    required String fullName,
    required String role,
    String? password,
  }) async {
    if (currentUser?.isAdmin != true) {
      throw StateError('Nur Administratoren dürfen Benutzer verwalten.');
    }
    if (username.trim().isEmpty || fullName.trim().isEmpty) {
      throw ArgumentError('Benutzername und Name dürfen nicht leer sein.');
    }
    if (role != 'user' && role != 'admin') {
      throw ArgumentError('Die ausgewählte Rolle ist ungültig.');
    }
    if (password != null && password.isNotEmpty && password.length < 8) {
      throw ArgumentError('Das Passwort muss mindestens 8 Zeichen lang sein.');
    }
    if (id == null && (password == null || password.length < 8)) {
      throw ArgumentError(
        'Für ein neues Konto ist ein Passwort mit mindestens 8 Zeichen erforderlich.',
      );
    }
    await _repository.saveUser(
      id: id,
      username: username,
      fullName: fullName,
      role: role,
      password: password,
    );
    await load();
  }

  Future<void> saveMunicipality({
    String? previousName,
    required String name,
    String district = '',
  }) async {
    if (currentUser?.isAdmin != true) {
      throw StateError('Nur Administratoren dürfen Gemeinden verwalten.');
    }
    if (name.trim().isEmpty) {
      throw ArgumentError('Der Gemeindename darf nicht leer sein.');
    }
    await _repository.saveMunicipality(
      previousName: previousName,
      name: name,
      district: district,
    );
    await load();
  }

  Future<void> saveCondition({
    int? id,
    required String name,
    required String color,
  }) async {
    if (currentUser?.isAdmin != true) {
      throw StateError('Nur Administratoren dürfen Zustände verwalten.');
    }
    if (name.trim().isEmpty ||
        !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color.trim())) {
      throw ArgumentError('Name oder Farbe des Zustands sind ungültig.');
    }
    await _repository.saveCondition(id: id, name: name, color: color);
    await load();
  }

  Future<void> deleteCondition(Condition condition) async {
    if (currentUser?.isAdmin != true) {
      throw StateError('Nur Administratoren dürfen Zustände verwalten.');
    }
    await _repository.deleteCondition(condition.id);
    await load();
  }

  Future<List<HistoryEntry>> getHistoryEntries(int crossId) =>
      _repository.getHistoryEntries(crossId);

  Future<void> deleteMunicipality(String name) async {
    if (currentUser?.isAdmin != true) {
      throw StateError('Nur Administratoren dürfen Gemeinden verwalten.');
    }
    await _repository.deleteMunicipality(name);
    await load();
  }

  Future<void> deleteUser(AppUser user) async {
    if (currentUser?.isAdmin != true) {
      throw StateError('Nur Administratoren dürfen Benutzer verwalten.');
    }
    if (currentUser?.id == user.id) {
      throw StateError(
        'Das gerade angemeldete Konto kann nicht gelöscht werden.',
      );
    }
    await _repository.deleteUser(user.id);
    await load();
  }

  double distanceTo(CrossRecord cross, double latitude, double longitude) {
    const earthRadiusMeters = 6371000.0;
    final latitude1 = _radians(latitude);
    final latitude2 = _radians(cross.latitude);
    final latitudeDelta = latitude2 - latitude1;
    final longitudeDelta = _radians(cross.longitude - longitude);
    final a =
        math.sin(latitudeDelta / 2) * math.sin(latitudeDelta / 2) +
        math.cos(latitude1) *
            math.cos(latitude2) *
            math.sin(longitudeDelta / 2) *
            math.sin(longitudeDelta / 2);
    return earthRadiusMeters * 2 * math.asin(math.sqrt(a));
  }

  double _radians(double value) => value * math.pi / 180;

  String? _optionalText(String? value) {
    final normalized = value?.trim() ?? '';
    return normalized.isEmpty ? null : normalized;
  }

  String _dateOnly(DateTime value) => value.toIso8601String().substring(0, 10);
}
