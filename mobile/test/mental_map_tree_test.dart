// Mapa em árvore, Etapa 1: dados. Tudo fictício.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/features/daily_monitors/data/daily_monitors_repository.dart';
import 'package:terapia_esquema/features/daily_monitors/domain/daily_monitor.dart';
import 'package:terapia_esquema/features/genogram/data/genogram_repository.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_data.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_gender.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_person.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_relationship.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_relationship_type.dart';
import 'package:terapia_esquema/features/mental_map/data/mental_map_repository.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_case_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_data.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_genogram_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_goal_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_history_links.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_problem_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_questionnaire_block.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_score_highlight.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_timeline_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_tree.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_tree_builder.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/patient_check_ins/data/patient_check_ins_repository.dart';
import 'package:terapia_esquema/features/patient_check_ins/domain/patient_check_in.dart';
import 'package:terapia_esquema/features/patient_infographic/domain/authorized_timeline_entry.dart';
import 'package:terapia_esquema/features/patient_infographic/providers/own_infographic_providers.dart';
import 'package:terapia_esquema/features/patient_problems/data/patient_problems_repository.dart';
import 'package:terapia_esquema/features/patient_problems/domain/patient_problem.dart';
import 'package:terapia_esquema/features/patient_timeline/data/patient_timeline_repository.dart';
import 'package:terapia_esquema/features/patient_timeline/domain/patient_timeline_event.dart';
import 'package:terapia_esquema/features/patients/data/patients_repository.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/personality_assessment/data/personality_assessment_repository.dart';
import 'package:terapia_esquema/features/personality_assessment/domain/personality_assessment.dart';
import 'package:terapia_esquema/features/personality_assessment/domain/personality_instrument.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/results/data/results_repository.dart';
import 'package:terapia_esquema/features/results/domain/patient_response_summary.dart';
import 'package:terapia_esquema/features/results/domain/patient_result_detail.dart';
import 'package:terapia_esquema/features/results/domain/schema_activation.dart';
import 'package:terapia_esquema/features/therapy_goals/data/therapy_goals_repository.dart';
import 'package:terapia_esquema/features/therapy_goals/domain/therapy_goal.dart';
import 'package:terapia_esquema/features/therapy_resources/data/therapy_resources_repository.dart';
import 'package:terapia_esquema/features/therapy_resources/domain/patient_resource_access.dart';

const _sensitiveTitle = 'TITULO-SENSIVEL-FICTICIO';
const _sensitivePerson = 'PESSOA-SENSIVEL-FICTICIA';
final _when = DateTime(2026, 1, 10);

PatientTimelineEvent _event(String id, String title, int year,
        {bool sensitive = false}) =>
    PatientTimelineEvent(
      id: id,
      clinicId: 'c',
      patientId: 'p1',
      title: title,
      eventDate: DateTime(year),
      isSensitive: sensitive,
      createdAt: _when,
      updatedAt: _when,
    );

GenogramPerson _person(String id, String name, {bool sensitive = false}) =>
    GenogramPerson(
      id: id,
      clinicId: 'c',
      patientId: 'p1',
      fullName: name,
      gender: GenogramGender.unknown,
      isDeceased: false,
      isSensitive: sensitive,
      createdAt: _when,
      updatedAt: _when,
    );

GenogramRelationship _relationship(String id, String a, String b,
        {bool sensitive = false}) =>
    GenogramRelationship(
      id: id,
      clinicId: 'c',
      patientId: 'p1',
      personAId: a,
      personBId: b,
      relationshipType: GenogramRelationshipType.close,
      isAdoptive: false,
      isSensitive: sensitive,
      createdAt: _when,
      updatedAt: _when,
    );

class _Patients extends Fake implements PatientsRepository {
  @override
  Future<Patient?> getPatientById(String id) async => null;
}

Map<String, Object?> _schemaJson(String code, String name, double score) => {
      'id': code,
      'code': code,
      'name': name,
      'weighted_score': score,
      'max_possible_score': 6,
      'severity': {'label': 'NIVEL-FICTICIO', 'color_key': 'red'},
    };

