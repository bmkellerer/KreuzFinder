import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sqflite/sqflite.dart' show databaseFactory;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart'
    show databaseFactoryFfiWeb;

import 'app.dart';
import 'core/services/document_storage_factory.dart';
import 'data/database/app_database.dart';
import 'core/services/photo_storage_factory.dart';
import 'data/datasources/sqlite_cross_data_source.dart';
import 'data/repositories/sqlite_cross_repository.dart';
import 'state/app_controller.dart';
import 'state/providers.dart';
import 'core/services/url_strategy.dart';

const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (_supabaseUrl.isEmpty != _supabasePublishableKey.isEmpty) {
    throw StateError(
      'SUPABASE_URL und SUPABASE_PUBLISHABLE_KEY müssen gemeinsam gesetzt sein.',
    );
  }
  if (_supabaseUrl.isNotEmpty) {
    await Supabase.initialize(
      url: _supabaseUrl,
      publishableKey: _supabasePublishableKey,
    );
  }
  configureUrlStrategy();
  if (kIsWeb) databaseFactory = databaseFactoryFfiWeb;
  final controller = AppController(
    SqliteCrossRepository(SqliteCrossDataSource(AppDatabase.instance)),
    createPhotoStorageService(),
    createDocumentStorageService(),
    supabaseClient: _supabaseUrl.isEmpty ? null : Supabase.instance.client,
  );
  await controller.load();
  runApp(
    ProviderScope(
      overrides: [
        appControllerProvider.overrideWith((ref) => controller),
        photoStorageProvider.overrideWithValue(controller.photoStorage),
        documentStorageProvider.overrideWithValue(controller.documentStorage),
      ],
      child: const KreuzFinderApp(),
    ),
  );
}
