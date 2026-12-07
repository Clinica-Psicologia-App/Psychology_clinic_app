import '../clinical_dashboard/domain/clinical_case_summary.dart';
import '../clinical_dashboard/domain/clinical_dashboard_callouts.dart';
import '../clinical_dashboard/domain/clinical_dashboard_data.dart';
import '../clinical_dashboard/domain/clinical_dashboard_history_entry.dart';
import '../clinical_dashboard/domain/clinical_dashboard_score_row.dart';
import '../clinical_dashboard/domain/clinical_instrument_dashboard.dart';
import '../clinical_dashboard/domain/consolidated_schema_row.dart';
import '../genogram/domain/genogram_data.dart';
import '../genogram/domain/genogram_gender.dart';
import '../genogram/domain/genogram_person.dart';
import '../genogram/domain/genogram_relationship.dart';
import '../genogram/domain/genogram_relationship_type.dart';
import '../initial_assessment/domain/clinical_intake.dart';
import '../initial_assessment/domain/initial_assessment.dart';
import '../initial_assessment/domain/life_area.dart';
import '../initial_assessment/domain/life_area_assessment.dart';
import '../initial_assessment/domain/patient_basics.dart';
import '../initial_assessment/domain/patient_intake.dart';
import '../patient_timeline/domain/patient_timeline_event.dart';
import '../patients/domain/patient.dart';
import '../questionnaires/domain/question_answer_type.dart';
import '../questionnaires/domain/questionnaire.dart';
import '../questionnaires/domain/questionnaire_patient_status.dart';
import '../results/domain/answered_question.dart';
import '../results/domain/category_result.dart';
import '../results/domain/result_snapshot.dart';
import '../results/domain/scoring_schema_result.dart';
import '../results/domain/scoring_snapshot.dart';
import '../results/domain/patient_response_summary.dart';
import '../results/domain/patient_result_detail.dart';
import '../results/domain/questionnaire_response_status.dart';
import '../results/domain/schema_activation.dart';
import '../results/domain/ysq_taxonomy.dart';
import '../patients/domain/patient_data_completion.dart';
import '../patients/domain/patient_vitals.dart';
import 'demo_mode.dart';

/// Dados FICTÍCIOS da paciente de exemplo. Nada aqui vem do banco.
final demoPatient = Patient(
  id: kDemoPatientId,
  fullName: 'Marina Exemplo',
  email: 'marina.exemplo@example.com',
  phone: '(11) 90000-0000',
  birthDate: DateTime(1992, 4, 18),
  gender: 'female',
  relationshipStatus: 'Solteira',
  educationLevel: 'Ensino superior completo',
  occupation: 'Designer',
  hasChildren: false,
  intakeSummary: 'Exemplo: busca terapia por ansiedade no trabalho e '
      'dificuldade em dizer não.',
  therapyDemands: 'Exemplo: lidar com a autocrítica e com a cobrança.',
  responsiblePsychologistName: 'Psicóloga Exemplo',
  accessStatus: PatientAccessStatus.active,
  isActive: true,
  createdAt: DateTime(2026, 9, 1),
);

const demoVitals = PatientVitals(
  lastCheckinDays: 1,
  activeGoals: 2,
  pendingQuestionnaires: 0,
);

const demoCompletion = PatientDataCompletion(
  patientId: kDemoPatientId,
  perfil: true,
  queixa: true,
  areas: true,
  historia: true,
  familia: true,
  questionarios: true,
);

// ── Questionários e resultado de Esquemas (fictícios) ─────────────────────

const demoQuestionnaires = [
  Questionnaire(
      id: 'dq1',
      code: 'YSQ_S3',
      name: 'YSQ-S3 · Questionário de Esquemas de Young',
      description: 'Inventário de esquemas iniciais desadaptativos.',
      isActive: true,
      clinicalStatus: QuestionnaireClinicalStatus.approved),
  Questionnaire(
      id: 'dq2',
      code: 'YAMI',
      name: 'YAMI · Inventário de Modos de Esquema',
      description: 'Modos de esquema de Young.',
      isActive: true,
      clinicalStatus: QuestionnaireClinicalStatus.approved),
  Questionnaire(
      id: 'dq3',
      code: 'YPI',
      name: 'YPI · Inventário Parental de Young',
      isActive: true,
      clinicalStatus: QuestionnaireClinicalStatus.approved),
];

const demoAssignedQuestionnaireIds = {'dq1', 'dq3'};

const demoQuestionnaireStatuses = {
  'dq1': QuestionnairePatientStatus.completed,
  'dq2': QuestionnairePatientStatus.draft,
};

const _demoScores = [
  4.6, 2.1, 3.8, 4.2, 1.9, 2.4, 5.0, 3.1, 2.2, //
  1.7, 4.4, 2.0, 3.3, 4.1, 2.6, 1.8, 3.0, 2.9,
];

