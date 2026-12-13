import 'package:flutter_test/flutter_test.dart';

import 'package:kreuz_finder/core/services/osm_export_service.dart';
import 'package:kreuz_finder/core/services/public_cross_link.dart';
import 'package:kreuz_finder/domain/entities/condition.dart';
import 'package:kreuz_finder/domain/entities/cross_record.dart';

void main() {
  final cross = CrossRecord(
    id: 1,
    title: 'Feldkreuz & Dorf',
    description: 'Am alten Weg',
    type: 'Feldkreuz',
    municipality: 'Dorfheim',
    condition: const Condition(id: 1, name: 'Gut', color: '#8BC34A'),
    latitude: 48.1234567,
    longitude: 11.7654321,
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
    userId: 1,
    creatorName: 'Administrator',
    photos: const [],
    constructionYear: 1884,
    material: 'Stein',
    inscription: 'Gott schütze & bewahre',
    caretaker: 'Private Person',
  );

  test('exports escaped public tags without caretaker details', () {
    final xml = const OsmExportService().createXml([cross]);

    expect(xml, contains('historic" v="wayside_cross"'));
    expect(xml, contains('name" v="Feldkreuz &amp; Dorf"'));
    expect(xml, contains('material" v="stone"'));
    expect(xml, contains('start_date" v="1884"'));
    expect(xml, contains('inscription" v="Gott schütze &amp; bewahre"'));
    expect(xml, isNot(contains('Private Person')));
  });

  test('does not export removed crosses as present map features', () {
    final xml = const OsmExportService().createXml([
      CrossRecord(
        id: 2,
        title: 'Entferntes Wegkreuz',
        description: '',
        type: 'Wegekreuz',
        municipality: 'Dorfheim',
        condition: const Condition(id: 5, name: 'Entfernt', color: '#757575'),
        latitude: 48,
        longitude: 11,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        userId: 1,
        creatorName: 'Administrator',
        photos: const [],
      ),
    ]);

    expect(xml, isNot(contains('<node ')));
  });

  test('creates a configurable public cross detail link for QR codes', () {
    final uri = PublicCrossLink.forCross(cross.id);

    expect(uri.host, 'meine-domain.de');
    expect(uri.path, '/cross/1');
  });
}
