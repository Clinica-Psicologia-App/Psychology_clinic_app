// Etapa 10, ciclo 1: caminho real snapshot → aggregator → builder → folha.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/theme/app_severity.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_data.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_case_map_builder.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_aggregator.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_hub_builder.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_node_detail.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_questionnaire_block.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/glass/map_night.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/mental_map_widgets.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/results/domain/category_result.dart';
import 'package:terapia_esquema/features/results/domain/patient_result_detail.dart';
import 'package:terapia_esquema/features/results/domain/questionnaire_response_status.dart';
import 'package:terapia_esquema/features/results/domain/result_snapshot.dart';
import 'package:terapia_esquema/features/results/domain/scoring_schema_result.dart';
import 'package:terapia_esquema/features/results/domain/scoring_severity.dart';
import 'package:terapia_esquema/features/results/domain/scoring_snapshot.dart';

PatientResultDetail _snapshot(List<ScoringSchemaResult> schemas) =>
    PatientResultDetail(
      id: 'r1',
      patientId: 'p1',
      questionnaireId: 'q1',
      questionnaireCode: 'YSQ_FOUNDATION_V1',
      questionnaireName: 'YSQ-L3',
      status: QuestionnaireResponseStatus.completed,
      answers: const [],
      categoryResults: [
        CategoryResult(
          id: 'c1',
          categoryName: 'Geral',
          averageScore: 2,
          snapshot: ResultSnapshot(
            version: ScoringSnapshot.demoVersion,
            scoring: ScoringSnapshot(schemas: schemas),
          ),
        ),
      ],
    );

/// snapshot → aggregator → builder do mapa → detalhe do nó Esquemas.
MentalMapNodeDetail _schemasDetail(
  List<ScoringSchemaResult> schemas,
  ProfileRole role,
) {
  final block = blockWithHighlights(
    const MentalMapQuestionnaireBlock(
      responseId: 'r1',
      questionnaireCode: 'YSQ_FOUNDATION_V1',
      questionnaireName: 'YSQ-L3',
      highlights: [],
    ),
    _snapshot(schemas),
  );
  final map = buildMentalCaseMap(
    patientName: 'Teste',
    questionnaires: [block],
    activeProblems: const [],
    activeGoals: const [],
    recentCheckIn: null,
    timelineEvents: const [],
    genogramData: const GenogramData(people: [], relationships: []),
  );
  final node = map.primaryNodes.firstWhere((n) => n.id == 'schemas');
  return buildMentalMapNodeDetail(node: node, role: role, patientId: 'p1');
}

const _sevHigh =
    ScoringSeverity(label: 'Ativado', colorKey: 'severity_high');

Future<void> _show(
  WidgetTester t,
  MentalMapNodeDetail detail, {
  required bool severity,
}) async {
  t.view.physicalSize = const Size(400, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: MentalMapNodeDetailSheet(
        detail: detail,
        showSeverity: severity,
        accent: const Color(0xFF7B5CF6),
        icon: Icons.psychology_outlined,
        onPrimaryTap: () {},
      ),
    ),
  ));
  await t.pump(const Duration(milliseconds: 400));
}