ClinicalDashboardData demoDashboard() {
  final consolidated = <ConsolidatedSchemaRow>[
    for (final (i, s) in kYsqSchemas.indexed)
      ConsolidatedSchemaRow(
        name: s.name,
        code: s.code,
        score: _demoScores[i],
        responseId: 'dr1',
        isAutoActivated: const [0, 3, 6, 10, 13].contains(i),
        isPsiActivated: i == 2,
        instrumentName: 'YSQ-S3',
        instrumentCode: 'YSQ_S3',
        scaleMax: 6,
        domainCode: s.domainCode,
        domainOrder: kYsqDomains.firstWhere((d) => d.code == s.domainCode).order,
        schemaOrder: s.order,
        unmetNeed: s.unmetNeed,
      ),
  ];
  final top = [
    for (final r in consolidated.where((r) => r.isActivated).take(5))
      ClinicalDashboardScoreRow(name: r.name, code: r.code, score: r.score),
  ];
  return ClinicalDashboardData(
    patientName: 'Marina Exemplo',
    caseSummary: ClinicalCaseSummary(
      patientName: 'Marina Exemplo',
      structuredResultCount: 2,
      latestQuestionnaireAt: DateTime(2026, 11, 28),
      openProblemsCount: 2,
      activeGoalsCount: 2,
      relevantEventsCount: 4,
      topSchemas: top,
      topModes: const [],
      topAttachment: const [],
      topCoping: const [],
      highlightedProblems: const [],
      highlightedGoals: const [],
      relevantEvents: const [],
    ),
    callouts: const [
      ClinicalDashboardCallout(
          kind: ClinicalDashboardCalloutKind.missingYami,
          message: 'Nenhuma aplicação YAMI concluída.'),
    ],
    ysq: ClinicalInstrumentDashboard(
      responseId: 'dr1',
      questionnaireCode: 'YSQ_S3',
      questionnaireName: 'YSQ-S3',
      completedAt: DateTime(2026, 11, 28),
      topScores: top,
      allScores: [
        for (final r in consolidated)
          ClinicalDashboardScoreRow(name: r.name, code: r.code, score: r.score)
      ],
      scaleMax: 6,
    ),
    history: [
      ClinicalDashboardHistoryEntry(
          responseId: 'dr1',
          questionnaireCode: 'YSQ_S3',
          questionnaireName: 'YSQ-S3',
          completedAt: DateTime(2026, 11, 28),
          hasResults: true),
      ClinicalDashboardHistoryEntry(
          responseId: 'dr0',
          questionnaireCode: 'YSQ_S3',
          questionnaireName: 'YSQ-S3',
          completedAt: DateTime(2026, 9, 3),
          hasResults: true),
    ],
    consolidatedSchemas: consolidated,
  );
}

final demoResponses = [
  PatientResponseSummary(
    id: 'dr1',
    questionnaireId: 'dq1',
    questionnaireCode: 'YSQ_S3',
    questionnaireName: 'YSQ-S3 · Questionário de Esquemas de Young',
    status: QuestionnaireResponseStatus.completed,
    completedAt: DateTime(2026, 11, 28),
    answerCount: 90,
    hasResults: true,
    resultsCount: 18,
  ),
];