PatientResultDetail _detail(String code) => PatientResultDetail.fromJson({
      'id': 'resp-$code',
      'patient_id': 'p1',
      'questionnaire_id': 'q-$code',
      'questionnaire': {'code': code, 'name': code},
      'status': 'completed',
      'completed_at': '2026-01-10T12:00:00Z',
      'review_notes': 'FICHA-REVISAO',
      'questionnaire_results': [
        {
          'id': 'cat-$code',
          'classification': 'NIVEL-FICTICIO',
          'snapshot': {
            'version': 'scoring-demo-1',
            'schemas': [
              _schemaJson('YSQ_SCHEMA_ABANDONMENT_INSTABILITY', 'Abandono', 5),
              _schemaJson('YSQ_SCHEMA_FAILURE', 'Fracasso', 3),
            ],
            'contexts': [
              {
                'code': 'mother',
                'label': 'Mãe',
                'schemas': [_schemaJson('PAR', 'Privação emocional', 4)],
              },
            ],
          },
        },
      ],
    });

const _answered = ['YSQ_FOUNDATION_V1', 'PARENTAL_STYLES_V1'];

class _Results extends Fake implements ResultsRepository {
  _Results({this.activations = const []});

  final List<SchemaActivation> activations;
  final observationFlags = <bool>[];

  @override
  Future<List<SchemaActivation>> listSchemaActivations(
    String responseId, {
    bool includeObservation = false,
  }) async {
    observationFlags.add(includeObservation);
    return activations;
  }

  @override
  Future<List<PatientResponseSummary>> listPatientResponses(
    String patientId, {
    bool onlyReviewed = false,
  }) async =>
      [for (final code in _answered) _detail(code).toSummary()];

  @override
  Future<PatientResultDetail?> getResponseDetail(
    String responseId, {
    bool requireReviewed = false,
  }) async =>
      _detail(responseId.substring('resp-'.length));
}

class _Problems extends Fake implements PatientProblemsRepository {
  @override
  Future<String> getPatientIdForCurrentProfile() async => 'p1';
  @override
  Future<List<PatientProblem>> listForPatient(String patientId) async =>
      const [];
}

class _Goals extends Fake implements TherapyGoalsRepository {
  @override
  Future<List<TherapyGoal>> listForPatient(String patientId) async => const [];
}

class _CheckIns extends Fake implements PatientCheckInsRepository {
  @override
  Future<List<PatientCheckIn>> listForPatient(String patientId) async =>
      const [];
}

class _Monitors extends Fake implements DailyMonitorsRepository {
  @override
  Future<List<DailyMonitor>> listForPatient(String patientId) async => const [];
}

class _Resources extends Fake implements TherapyResourcesRepository {
  @override
  Future<List<PatientResourceAccess>> listAccessForPatient(
    String patientId, {
    bool activeOnly = false,
  }) async =>
      const [];
}

class _Timeline extends Fake implements PatientTimelineRepository {
  @override
  Future<List<PatientTimelineEvent>> listForPatient(String patientId) async => [
        _event('e1', _sensitiveTitle, 2010, sensitive: true),
        _event('e2', 'Mudança de cidade', 2002),
        _event('e3', 'Entrada na escola', 2003),
        _event('e4', 'Primeiro emprego', 2004),
        _event('e5', 'Formatura', 2005),
        _event('e6', 'Casa nova', 2006),
      ];
}

AuthorizedTimelineEntry _entry(String id) =>
    AuthorizedTimelineEntry(id: id, title: 'autorizado $id', periodLabel: '');

const _allIds = ['e1', 'e2', 'e3', 'e4', 'e5', 'e6'];

/// A lista autorizada; por padrão, tudo (inclusive o sensível).
AuthorizedTimelineReader _authorized([List<String> ids = _allIds]) =>
    (patientId) async => [for (final id in ids) _entry(id)];

class _Genogram extends Fake implements GenogramRepository {
  @override
  Future<GenogramData> loadForPatient(String patientId) async => GenogramData(
        people: [
          _person('a', 'Marta Ficticia'),
          _person('b', 'Joel Ficticio'),
          _person('s', _sensitivePerson, sensitive: true),
        ],
        relationships: [
          _relationship('r1', 'a', 'b'),
          _relationship('r2', 'a', 'b', sensitive: true),
          // relação não marcada, mas ligada a uma pessoa sensível
          _relationship('r3', 'a', 's'),
        ],
      );
}

class _Personality extends Fake implements PersonalityAssessmentRepository {
  _Personality({this.shared = const [], this.sharedError = false});