void main() {
  final schemas = [
    const ScoringSchemaResult(
      id: 's1',
      code: 'YSQ_SCHEMA_DEFECTIVENESS',
      name: 'Defectividade / Vergonha',
      weightedScore: 24,
      maxPossibleScore: 30,
      severity: _sevHigh,
    ),
    const ScoringSchemaResult(
      id: 's2',
      code: 'YSQ_SCHEMA_ABANDONMENT',
      name: 'Abandono / Instabilidade',
      weightedScore: 19.5,
      maxPossibleScore: 30,
      severity: ScoringSeverity(
          label: 'Parcialmente ativado', colorKey: 'severity_moderate'),
    ),
    const ScoringSchemaResult(
      id: 's3',
      code: 'YSQ_SCHEMA_FAILURE',
      name: 'Fracasso',
      weightedScore: 12,
    ),
  ];

  test('builder leva o máximo e o nível de forma estruturada', () {
    final d = _schemasDetail(schemas, ProfileRole.psychologist);
    expect(d.itemScores.length, d.items.length);
    final first = d.itemScores.first!;
    expect(first.score, 24);
    expect(first.maxPossibleScore, 30);
    expect(first.levelLabel, 'Ativado', reason: 'rótulo do snapshot');
    expect(first.severityColorKey, 'severity_high');
    expect(d.itemScores[2]!.maxPossibleScore, isNull);
    // o rótulo textual também reconhece severity_*
    expect(d.items.first, 'Defectividade / Vergonha — Ativado');
    expect(d.itemScores[2]!.levelLabel, isNull, reason: 'sem rótulo = sem texto');
  });

  testWidgets('psicóloga: "24 de 30", trilha 80% e nível colorido',
      (t) async {
    final d = _schemasDetail(schemas, ProfileRole.psychologist);
    await _show(t, d, severity: true);
    expect(find.text('24'), findsOneWidget);
    expect(find.text('de 30'), findsNWidgets(2));
    expect(find.text('19,5'), findsOneWidget);
    final trails = t.widgetList<LightTrailBar>(find.byType(LightTrailBar));
    expect(trails.length, 2, reason: 'sem máximo = sem trilha (Fracasso)');
    expect(trails.first.fraction, closeTo(.8, .001));
    expect(trails.first.color, AppSeverity.high.color);
    expect(find.text('Ativado'), findsOneWidget);
    expect(find.text('Parcialmente ativado'), findsOneWidget);
    expect(find.text('Elevado'), findsNothing, reason: 'não inventa texto');
    expect(t.takeException(), isNull);
  });

  testWidgets('paciente: mesmo conteúdo em tom neutro e nível discreto',
      (t) async {
    final d = _schemasDetail(schemas, ProfileRole.patient);
    await _show(t, d, severity: false);
    final primary = AppTheme.light.colorScheme.primary;
    expect(find.text('de 30'), findsNWidgets(2));
    expect(
        t.widgetList<LightTrailBar>(find.byType(LightTrailBar)).every(
            (b) => b.color == primary),
        isTrue);
    expect(
        t.widgetList<ScoreBadge>(find.byType(ScoreBadge)).every(
            (b) => b.color == primary),
        isTrue);
    expect(t.widgetList<RankNode>(find.byType(RankNode)).every(
            (r) => r.color == primary),
        isTrue);
    final lvl = t.widget<Text>(find.text('Ativado'));
    expect(lvl.style?.color, isNot(AppSeverity.high.color));
    expect(lvl.style?.fontWeight, isNot(FontWeight.w700));
  });

  testWidgets('escore negativo: parser do texto e do dado estruturado',
      (t) async {
    // dado estruturado
    final d = _schemasDetail(const [
      ScoringSchemaResult(
        id: 'n1',
        code: 'YSQ_SCHEMA_NEG',
        name: 'Negativo',
        weightedScore: -3.5,
        maxPossibleScore: 30,
      ),
    ], ProfileRole.psychologist);
    await _show(t, d, severity: true);
    expect(find.text('-3,5'), findsOneWidget);
    expect(
        t.widget<LightTrailBar>(find.byType(LightTrailBar)).fraction, 0.0);
    // texto livre (sem dado estruturado): negativo e decimal com ponto/vírgula
    await _show(
      t,
      const MentalMapNodeDetail(
        id: 'modes',
        title: 'Modos',
        items: ['A -3,5', 'B 4.8', 'C 7,5/10'],
        dataSource: 'YAMI',
        ctaLabel: 'Abrir',
      ),
      severity: true,
    );
    expect(find.text('-3,5'), findsOneWidget);
    expect(find.text('4,8'), findsOneWidget);
    expect(find.text('7,5'), findsOneWidget);
    expect(find.text('de 10'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Semantics: nome, escore pt-BR, "de N" e nível (psicóloga)',
      (t) async {
    final h = t.ensureSemantics();
    final d = _schemasDetail(schemas, ProfileRole.psychologist);
    await _show(t, d, severity: true);
    expect(find.bySemanticsLabel('Defectividade / Vergonha, 24 de 30, Ativado'),
        findsOneWidget);
    expect(
        find.bySemanticsLabel('Abandono / Instabilidade, 19,5 de 30, '
            'Parcialmente ativado'),
        findsOneWidget);
    // sem máximo e sem nível: só nome e escore
    expect(find.bySemanticsLabel('Fracasso, 12'), findsOneWidget);
    h.dispose();
  });

  testWidgets('Semantics da paciente: mesmo texto, sem cor', (t) async {
    final h = t.ensureSemantics();
    final d = _schemasDetail(schemas, ProfileRole.patient);
    await _show(t, d, severity: false);
    expect(find.bySemanticsLabel('Defectividade / Vergonha, 24 de 30, Ativado'),
        findsOneWidget);
    expect(find.bySemanticsLabel('Fracasso, 12'), findsOneWidget);
    h.dispose();
  });
}
