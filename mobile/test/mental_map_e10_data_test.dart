// Etapa 10: máximo real no extrator, chaves severity_*, número pt-BR.
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/theme/app_severity.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_aggregator.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/glass/map_night.dart';
import 'package:terapia_esquema/features/results/domain/category_result.dart';
import 'package:terapia_esquema/features/results/domain/patient_result_detail.dart';
import 'package:terapia_esquema/features/results/domain/questionnaire_response_status.dart';
import 'package:terapia_esquema/features/results/domain/result_snapshot.dart';
import 'package:terapia_esquema/features/results/domain/scoring_schema_result.dart';
import 'package:terapia_esquema/features/results/domain/scoring_snapshot.dart';

void main() {
  test('extrator preenche maxPossibleScore a partir do snapshot', () {
    const detail = PatientResultDetail(
      id: 'r1',
      patientId: 'p1',
      questionnaireId: 'q1',
      questionnaireCode: 'YSQ_L3',
      questionnaireName: 'YSQ-L3',
      status: QuestionnaireResponseStatus.completed,
      answers: [],
      categoryResults: [
        CategoryResult(
          id: 'c1',
          categoryName: 'Geral',
          averageScore: 2,
          snapshot: ResultSnapshot(
            version: ScoringSnapshot.demoVersion,
            scoring: ScoringSnapshot(
              schemas: [
                ScoringSchemaResult(
                  id: 's1',
                  code: 'YSQ_SCHEMA_A',
                  name: 'A',
                  weightedScore: 20,
                  maxPossibleScore: 36,
                ),
                ScoringSchemaResult(
                  id: 's2',
                  code: 'YSQ_SCHEMA_B',
                  name: 'B',
                  weightedScore: 19,
                ),
              ],
            ),
          ),
        ),
      ],
    );
    final h = extractScoreHighlights(detail, schemasFirst: true);
    final a = h.firstWhere((x) => x.name == 'A');
    final b = h.firstWhere((x) => x.name == 'B');
    expect(a.maxPossibleScore, 36);
    expect(b.maxPossibleScore, isNull, reason: 'desconhecido = null');
  });

  test('severity_* vira a cor de AppSeverity (e as chaves antigas seguem)', () {
    expect(mapSeverityOf('severity_low'), AppSeverity.low);
    expect(mapSeverityOf('severity_moderate'), AppSeverity.moderate);
    expect(mapSeverityOf('severity_high'), AppSeverity.high);
    expect(mapSeverityOf('green'), AppSeverity.low);
    expect(mapSeverityOf('red'), AppSeverity.critical);
    expect(mapSeverityOf('???'), AppSeverity.none);
    expect(mapSeverityOf(null), AppSeverity.none);
  });

  test('número pt-BR: inteiro sem casas, 1 casa com vírgula', () {
    expect(mapFormatNumber(20), '20');
    expect(mapFormatNumber(20.0), '20');
    expect(mapFormatNumber(4.8), '4,8');
    expect(mapFormatNumber(19.5), '19,5');
    expect(mapFormatNumber(36), '36');
    expect(mapFormatNumber(87.04), '87');
  });

  test('trilha = escore / máximo real; sem máximo = sem trilha', () {
    expect(mapTrailFraction(24, 30), closeTo(.8, 1e-9));
    expect(mapTrailFraction(30, 30), 1.0);
    expect(mapTrailFraction(40, 30), 1.0);
    expect(mapTrailFraction(24, null), isNull);
    expect(mapTrailFraction(24, 0), isNull);
    expect(mapTrailFraction(null, 30), isNull);
  });
}