  final List<PersonalityAssessment> shared;
  final bool sharedError;
  int staffCalls = 0;
  int sharedCalls = 0;

  @override
  Future<List<PersonalityAssessment>> listForPatient(String patientId) async {
    staffCalls++;
    return const [];
  }

  @override
  Future<List<PersonalityAssessment>> listSharedForCurrentPatient() async {
    sharedCalls++;
    if (sharedError) throw StateError('falha fictícia');
    return shared;
  }
}

MentalMapRepository _repository(
  _Personality personality, {
  AuthorizedTimelineReader? timeline,
  _Results? results,
}) =>
    MentalMapRepository(
      authorizedTimeline: timeline ?? _authorized(),
      resultsRepository: results ?? _Results(),
      problemsRepository: _Problems(),
      goalsRepository: _Goals(),
      checkInsRepository: _CheckIns(),
      monitorsRepository: _Monitors(),
      timelineRepository: _Timeline(),
      genogramRepository: _Genogram(),
      resourcesRepository: _Resources(),
      patientsRepository: _Patients(),
      personalityRepository: personality,
    );

List<String> _captureLogs() {
  final logs = <String>[];
  final original = debugPrint;
  debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
  addTearDown(() => debugPrint = original);
  return logs;
}

/// Todo texto que o mapa atual e as seções de baixo recebem sobre história.
String _historyText(MentalMapData data) => [
      for (final node in data.caseMap.allNodes) ...node.items,
      for (final event in data.recentTimelineEvents) event.title,
      for (final event in data.historyLinks.timelineEvents) event.displayTitle,
      for (final person in data.historyLinks.genogramPeople) person.displayName,
      for (final relation in data.historyLinks.genogramRelationships)
        relation.displayLabel,
    ].join(' | ');

PersonalityAssessment _profile({required bool shared}) => PersonalityAssessment(
      id: 'av1',
      patientId: 'p1',
      instrument: 'NEO_PI_R',
      createdAt: _when,
      updatedAt: _when,
      sharedWithPatient: shared,
      synthesis: const ClinicalSynthesis(hypotheses: 'FICHA-SINTESE'),
      results: const PersonalityResults(domains: {
        'neuroticism': DomainResult(
          overall: ScoreEntry(score: 61),
          facets: {
            'anxiety': ScoreEntry(score: 70),
            'anger': ScoreEntry(score: 50),
            'depression': ScoreEntry(score: 25),
          },
        ),
        'agreeableness': DomainResult(
          overall: ScoreEntry(level: PersonalityLevel.medium),
        ),
      }),
    );

/// Como a visão do paciente devolve: só classificação, sem escore.
PersonalityAssessment _sharedView() => PersonalityAssessment.fromPatientView({
      'id': 'av1',
      'patient_id': 'p1',
      'instrument': 'NEO_PI_R',
      'updated_at': '2026-01-10T12:00:00Z',
      'results': {
        'domains': {
          'neuroticism': {
            'classification': 'high',
            'facets': {
              'anxiety': {'classification': 'very_high'},
              'depression': {'classification': 'low'},
            },
          },
          'agreeableness': {'classification': 'medium'},
        },
      },
    });

MentalMapScoreHighlight _highlight(String code, String name, double score) =>
    MentalMapScoreHighlight(
      name: name,
      code: code,
      kind: 'schema',
      score: score,
      maxPossibleScore: 6,
      severityColorKey: 'red',
      severityLabel: 'NIVEL-FICTICIO',
    );

MentalMapQuestionnaireBlock _block(
  String code,
  List<MentalMapScoreHighlight> highlights,
) =>
    MentalMapQuestionnaireBlock(
      responseId: 'resp-$code',
      questionnaireCode: code,
      questionnaireName: code,
      completedAt: _when,
      highlights: highlights,
    );