PatientResultDetail? demoResponseDetail(String id) {
  if (id != 'dr1') return null;
  return PatientResultDetail(
    id: 'dr1',
    patientId: kDemoPatientId,
    questionnaireId: 'dq1',
    questionnaireCode: 'YSQ_S3',
    questionnaireName: 'YSQ-S3 · Questionário de Esquemas de Young',
    status: QuestionnaireResponseStatus.completed,
    startedAt: DateTime(2026, 11, 28, 9),
    completedAt: DateTime(2026, 11, 28, 9, 40),
    answers: const [
      AnsweredQuestion(
          answerId: 'a1',
          questionId: 'qq1',
          code: 'YSQ_1',
          text: 'Exemplo: sinto que as pessoas não estarão lá quando eu precisar.',
          orderIndex: 1,
          answerType: QuestionAnswerType.likertScale,
          scaleMin: 1,
          scaleMax: 6,
          answerValue: 5),
      AnsweredQuestion(
          answerId: 'a2',
          questionId: 'qq2',
          code: 'YSQ_2',
          text: 'Exemplo: preciso me esforçar muito para ser aceita.',
          orderIndex: 2,
          answerType: QuestionAnswerType.likertScale,
          scaleMin: 1,
          scaleMax: 6,
          answerValue: 4),
    ],
    categoryResults: [
      CategoryResult(
        id: 'dc1',
        categoryCode: 'YSQ_S3',
        categoryName: 'YSQ-S3',
        snapshot: ResultSnapshot(
          version: ScoringSnapshot.demoVersion,
          categoryCode: 'YSQ_S3',
          categoryName: 'YSQ-S3',
          scoring: ScoringSnapshot(
            scaleMin: 1,
            scaleMax: 6,
            completedAt: DateTime(2026, 11, 28),
            schemas: [
              for (final (i, sc) in kYsqSchemas.indexed)
                ScoringSchemaResult(
                  id: 'dsc$i',
                  code: sc.code,
                  name: sc.name,
                  averageScore: _demoScores[i],
                  answeredItems: 5,
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

List<SchemaActivation> demoActivations(String responseId) => responseId ==
        'dr1'
    ? [
        SchemaActivation(
          id: 'ds1',
          questionnaireResponseId: 'dr1',
          schemaCode: kYsqSchemas[2].code,
          schemaName: kYsqSchemas[2].name,
          psiObservation: 'Exemplo: ativado pela psicóloga na sessão.',
          activatedByProfileId: 'demo-psi',
          createdAt: DateTime(2026, 12, 1),
        ),
      ]
    : const [];

// ── Dados iniciais, contexto de vida, linha do tempo, genograma (fictícios) ─

const demoInitialAssessment = InitialAssessment(
  patientId: kDemoPatientId,
  basics: PatientBasics(
    fullName: 'Marina Exemplo',
    preferredName: 'Mari',
    occupation: 'Designer',
    livesWith: 'Mora sozinha (exemplo)',
    hasChildren: false,
    usesMedication: false,
    psychiatricFollowup: false,
    importantToKnow: 'Exemplo: prefere conversar sobre o trabalho primeiro.',
    educationLevel: 'Ensino superior completo',
    relationshipStatus: 'Solteira',
  ),
  intake: PatientIntake(
    reasonForSeeking: 'Exemplo: ansiedade no trabalho e cobrança excessiva.',
    problemDuration: 'Cerca de dois anos',
    mainDiscomfort: 'Exemplo: dificuldade em dizer não.',
    expectations: 'Exemplo: ficar mais tranquila com as próprias escolhas.',
  ),
  clinicalIntake: ClinicalIntake(
    mainComplaint: 'Exemplo: ansiedade e autocrítica.',
    currentProblem: 'Exemplo: sobrecarga no trabalho.',
    patientGoals: 'Exemplo: aprender a colocar limites.',
  ),
  lifeAreas: [
    LifeAreaAssessment(
        area: LifeArea.workCareer,
        score: 4,
        suffering: 8,
        guidedAnswer: 'Exemplo: muita cobrança por prazos.'),
    LifeAreaAssessment(
        area: LifeArea.family, score: 6, suffering: 5),
    LifeAreaAssessment(
        area: LifeArea.emotionalHealth, score: 4, suffering: 7),
  ],
);

PatientTimelineEvent _demoEvent(String id, String title, String stage,
        {int? age, String? description}) =>
    PatientTimelineEvent(
      id: id,
      clinicId: 'demo-clinica',
      patientId: kDemoPatientId,
      title: title,
      periodLabel: stage,
      ageAtEvent: age,
      description: description,
      isSensitive: false,
      createdAt: DateTime(2026, 9, 1),
      updatedAt: DateTime(2026, 9, 1),
    );

final demoTimelineEvents = [
  _demoEvent('de1', 'Mudança de cidade', 'Infância',
      age: 8, description: 'Exemplo: a família mudou por causa do trabalho.'),
  _demoEvent('de2', 'Troca de escola', 'Adolescência', age: 15),
  _demoEvent('de3', 'Primeiro emprego', 'Vida adulta', age: 24),
  _demoEvent('de4', 'Início da terapia', 'Vida adulta', age: 33),
];

final _demoT = DateTime(2026, 9, 1);

GenogramPerson _demoPerson(
        String id, String nome, String rel, GenogramGender g, int year) =>
    GenogramPerson(
      id: id,
      clinicId: 'demo-clinica',
      patientId: kDemoPatientId,
      fullName: nome,
      relationshipToPatient: rel,
      gender: g,
      birthYear: year,
      isDeceased: false,
      isSensitive: false,
      createdAt: _demoT,
      updatedAt: _demoT,
    );

GenogramRelationship _demoRel(
        String a, String b, GenogramRelationshipType type) =>
    GenogramRelationship(
      id: '$a-$b',
      clinicId: 'demo-clinica',
      patientId: kDemoPatientId,
      personAId: a,
      personBId: b,
      relationshipType: type,
      isSensitive: false,
      createdAt: _demoT,
      updatedAt: _demoT,
    );

final demoGenogram = GenogramData(
  people: [
    _demoPerson('dpac', 'Marina Exemplo', 'Paciente', GenogramGender.female, 1992),
    _demoPerson('dmae', 'Carla Modelo', 'Mãe', GenogramGender.female, 1965),
    _demoPerson('dpai', 'João Modelo', 'Pai', GenogramGender.male, 1962),
    _demoPerson('dirm', 'Lucas Modelo', 'Irmão', GenogramGender.male, 1995),
  ],
  relationships: [
    _demoRel('dmae', 'dpac', GenogramRelationshipType.parentChild),
    _demoRel('dpai', 'dpac', GenogramRelationshipType.parentChild),
    _demoRel('dmae', 'dirm', GenogramRelationshipType.parentChild),
    _demoRel('dpai', 'dirm', GenogramRelationshipType.parentChild),
    _demoRel('dmae', 'dpai', GenogramRelationshipType.spouse),
  ],
);
