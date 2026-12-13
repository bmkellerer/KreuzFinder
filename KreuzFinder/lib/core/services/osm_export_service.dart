import '../../domain/entities/cross_record.dart';

class OsmExportService {
  const OsmExportService();

  String createXml(List<CrossRecord> crosses) {
    final existingCrosses = crosses
        .where((cross) => cross.condition.name != 'Entfernt')
        .toList();
    final xml = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<osm version="0.6" generator="KreuzFinder">\n',
    );
    for (var index = 0; index < existingCrosses.length; index++) {
      final cross = existingCrosses[index];
      final historicValue = _historicValue(cross.type);
      xml
        ..write(
          '  <node id="-${index + 1}" version="0" '
          'lat="${cross.latitude.toStringAsFixed(7)}" '
          'lon="${cross.longitude.toStringAsFixed(7)}">\n',
        )
        ..write('    <tag k="historic" v="${_escapeXml(historicValue)}"/>\n');
      if (cross.type == 'Kapelle') {
        xml.write('    <tag k="building" v="chapel"/>\n');
      }
      _writeTag(xml, 'name', cross.title);
      _writeTag(xml, 'material', _osmMaterial(cross.material));
      _writeTag(xml, 'start_date', cross.constructionYear?.toString());
      _writeTag(xml, 'inscription', cross.inscription);
      _writeTag(xml, 'description', cross.description);
      xml.write('  </node>\n');
    }
    xml.write('</osm>\n');
    return xml.toString();
  }

  String _historicValue(String type) => switch (type) {
    'Feldkreuz' || 'Flurkreuz' || 'Wegekreuz' => 'wayside_cross',
    'Marterl' || 'Bildstock' => 'wayside_shrine',
    'Kapelle' => 'wayside_chapel',
    _ => 'memorial',
  };

  String? _osmMaterial(String? material) => switch (material) {
    'Holz' => 'wood',
    'Stein' => 'stone',
    'Metall' => 'metal',
    _ => null,
  };

  void _writeTag(StringBuffer xml, String key, String? value) {
    if (value == null || value.trim().isEmpty) return;
    xml.write('    <tag k="$key" v="${_escapeXml(value.trim())}"/>\n');
  }

  String _escapeXml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}
