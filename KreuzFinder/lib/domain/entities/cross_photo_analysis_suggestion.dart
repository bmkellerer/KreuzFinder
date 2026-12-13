import 'cross_type.dart';

class CrossPhotoAnalysisSuggestion {
  const CrossPhotoAnalysisSuggestion({
    required this.crossType,
    required this.crossTypeConfidence,
    required this.material,
    required this.materialConfidence,
    required this.municipality,
    required this.warnings,
  });

  final String? crossType;
  final double crossTypeConfidence;
  final String? material;
  final double materialConfidence;
  final String? municipality;
  final List<String> warnings;

  factory CrossPhotoAnalysisSuggestion.fromJson(Map<String, dynamic> json) {
    final crossType = _optionalValue(
      json['crossType'],
      'crossType',
      crossTypes.toSet(),
    );
    final material = _optionalValue(json['material'], 'material', const {
      'Holz',
      'Stein',
      'Metall',
    });
    final municipalityValue = json['municipality'];
    if (municipalityValue != null && municipalityValue is! String) {
      throw const FormatException('Ungültiger Gemeindevorschlag.');
    }
    final municipality = municipalityValue is String
        ? municipalityValue.trim()
        : null;
    final rawWarnings = json['warnings'];
    if (rawWarnings is! List ||
        rawWarnings.any((warning) => warning is! String)) {
      throw const FormatException('Ungültige Hinweise zur Fotoanalyse.');
    }

    return CrossPhotoAnalysisSuggestion(
      crossType: crossType,
      crossTypeConfidence: _confidence(json['crossTypeConfidence']),
      material: material,
      materialConfidence: _confidence(json['materialConfidence']),
      municipality: municipality?.isEmpty == true ? null : municipality,
      warnings: List<String>.unmodifiable(rawWarnings.cast<String>()),
    );
  }

  static CrossPhotoAnalysisSuggestion combine(
    List<CrossPhotoAnalysisSuggestion> results,
  ) {
    if (results.isEmpty) {
      throw ArgumentError.value(results, 'results', 'Darf nicht leer sein.');
    }
    final crossType = _highestConfidence(
      results,
      (result) => result.crossType,
      (result) => result.crossTypeConfidence,
    );
    final material = _highestConfidence(
      results,
      (result) => result.material,
      (result) => result.materialConfidence,
    );
    final municipalities = results
        .map((result) => result.municipality)
        .whereType<String>()
        .toSet();
    final warnings = results
        .expand((result) => result.warnings)
        .toSet()
        .toList();
    if (municipalities.length > 1) {
      warnings.add(
        'Die Fotos zeigen unterschiedliche Gemeinden; die Gemeinde wurde nicht übernommen.',
      );
    }

    return CrossPhotoAnalysisSuggestion(
      crossType: crossType?.value,
      crossTypeConfidence: crossType?.confidence ?? 0,
      material: material?.value,
      materialConfidence: material?.confidence ?? 0,
      municipality: municipalities.length == 1 ? municipalities.single : null,
      warnings: List<String>.unmodifiable(warnings),
    );
  }

  static String? _optionalValue(
    Object? value,
    String field,
    Set<String> allowedValues,
  ) {
    if (value == null || value == '') return null;
    if (value is! String || !allowedValues.contains(value)) {
      throw FormatException('Ungültiger Vorschlag für $field.');
    }
    return value;
  }

  static double _confidence(Object? value) {
    if (value is! num || value < 0 || value > 1) {
      throw const FormatException('Ungültige Sicherheit der Fotoanalyse.');
    }
    return value.toDouble();
  }

  static ({String value, double confidence})? _highestConfidence(
    List<CrossPhotoAnalysisSuggestion> results,
    String? Function(CrossPhotoAnalysisSuggestion) valueOf,
    double Function(CrossPhotoAnalysisSuggestion) confidenceOf,
  ) {
    final matches = results.where((result) => valueOf(result) != null);
    if (matches.isEmpty) return null;
    final best = matches.reduce(
      (a, b) => confidenceOf(a) >= confidenceOf(b) ? a : b,
    );
    return (value: valueOf(best)!, confidence: confidenceOf(best));
  }
}