/// Dados completos, inclusive o que só a psicóloga pode ver.
MentalMapData _fullData({bool sharedProfile = true}) => MentalMapData(
      patientName: 'Paciente Ficticia',
      caseMap: MentalMapData.empty.caseMap,
      caseSummary: const MentalMapCaseSummary(
        patientReason: 'FICHA-MOTIVO',
        intakeSummary: 'FICHA-RESUMO',
        therapyDemands: 'FICHA-DEMANDAS',
        centralHypotheses: ['HIPOTESE-FICTICIA'],
        currentFocuses: ['FOCO-FICTICIO'],
      ),
      validationSummary: MentalMapData.empty.validationSummary,
      clinicalCore: MentalMapData.empty.clinicalCore,
      historyLinks: const MentalMapHistoryLinks(
        timelineEvents: [],
        genogramPeople: [],
        genogramRelationships: [],
        parentalFigures: [
          MentalMapParentalFigureHighlight(
              figureLabel: 'Mãe', dominantStyle: 'Privação emocional'),
          MentalMapParentalFigureHighlight(
              figureLabel: 'Pai', dominantStyle: '-'),
        ],
        peopleCount: 0,
        relationshipCount: 0,
        sensitiveItemCount: 0,
      ),
      therapyPlan: MentalMapData.empty.therapyPlan,
      questionnaires: [
        _block('YSQ_FOUNDATION_V1', [
          // fora de ordem de propósito
          _highlight('YSQ_SCHEMA_FAILURE', 'Fracasso', 3),
          _highlight('YSQ_SCHEMA_ABANDONMENT_INSTABILITY', 'Abandono', 5.5),
          _highlight('YSQ_SCHEMA_PUNITIVENESS', 'Postura punitiva', 1),
          _highlight('YSQ_SCHEMA_MISTRUST_ABUSE', 'Desconfiança', 4),
          _highlight('YSQ_SCHEMA_UNRELENTING_STANDARDS', 'Padrões', 5),
          _highlight('CODIGO_FORA_DO_CATALOGO', 'Esquema avulso', 3.5),
        ]),
        _block('YAMI_MODES', [
          for (var i = 1; i <= 4; i++)
            _highlight('YAMI_MODE_0$i', 'Modo $i', 4),
        ]),
        _block('ATTACHMENT_STYLES_V1', [_highlight('ANX', 'Ansioso', 4)]),
        _block('YCI_FOUNDATION_V1', [_highlight('AVO', 'Evitação', 4)]),
        _block('YRAI_FOUNDATION_V1', [
          _highlight('AVO2', 'Evitação', 4),
          _highlight('HIP', 'Hipercompensação', 3),
        ]),
        _block('PARENTAL_STYLES_V1', [_highlight('PAR', 'Parental', 4)]),
      ],
      activeProblems: const [
        MentalMapProblemSummary(
            id: 'd1',
            title: 'Ansiedade no trabalho',
            intensity: 7,
            statusLabel: 'Ativa'),
      ],
      activeGoals: const [
        MentalMapGoalSummary(
          id: 'o1',
          title: 'Rotina de sono',
          statusLabel: 'Ativo',
          description: 'FICHA-OBJETIVO',
          targetDateLabel: '01/02/2027',
          linkedLabels: ['FICHA-VINCULO'],
        ),
      ],
      recentMonitors: const [],
      recentTimelineEvents: [
        const MentalMapTimelineSummary(
            id: 's',
            title: _sensitiveTitle,
            dateLabel: '2010',
            isSensitive: true),
        for (var i = 1; i <= 6; i++)
          MentalMapTimelineSummary(
              id: '$i',
              title: 'Acontecimento $i',
              dateLabel: '200$i',
              isSensitive: false),
      ],
      genogram: const MentalMapGenogramSummary(
        peopleCount: 5,
        relationshipCount: 4,
        sensitivePeopleCount: 2,
        sensitiveRelationshipCount: 1,
      ),
      personalityAssessments: [_profile(shared: sharedProfile)],
    );

Iterable<MentalMapTreeNode> _walk(MentalMapTreeNode node) sync* {
  yield node;
  for (final child in node.children) {
    yield* _walk(child);
  }
}

MentalMapTreeNode _node(MentalMapTreeNode root, String id) =>
    _walk(root).singleWhere((n) => n.id == id);

List<String> _labels(MentalMapTreeNode node) =>
    [for (final child in node.children) child.label];

List<MentalMapTreeActionType> _types(MentalMapTreeNode node) =>
    [for (final action in node.actions) action.type];

const _restrictedActions = {
  MentalMapTreeActionType.schemaCard,
  MentalMapTreeActionType.questionnaireResultsList,
  MentalMapTreeActionType.therapyProblems,
  MentalMapTreeActionType.therapyGoals,
  MentalMapTreeActionType.timeline,
  MentalMapTreeActionType.genogram,
  MentalMapTreeActionType.personalitySharedProfile,
};

