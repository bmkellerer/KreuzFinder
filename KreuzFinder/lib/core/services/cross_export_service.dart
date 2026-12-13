import 'dart:convert';
import 'dart:typed_data';

import '../../domain/entities/cross_record.dart';

enum CrossExportFormat { csv, json, gpx }

class CrossExportData {
  const CrossExportData({
    required this.extension,
    required this.mimeType,
    required this.content,
  });

  final String extension;
  final String mimeType;
  final String content;

  Uint8List get bytes => Uint8List.fromList(utf8.encode(content));
}

class CrossExportService {
  const CrossExportService();

  CrossExportData createExport(
    List<CrossRecord> crosses,
    CrossExportFormat format,
  ) {
    return switch (format) {
      CrossExportFormat.csv => CrossExportData(
        extension: 'csv',
        mimeType: 'text/csv',
        content: _toCsv(crosses),
      ),
      CrossExportFormat.json => CrossExportData(
        extension: 'json',
        mimeType: 'application/json',
        content: const JsonEncoder.withIndent('  ')
            .convert([for (final cross in crosses) _toJson(cross)]),
      ),
      CrossExportFormat.gpx => CrossExportData(
        extension: 'gpx',
        mimeType: 'application/gpx+xml',
        content: _toGpx(crosses),
      ),
    };
  }

  static const _csvHeaders = [
    'id',
    'title',
    'description',
    'type',
    'municipality',
    'condition',
    'latitude',
    'longitude',
    'altitude',
    'gpsAccuracy',
    'createdAt',
    'updatedAt',
    'creator',
    'constructionYear',
    'material',
    'inscription',
    'caretaker',
    'lastRenovatedAt',
    'notes',
    'photoCount',
    'documentCount',
  ];

  String _toCsv(List<CrossRecord> crosses) {
    final rows = <List<Object?>>[
      _csvHeaders,
      for (final cross in crosses)
        [
          cross.id,
          cross.title,
          cross.description,
          cross.type,
          cross.municipality,
          cross.condition.name,
          cross.latitude,
          cross.longitude,
          cross.altitude,
          cross.gpsAccuracy,
          cross.createdAt.toIso8601String(),
          cross.updatedAt.toIso8601String(),
          cross.creatorName,
          cross.constructionYear,
          cross.material,
          cross.inscription,
          cross.caretaker,
          cross.lastRenovatedAt?.toIso8601String(),
          cross.notes,
          cross.photoCount,
          cross.documents.length,
        ],
    ];
    return '${rows.map((row) => row.map(_csvCell).join(',')).join('\r\n')}\r\n';
  }

  String _csvCell(Object? value) {
    final text = value?.toString() ?? '';
    return '"${text.replaceAll('"', '""')}"';
  }

  Map<String, Object?> _toJson(CrossRecord cross) => {
    'id': cross.id,
    'title': cross.title,
    'description': cross.description,
    'type': cross.type,
    'municipality': cross.municipality,
    'municipalityId': cross.municipalityId,
    'condition': {
      'id': cross.condition.id,
      'name': cross.condition.name,
      'color': cross.condition.color,
    },
    'location': {
      'latitude': cross.latitude,
      'longitude': cross.longitude,
      'altitude': cross.altitude,
      'gpsAccuracy': cross.gpsAccuracy,
    },
    'createdAt': cross.createdAt.toIso8601String(),
    'updatedAt': cross.updatedAt.toIso8601String(),
    'creator': {'id': cross.userId, 'name': cross.creatorName},
    'constructionYear': cross.constructionYear,
    'material': cross.material,
    'inscription': cross.inscription,
    'caretaker': cross.caretaker,
    'lastRenovatedAt': cross.lastRenovatedAt?.toIso8601String(),
    'notes': cross.notes,
    'photoCount': cross.photoCount,
    'documentCount': cross.documents.length,
  };

  String _toGpx(List<CrossRecord> crosses) {
    final waypoints = crosses
        .map((cross) {
          final elevation = cross.altitude == null
              ? ''
              : '<ele>${cross.altitude}</ele>';
          final description = [
            if (cross.municipality.isNotEmpty)
              'Gemeinde: ${cross.municipality}',
            'Zustand: ${cross.condition.name}',
            if (cross.creatorName.isNotEmpty)
              'Erfasst von: ${cross.creatorName}',
            if (cross.description.isNotEmpty) cross.description,
          ].join('\n');
          return '  <wpt lat="${cross.latitude}" lon="${cross.longitude}">'
              '$elevation'
              '<name>${_xml(cross.title)}</name>'
              '<desc>${_xml(description)}</desc>'
              '<type>${_xml(cross.type)}</type>'
              '</wpt>';
        })
        .join('\n');
    return '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<gpx version="1.1" creator="KreuzFinder" '
        'xmlns="http://www.topografix.com/GPX/1/1">\n'
        '$waypoints\n'
        '</gpx>\n';
  }

  String _xml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}
