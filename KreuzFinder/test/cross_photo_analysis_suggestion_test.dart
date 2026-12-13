import 'package:flutter_test/flutter_test.dart';
import 'package:kreuz_finder/domain/entities/cross_photo_analysis_suggestion.dart';

void main() {
  Map<String, dynamic> suggestion({
    String crossType = '',
    double crossTypeConfidence = 0,
    String material = '',
    double materialConfidence = 0,
    String? municipality,
    List<String> warnings = const [],
  }) => {
    'crossType': crossType,
    'crossTypeConfidence': crossTypeConfidence,
    'material': material,
    'materialConfidence': materialConfidence,
    'municipality': municipality,
    'warnings': warnings,
  };

  test('validates proposals and normalizes blank municipality', () {
    final parsed = CrossPhotoAnalysisSuggestion.fromJson(
      suggestion(
        crossType: 'Feldkreuz',
        crossTypeConfidence: 0.88,
        material: 'Stein',
        materialConfidence: 0.93,
        municipality: '  Dorfheim  ',
      ),
    );

    expect(parsed.crossType, 'Feldkreuz');
    expect(parsed.material, 'Stein');
    expect(parsed.municipality, 'Dorfheim');
    expect(
      CrossPhotoAnalysisSuggestion.fromJson(suggestion(municipality: '   '))
          .municipality,
      isNull,
    );
    expect(
      () => CrossPhotoAnalysisSuggestion.fromJson(
        suggestion(crossType: 'Unbekannt'),
      ),
      throwsFormatException,
    );
  });

  test(
    'combines highest-confidence proposals and warns on conflicting places',
    () {
      final combined = CrossPhotoAnalysisSuggestion.combine([
        CrossPhotoAnalysisSuggestion.fromJson(
          suggestion(
            crossType: 'Feldkreuz',
            crossTypeConfidence: 0.6,
            material: 'Holz',
            materialConfidence: 0.8,
            municipality: 'Dorfheim',
            warnings: ['GPS fehlt in einem Foto.'],
          ),
        ),
        CrossPhotoAnalysisSuggestion.fromJson(
          suggestion(
            crossType: 'Wegekreuz',
            crossTypeConfidence: 0.9,
            material: 'Stein',
            materialConfidence: 0.7,
            municipality: 'Waldkirchen',
          ),
        ),
      ]);

      expect(combined.crossType, 'Wegekreuz');
      expect(combined.material, 'Holz');
      expect(combined.municipality, isNull);
      expect(
        combined.warnings,
        contains(
          'Die Fotos zeigen unterschiedliche Gemeinden; die Gemeinde wurde nicht übernommen.',
        ),
      );
      expect(combined.warnings, contains('GPS fehlt in einem Foto.'));
    },
  );
}