final _facetLabels = {
  for (final domain in kNeoPiR.domains)
    for (final facet in domain.facets) facet.label,
};

/// Percorre a árvore inteira conferindo o que a visão restrita nunca mostra.
void _expectRestricted(MentalMapTreeNode root) {
  // Facetas não saem na visão restrita: sem a faixa, alta e baixa se misturam.
  for (final node in _walk(root)) {
    expect(_facetLabels, isNot(contains(node.label)), reason: node.id);
    if (node.id.startsWith('personality/')) {
      expect(node.id.split('/'), hasLength(2), reason: node.id);
      expect(node.children, isEmpty, reason: node.id);
      expect(_types(node), [MentalMapTreeActionType.personalitySharedProfile]);
    }
  }
  final forbidden = RegExp(
    'FICHA|HIPOTESE|FOCO-FICTICIO|NIVEL-FICTICIO|sens[ií]vel|$_sensitiveTitle|'
    'faceta|guia|dashboard|conceitua|'
    r'\b(Muito )?(Alto|Baixo|Elevado|Moderado|Médio)\b',
    caseSensitive: false,
  );
  for (final node in _walk(root)) {
    final text = [
      node.id,
      node.label,
      node.detail ?? '',
      for (final action in node.actions) action.type.label,
    ].join(' | ');
    expect(forbidden.hasMatch(text), isFalse, reason: text);
    expect(node.rating, isNull, reason: node.id);
    expect(node.note, isNull, reason: node.id);
    expect(node.isSensitive, isFalse, reason: node.id);
    for (final action in node.actions) {
      expect(_restrictedActions, contains(action.type), reason: node.id);
      expect(action.responseId, isNull);
      expect(action.assessmentId, isNull);
    }
  }
}

const _circles = [
  'schemas',
  'modes',
  'problems',
  'goals',
  'attachment',
  'coping',
  'parental',
  'history',
  'personality',
];

