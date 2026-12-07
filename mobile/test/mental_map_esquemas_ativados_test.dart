import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_aggregator.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_data.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_questionnaire_block.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_tree.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_tree_builder.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/results/domain/category_result.dart';
import 'package:terapia_esquema/features/results/domain/patient_result_detail.dart';
import 'package:terapia_esquema/features/results/domain/questionnaire_response_status.dart';
import 'package:terapia_esquema/features/results/domain/result_snapshot.dart';
import 'package:terapia_esquema/features/results/domain/schema_activation.dart';
import 'package:terapia_esquema/features/results/domain/scoring_schema_result.dart';
import 'package:terapia_esquema/features/results/domain/scoring_severity.dart';
import 'package:terapia_esquema/features/results/domain/scoring_snapshot.dart';

/// R1: o nó Esquemas mostra direto TODOS os ativados (média ≥ 4,0 ou marcados
/// pela psicóloga), do mais alto ao mais baixo; sem nenhum, os 5 mais
/// pontuados com a frase que explica. Dados fictícios.

const _codes = [
  'YSQ_SCHEMA_ABANDONMENT_INSTABILITY',
  'YSQ_SCHEMA_MISTRUST_ABUSE',
  'YSQ_SCHEMA_EMOTIONAL_DEPRIVATION',
  'YSQ_SCHEMA_DEFECTIVENESS_SHAME',
  'YSQ_SCHEMA_SOCIAL_ISOLATION',
  'YSQ_SCHEMA_DEPENDENCE_INCOMPETENCE',
  'YSQ_SCHEMA_VULNERABILITY',
  'YSQ_SCHEMA_ENMESHMENT_UNDEVELOPED_SELF',
  'YSQ_SCHEMA_FAILURE',
  'YSQ_SCHEMA_ENTITLEMENT_GRANDIOSITY',
  'YSQ_SCHEMA_INSUFFICIENT_SELF_CONTROL',
  'YSQ_SCHEMA_SUBJUGATION',
];

/// Esquema [i] com média [avg] (o ponderado fica numa escala diferente, como
/// no YSQ real: não pode decidir a ativação).
ScoringSchemaResult _s(int i, double avg) => ScoringSchemaResult(
      id: 's$i',
      code: _codes[i],
      name: 'Esquema $i',
      averageScore: avg,
      weightedScore: avg * 5,
      severity:
          const ScoringSeverity(label: 'Ativado', colorKey: 'severity_high'),
    );

PatientResultDetail _detail(List<ScoringSchemaResult> schemas) =>
    PatientResultDetail(
      id: 'r1',
      patientId: 'p1',
      questionnaireId: 'q1',
      questionnaireCode: 'YSQ_FOUNDATION_V1',
      questionnaireName: 'YSQ',
      status: QuestionnaireResponseStatus.completed,
      answers: const [],
      categoryResults: [
        CategoryResult(
          id: 'c1',
          categoryName: 'Geral',
          snapshot: ResultSnapshot(
            version: ScoringSnapshot.demoVersion,
            scoring: ScoringSnapshot(schemas: schemas),
          ),
        ),
      ],
    );

SchemaActivation _manual(int i, {String? obs}) => SchemaActivation(
      id: 'a$i',
      questionnaireResponseId: 'r1',
      schemaCode: _codes[i],
      schemaName: 'Esquema $i',
      psiObservation: obs,
      activatedByProfileId: 'psi',
      createdAt: DateTime(2026, 12, 1),
    );

MentalMapQuestionnaireBlock _block(
  List<ScoringSchemaResult> schemas, {
  List<SchemaActivation> activations = const [],
}) =>
    blockWithHighlights(
      const MentalMapQuestionnaireBlock(
        responseId: 'r1',
        questionnaireCode: 'YSQ_FOUNDATION_V1',
        questionnaireName: 'YSQ',
        highlights: [],
      ),
      _detail(schemas),
      activations: activations,
    );

MentalMapTreeNode _schemas(
  MentalMapQuestionnaireBlock block, {
  ProfileRole role = ProfileRole.psychologist,
}) {
  final e = MentalMapData.empty;
  final data = MentalMapData(
    patientName: 'Paciente Teste',
    caseMap: e.caseMap,
    caseSummary: e.caseSummary,
    validationSummary: e.validationSummary,
    clinicalCore: e.clinicalCore,
    historyLinks: e.historyLinks,
    therapyPlan: e.therapyPlan,
    questionnaires: [block],
    activeProblems: const [],
    activeGoals: const [],
    recentMonitors: const [],
    recentTimelineEvents: const [],
    genogram: e.genogram,
  );
  return buildMentalMapTree(data, role: role)
      .children
      .firstWhere((n) => n.id == 'schemas');
}

List<String> _labels(MentalMapTreeNode n) =>
    [for (final c in n.children) c.label];

