import 'package:flutter_test/flutter_test.dart';

import 'package:kreuz_finder/core/services/cross_export_service.dart';
import 'package:kreuz_finder/domain/entities/condition.dart';
import 'package:kreuz_finder/domain/entities/cross_record.dart';

void main() {
  final cross = CrossRecord(
    id: 8,
    title: 'Kreuz, "Am Weg"',
    description: 'Erste Zeile\nZweite Zeile',
    type: 'Feldkreuz',
    municipality: 'Dorf & Tal',
    condition: const Condition(id: 1, name: 'Gut', color: '#8BC34A'),
    latitude: 48.2,
    longitude: 11.6,
    altitude: 520.5,
    createdAt: DateTime.utc(2025, 1, 2),
    updatedAt: DateTime.utc(2025, 1, 3),
    userId: 4,
    creatorName: 'Alex',
    photos: const [],
    constructionYear: 1884,
  );

  test('CSV escapes delimiters, quotes, and line breaks', () {
    final result = const CrossExportService().createExport([
      cross,
    ], CrossExportFormat.csv);

    expect(result.extension, 'csv');
    expect(result.content, contains('"Kreuz, ""Am Weg"""'));
    expect(result.content, contains('"Dorf & Tal"'));
    expect(result.content, contains('1884'));
  });

  test('JSON exports location and metadata as structured values', () {
    final result = const CrossExportService().createExport([
      cross,
    ], CrossExportFormat.json);

    expect(result.extension, 'json');
    expect(result.content, contains('"latitude": 48.2'));
    expect(result.content, contains('"constructionYear": 1884'));
    expect(result.content, contains('"municipalityId": null'));
  });

  test('GPX exports valid waypoint coordinates and escapes XML values', () {
    final result = const CrossExportService().createExport([
      cross,
    ], CrossExportFormat.gpx);

    expect(result.extension, 'gpx');
    expect(result.content, contains('<wpt lat="48.2" lon="11.6">'));
    expect(result.content, contains('<ele>520.5</ele>'));
    expect(result.content, contains('<name>Kreuz, &quot;Am Weg&quot;</name>'));
    expect(result.content, contains('Dorf &amp; Tal'));
  });
}