void main() {
  group('árvore, psicóloga', () {
    final tree =
        buildMentalMapTree(_fullData(), role: ProfileRole.psychologist);

    test('nove círculos, na ordem do mapa, e ids únicos', () {
      expect([for (final c in tree.children) c.id], _circles);
      expect(tree.children.any((c) => c.isPending), isFalse);
      final ids = [for (final n in _walk(tree)) n.id];
      expect(ids.toSet(), hasLength(ids.length));
    });

    test('esquemas sem ativados: os 5 de maior nota, direto, com a frase', () {
      final schemas = _node(tree, 'schemas');
      expect(schemas.detail,
          'Nenhum esquema ativado; estes são os mais pontuados');
      expect(_labels(schemas), [
        'Abandono',
        'Padrões',
        'Desconfiança',
        'Esquema avulso',
        'Fracasso',
      ]);
      expect(_walk(schemas).map((n) => n.label),
          isNot(contains('Postura punitiva')));
      final leaf = _node(tree, 'schemas/YSQ_SCHEMA_ABANDONMENT_INSTABILITY');
      expect(leaf.rating!.score, 5.5);
      expect(leaf.rating!.levelLabel, isNull,
          reason: 'sem ativados: só a nota, o título do nó já explica');
      expect(_types(leaf), [
        MentalMapTreeActionType.schemaCard,
        MentalMapTreeActionType.questionnaireResult,
        MentalMapTreeActionType.clinicalDashboard,
      ]);
      expect(leaf.actions[1].responseId, 'resp-YSQ_FOUNDATION_V1');
      expect(_types(_node(tree, 'schemas/CODIGO_FORA_DO_CATALOGO')),
          isNot(contains(MentalMapTreeActionType.schemaCard)));
    });

    test('modos, enfrentamento, parentais, demandas e objetivos', () {
      expect(_labels(_node(tree, 'modes')), ['Modo 1', 'Modo 2', 'Modo 3']);
      expect(_types(_node(tree, 'modes/0')).first,
          MentalMapTreeActionType.transformLibrary);
      final coping = _node(tree, 'coping');
      expect(_labels(coping), ['Evitação', 'Hipercompensação']);
      expect(coping.children[1].actions.first.responseId,
          'resp-YRAI_FOUNDATION_V1');
      final parental = _node(tree, 'parental');
      expect(_labels(parental), ['Mãe', 'Pai']);
      expect(_labels(parental.children[0]), ['Privação emocional']);
      expect(parental.children[1].children, isEmpty);
      expect(parental.children[1].actions, isNotEmpty);
      expect(_node(tree, 'problems/0').rating!.score, 7);
      expect(_node(tree, 'goals/0').detail, 'Meta: 01/02/2027');
    });

    test('história: até 5 acontecimentos, sensível marcado', () {
      expect(_labels(_node(tree, 'history')), [
        _sensitiveTitle,
        for (var i = 1; i <= 4; i++) 'Acontecimento $i',
        '5 pessoa(s) no genograma',
        '4 relação(ões)',
      ]);
      expect(_node(tree, 'history/event/0').isSensitive, isTrue);
      expect(_node(tree, 'history/people').isSensitive, isTrue);
    });

    test('personalidade: domínios, facetas altas e baixas, guia', () {
      final domain = _node(tree, 'personality/neuroticism');
      expect(_labels(domain), ['Ansiedade', 'Depressão']);
      expect(domain.rating!.levelLabel, 'Alto');
      final guide = domain.children.first.actions.single;
      expect(guide.type, MentalMapTreeActionType.personalityGuide);
      expect(guide.assessmentId, 'av1');
      expect(guide.domainIndex, 0);
      expect(guide.facetIndex, 0);
      final flat = _node(tree, 'personality/agreeableness');
      expect(flat.note, 'Nenhuma faceta ficou alta ou baixa neste domínio.');
      expect(_types(flat), [MentalMapTreeActionType.personalityAssessments]);
    });
  });

  group('árvore, visão restrita', () {
    test('paciente: a árvore inteira sem nada clínico nem sensível', () {
      final tree = buildMentalMapTree(_fullData(), role: ProfileRole.patient);
      _expectRestricted(tree);
      expect(_labels(_node(tree, 'history')), [
        for (var i = 1; i <= 5; i++) 'Acontecimento $i',
        '3 pessoa(s) no genograma',
      ]);
      expect(
          _labels(_node(tree, 'personality')), ['Neuroticismo', 'Amabilidade']);
      expect(_node(tree, 'personality/neuroticism').children, isEmpty);
      expect(_types(_node(tree, 'schemas/YSQ_SCHEMA_FAILURE')), [
        MentalMapTreeActionType.schemaCard,
        MentalMapTreeActionType.questionnaireResultsList,
      ]);
    });

    test('sem pessoa sensível, as relações não sensíveis são contadas', () {
      final data = _fullData();
      final tree = buildMentalMapTree(
        MentalMapData(
          patientName: data.patientName,
          caseMap: data.caseMap,
          caseSummary: data.caseSummary,
          validationSummary: data.validationSummary,
          clinicalCore: data.clinicalCore,
          historyLinks: data.historyLinks,
          therapyPlan: data.therapyPlan,
          questionnaires: const [],
          activeProblems: const [],
          activeGoals: const [],
          recentMonitors: const [],
          recentTimelineEvents: const [],
          genogram: const MentalMapGenogramSummary(
            peopleCount: 3,
            relationshipCount: 4,
            sensitivePeopleCount: 0,
            sensitiveRelationshipCount: 1,
          ),
        ),
        role: ProfileRole.patient,
      );
      expect(_labels(_node(tree, 'history')),
          ['3 pessoa(s) no genograma', '3 relação(ões)']);
    });

    test('papel desconhecido ou administrador caem na restrita', () {
      for (final role in [null, ProfileRole.platformAdmin]) {
        _expectRestricted(buildMentalMapTree(_fullData(), role: role));
      }
    });

    test('perfil não compartilhado deixa Personalidade pendente', () {
      final tree = buildMentalMapTree(_fullData(sharedProfile: false),
          role: ProfileRole.patient);
      expect(_node(tree, 'personality').isPending, isTrue);
    });

    test('vazio: os nove círculos pendentes, sem ramo nem ação', () {
      for (final role in [ProfileRole.patient, ProfileRole.psychologist]) {
        final tree = buildMentalMapTree(MentalMapData.empty, role: role);
        expect([for (final c in tree.children) c.id], _circles);
        for (final circle in tree.children) {
          expect(circle.isPending, isTrue, reason: circle.id);
        }
      }
    });
  });

  group('repositório, esquemas ativados', () {
    final manual = SchemaActivation(
      id: 'a1',
      questionnaireResponseId: 'resp-YSQ_FOUNDATION_V1',
      schemaCode: 'YSQ_SCHEMA_FAILURE',
      schemaName: 'Fracasso',
      psiObservation: 'OBS-PRIVADA-FICTICIA',
      activatedByProfileId: 'psi',
      createdAt: DateTime(2026, 12, 1),
    );

    test('psicóloga: lê as ativações com observação (só do YSQ) e marca o '
        'manual', () async {
      final results = _Results(activations: [manual]);
      final data = await _repository(_Personality(), results: results)
          .loadForPatient('p1');
      expect(results.observationFlags, [true],
          reason: 'só o bloco do YSQ busca ativações');
      final node = _node(buildMentalMapTree(data, role: ProfileRole.psychologist),
          'schemas');
      expect(_labels(node), ['Fracasso']);
      expect(node.children.single.detail, 'Ativado pela psicóloga');
      expect(node.detail, isNull);
    });

    test('paciente: pede as ativações sem observação (RPC com liberação)',
        () async {
      final results = _Results(activations: [manual]);
      await _repository(_Personality(shared: [_sharedView()]),
              results: results)
          .loadMyMentalMap();
      expect(results.observationFlags, [false]);
    });

    test('sem ativações marcadas: valem só as automáticas', () async {
      final results = _Results();
      final data = await _repository(_Personality(), results: results)
          .loadForPatient('p1');
      // sem ativações e sem média por item no fixture: cai nos mais pontuados
      final node = _node(buildMentalMapTree(data, role: ProfileRole.psychologist),
          'schemas');
      expect(node.detail,
          'Nenhum esquema ativado; estes são os mais pontuados');
    });
  });

  group('repositório, personalidade', () {
    test('paciente lê só a visão compartilhada', () async {
      final personality = _Personality(shared: [_sharedView()]);
      final data = await _repository(personality).loadMyMentalMap();

      expect(personality.staffCalls, 0);
      expect(personality.sharedCalls, 1);
      final node =
          data.caseMap.allNodes.singleWhere((n) => n.id == 'personality');
      expect(node.items, ['Neuroticismo', 'Amabilidade'],
          reason: 'sem classificação no mapa do paciente');
      final tree = buildMentalMapTree(data, role: ProfileRole.patient);
      _expectRestricted(tree);
      expect(_node(tree, 'personality').children, hasLength(2));
      // Com resultados de verdade nos dados, a árvore segue restrita.
      expect(data.questionnaires, hasLength(2));
      expect(_node(tree, 'schemas').isPending, isFalse);
      expect(_node(tree, 'parental').isPending, isFalse);
    });

    test('falha na visão compartilhada não derruba o mapa', () async {
      final logs = _captureLogs();
      final data =
          await _repository(_Personality(sharedError: true)).loadMyMentalMap();
      expect(logs, [
        'Mapa mental: falha ao ler personalidade compartilhada (StateError).',
      ]);
      final tree = buildMentalMapTree(data, role: ProfileRole.patient);

      expect(_node(tree, 'personality').isPending, isTrue);
      expect(_node(tree, 'history').isPending, isFalse);
    });

    test('psicóloga segue pela leitura da equipe', () async {
      final personality = _Personality();
      await _repository(personality).loadForPatient('p1');

      expect(personality.staffCalls, 1);
      expect(personality.sharedCalls, 0);
    });
  });

  group('repositório, história autorizada', () {
    List<String> events(MentalMapData data, ProfileRole role) => [
          for (final n in _node(
            buildMentalMapTree(data, role: role),
            'history',
          ).children)
            if (n.id.startsWith('history/event/')) n.label,
        ];

    test('paciente: autorizado entra; não autorizado e sensível, não', () async {
      // O sensível está na lista autorizada de propósito: segue fora.
      final data = await _repository(
        _Personality(),
        timeline: _authorized(['e2', 'e1', 'id-sem-acontecimento']),
      ).loadMyMentalMap();

      expect(events(data, ProfileRole.patient), ['Mudança de cidade']);
      expect(data.recentTimelineEvents.map((e) => e.id), ['e2']);
      expect(data.historyLinks.timelineEvents, hasLength(1));
      final text = _historyText(data);
      expect(text, contains('Mudança de cidade'));
      for (final hidden in ['Entrada na escola', _sensitiveTitle, 'autorizado']) {
        expect(text, isNot(contains(hidden)));
      }
    });

    test('falha ao ler a lista: nenhum acontecimento, o resto fica', () async {
      final logs = _captureLogs();
      final data = await _repository(
        _Personality(),
        timeline: (id) async => throw StateError('TEXTO-FICTICIO-DO-ERRO $id'),
      ).loadMyMentalMap();

      expect(data.recentTimelineEvents, isEmpty);
      expect(data.historyLinks.timelineEvents, isEmpty);
      expect(events(data, ProfileRole.patient), isEmpty);
      expect(_historyText(data), isNot(contains('Mudança de cidade')));
      expect(data.genogram.peopleCount, 2);
      expect(logs, [
        'Mapa mental: falha ao ler linha do tempo autorizada (StateError).',
      ]);
    });

    test('sem leitor da lista, nada está autorizado', () async {
      final data = await MentalMapRepository(
        resultsRepository: _Results(),
        problemsRepository: _Problems(),
        goalsRepository: _Goals(),
        checkInsRepository: _CheckIns(),
        monitorsRepository: _Monitors(),
        timelineRepository: _Timeline(),
        genogramRepository: _Genogram(),
        resourcesRepository: _Resources(),
        patientsRepository: _Patients(),
        personalityRepository: _Personality(),
      ).loadMyMentalMap();

      expect(data.recentTimelineEvents, isEmpty);
    });

    test('psicóloga vê todos, sem consultar a lista', () async {
      var asked = 0;
      final data = await _repository(
        _Personality(),
        timeline: (id) async {
          asked++;
          return const [];
        },
      ).loadForPatient('p1');

      expect(asked, 0);
      // Nada autorizado e os cinco mais recentes aparecem, o sensível entre eles.
      expect(data.recentTimelineEvents.map((e) => e.id),
          ['e1', 'e6', 'e5', 'e4', 'e3']);
      expect(data.historyLinks.timelineEvents, hasLength(5));
      expect(events(data, ProfileRole.psychologist), hasLength(5));
      expect(_historyText(data), contains(_sensitiveTitle));
    });

    test('usa a lista do infográfico, lida de novo a cada carga', () async {
      var list = ['e2'];
      var fetches = 0;
      final container = ProviderContainer(overrides: [
        ownInfographicTimelineProvider.overrideWith((ref, patientId) async {
          fetches++;
          return [for (final id in list) _entry(id)];
        }),
      ]);
      addTearDown(container.dispose);
      final read = container.read(authorizedTimelineReaderProvider);

      expect((await read('p1')).map((e) => e.id), ['e2']);
      list = [];
      expect(await read('p1'), isEmpty);
      expect(fetches, 2);
    });
  });

  group('repositório, caminho do paciente', () {
    test('título sensível não entra no mapa atual nem nas listas', () async {
      final data = await _repository(_Personality()).loadMyMentalMap();
      final text = _historyText(data);

      expect(text, isNot(contains(_sensitiveTitle)));
      expect(text, isNot(contains(_sensitivePerson)));
      expect(text.toLowerCase(), isNot(contains('sensível')));
      expect(data.recentTimelineEvents.where((e) => e.isSensitive), isEmpty);
      expect(data.recentTimelineEvents, hasLength(5),
          reason: 'o sensível não ocupa vaga');
    });

    test('contagens não incluem pessoa nem relação sensível', () async {
      final data = await _repository(_Personality()).loadMyMentalMap();

      expect(data.genogram.peopleCount, 2);
      expect(data.genogram.relationshipCount, 1);
      expect(data.genogram.totalSensitiveCount, 0);
      expect(data.historyLinks.sensitiveItemCount, 0);
    });

    test('psicóloga segue vendo tudo', () async {
      final data = await _repository(_Personality()).loadForPatient('p1');

      expect(_historyText(data), contains(_sensitiveTitle));
      expect(data.genogram.peopleCount, 3);
      expect(data.genogram.relationshipCount, 3);
      expect(data.genogram.totalSensitiveCount, 2);
    });
  });
}