void main() {
  const none = 'Nenhum esquema ativado; estes são os mais pontuados';

  test('0 ativados: os 5 mais pontuados, com a frase clara', () {
    final node =
        _schemas(_block([for (var i = 0; i < 8; i++) _s(i, 1.0 + i * .3)]));
    expect(node.detail, none);
    expect(_labels(node),
        ['Esquema 7', 'Esquema 6', 'Esquema 5', 'Esquema 4', 'Esquema 3']);
    expect(node.children.every((c) => c.detail == null), isTrue);
    expect(node.children.every((c) => c.rating!.levelLabel == null), isTrue,
        reason: 'o título já explica; só a nota em cada nó');
  });

  test('3 ativados: só eles, direto, do mais alto ao mais baixo, sem frase',
      () {
    final node = _schemas(_block([
      _s(0, 4.0), // exatamente o limiar ativa
      _s(1, 5.6),
      _s(2, 3.99), // abaixo, não ativa
      _s(3, 4.7),
      _s(4, 2.0),
    ]));
    expect(node.detail, isNull);
    expect(_labels(node), ['Esquema 1', 'Esquema 3', 'Esquema 0']);
    // sem domínio no meio: cada ativado já é uma ponta com ações
    expect(node.children.every((c) => !c.id.startsWith('schemas/domain/')),
        isTrue);
  });

  test('10 ativados: todos, sem o corte de 5', () {
    final node =
        _schemas(_block([for (var i = 0; i < 10; i++) _s(i, 4.0 + i * .1)]));
    expect(node.children, hasLength(10));
    expect(node.children.first.label, 'Esquema 9');
    expect(node.children.last.label, 'Esquema 0');
    expect(node.detail, isNull);
  });

  test('manual: entra abaixo do limiar, marcado, na ordem da nota', () {
    final node = _schemas(_block(
      [_s(0, 4.5), _s(1, 3.2), _s(2, 1.5)],
      activations: [_manual(1), _manual(2)],
    ));
    expect(_labels(node), ['Esquema 0', 'Esquema 1', 'Esquema 2']);
    expect(node.children[0].detail, isNull);
    expect(node.children[1].detail, 'Ativado pela psicóloga');
    expect(node.children[2].detail, 'Ativado pela psicóloga');
    // só o automático leva o nível; o manual mostra a nota sem "Abaixo do limiar"
    expect(node.children[0].rating!.levelLabel, isNotNull);
    expect(node.children[1].rating!.score, isNotNull);
    expect(node.children[1].rating!.levelLabel, isNull);
    expect(node.children[2].rating!.levelLabel, isNull);
  });

  test('manual em esquema que já passou do limiar vale o automático', () {
    final node = _schemas(
        _block([_s(0, 4.5)], activations: [_manual(0, obs: 'obs fictícia')]));
    expect(node.children.single.detail, isNull);
  });

  test('só manual (nenhum automático): não cai na frase de "nenhum ativado"',
      () {
    final node =
        _schemas(_block([_s(0, 2.0), _s(1, 1.0)], activations: [_manual(1)]));
    expect(_labels(node), ['Esquema 1']);
    expect(node.detail, isNull);
  });

  test('a nota decide pela média, não pelo ponderado', () {
    // ponderado 25 > limiar, mas média 3,0 não ativa
    final node = _schemas(_block([_s(0, 3.0), _s(1, 4.2)]));
    expect(_labels(node), ['Esquema 1']);
  });

  group('liberação e visão da paciente', () {
    test(
        'paciente com resultado liberado: mesmo critério, sem nota nem '
        'observação', () {
      final node = _schemas(
        _block([_s(0, 4.5), _s(1, 2.0)],
            activations: [_manual(1, obs: 'PRIVADA-FICTICIA')]),
        role: ProfileRole.patient,
      );
      expect(_labels(node), ['Esquema 0', 'Esquema 1']);
      expect(node.children.every((c) => c.rating == null), isTrue);
      expect(node.children.every((c) => c.note == null), isTrue);
    });

    test('sem liberação a paciente não recebe pontuação: nó pendente', () {
      // o servidor devolve o detalhe sem resultados: nada para ativar
      const semResultado = MentalMapQuestionnaireBlock(
        responseId: 'r1',
        questionnaireCode: 'YSQ_FOUNDATION_V1',
        questionnaireName: 'YSQ',
        highlights: [],
      );
      final node = _schemas(semResultado, role: ProfileRole.patient);
      expect(node.children, isEmpty);
      expect(node.detail, isNull);
      expect(node.isPending, isTrue);
    });
  });

  test('esquemas fora do catálogo também entram, direto', () {
    final node = _schemas(_block([
      const ScoringSchemaResult(
          id: 'x',
          code: 'CODIGO_FORA_DO_CATALOGO',
          name: 'Esquema avulso',
          averageScore: 4.4),
    ]));
    expect(_labels(node), ['Esquema avulso']);
  });
}
