// Dados fictícios do Mapa mental (psicóloga/paciente, cheio e vazio) e fakes de
// provider/auth, compartilhados pelos testes e pelo render do laboratório.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_data.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_gender.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_person.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_case_map_builder.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_case_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_check_in_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_clinical_core.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_data.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_genogram_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_goal_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_history_links.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_monitor_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_problem_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_questionnaire_block.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_score_highlight.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_therapy_plan.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_timeline_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_validation_summary.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';

const mapPsiProfile = UserProfile(
  id: 'psi-1',
  clinicId: 'clinic-1',
  role: ProfileRole.psychologist,
  fullName: 'Psicóloga Teste',
  email: 'psi@example.com',
  isActive: true,
);

const mapPatientProfile = UserProfile(
  id: 'pac-1',
  clinicId: 'clinic-1',
  role: ProfileRole.patient,
  fullName: 'Marina Silveira',
  email: 'marina@example.com',
  isActive: true,
);

final _t0 = DateTime(2026, 11, 3);

GenogramPerson _p(String id, String name, String rel, GenogramGender g,
        {int? birth}) =>
    GenogramPerson(
      id: id,
      clinicId: 'c',
      patientId: 'pac-1',
      fullName: name,
      relationshipToPatient: rel,
      gender: g,
      birthYear: birth,
      isDeceased: false,
      isSensitive: false,
      createdAt: _t0,
      updatedAt: _t0,
    );

MentalMapData fullMapData() {
  // Dados fictícios no formato real: somas ponderadas, máximo possível e
  // chaves de cor severity_* gravadas pelo banco.
  const ysqHighlights = [
    MentalMapScoreHighlight(
      name: 'Defectividade / Vergonha',
      code: 'YSQ_SCHEMA_DEFECTIVENESS',
      kind: 'schema',
      score: 24,
      maxPossibleScore: 30,
      severityColorKey: 'severity_high',
      severityLabel: 'Ativado',
    ),
    MentalMapScoreHighlight(
      name: 'Abandono / Instabilidade',
      code: 'YSQ_SCHEMA_ABANDONMENT',
      kind: 'schema',
      score: 19.5,
      maxPossibleScore: 30,
      severityColorKey: 'severity_moderate',
      severityLabel: 'Parcialmente ativado',
    ),
    MentalMapScoreHighlight(
      name: 'Padrões Inflexíveis',
      code: 'YSQ_SCHEMA_UNRELENTING',
      kind: 'schema',
      score: 12,
      maxPossibleScore: 30,
      severityColorKey: 'severity_low',
      severityLabel: 'Pouco ativado',
    ),
  ];
  const yamiHighlights = [
    MentalMapScoreHighlight(
      name: 'Criança Vulnerável',
      code: 'YAMI_VC_MODE_01',
      kind: 'schema',
      score: 87,
      maxPossibleScore: 120,
      severityColorKey: 'severity_high',
    ),
    MentalMapScoreHighlight(
      name: 'Protetor Desligado',
      code: 'YAMI_DP_MODE_05',
      kind: 'schema',
      score: 62,
      maxPossibleScore: 120,
      severityColorKey: 'severity_moderate',
    ),
  ];
  // sem máximo conhecido: número sem trilha
  const attachHighlights = [
    MentalMapScoreHighlight(
      name: 'Ansioso-ambivalente',
      code: 'ATT_AA',
      kind: 'schema',
      score: 3.7,
      severityColorKey: 'severity_moderate',
    ),
  ];
  const copingHighlights = [
    MentalMapScoreHighlight(
      name: 'Evitação',
      code: 'YCI_AVOIDANCE',
      kind: 'schema',
      score: 3.3,
      severityColorKey: 'severity_low',
    ),
  ];
  final done = DateTime(2026, 10, 20);
  final questionnaires = [
    MentalMapQuestionnaireBlock(
      responseId: 'r1',
      questionnaireCode: 'YSQ_S3_V1',
      questionnaireName: 'Questionário de Esquemas de Young (YSQ-S3)',
      completedAt: done,
      highlights: ysqHighlights,
    ),
    MentalMapQuestionnaireBlock(
      responseId: 'r2',
      questionnaireCode: 'YAMI_MODES_FOUNDATION_V1',
      questionnaireName: 'Inventário de Modos (YAMI)',
      completedAt: done,
      highlights: yamiHighlights,
    ),
    MentalMapQuestionnaireBlock(
      responseId: 'r3',
      questionnaireCode: 'ATTACHMENT_STYLES_V1',
      questionnaireName: 'Estilos de Apego',
      completedAt: done,
      requiresTherapistReview: true,
      highlights: attachHighlights,
    ),
    MentalMapQuestionnaireBlock(
      responseId: 'r4',
      questionnaireCode: 'YCI_FOUNDATION_V1',
      questionnaireName: 'Inventário de Estilos de Coping (YCI)',
      completedAt: done,
      highlights: copingHighlights,
    ),
  ];
  const problems = [
    MentalMapProblemSummary(
      id: 'p1',
      title: 'Ansiedade no trabalho',
      intensity: 7,
      statusLabel: 'Ativo',
    ),
    MentalMapProblemSummary(
      id: 'p2',
      title: 'Dificuldade para dormir',
      intensity: 5,
      statusLabel: 'Ativo',
    ),
  ];
  const goals = [
    MentalMapGoalSummary(
      id: 'g1',
      title: 'Conversar com meu irmão',
      statusLabel: 'Ativo',
      targetDateLabel: '15/12/2026',
      progress: 40,
    ),
    MentalMapGoalSummary(
      id: 'g2',
      title: 'Caminhar três vezes na semana',
      statusLabel: 'Ativo',
    ),
  ];
  final checkIn = MentalMapCheckInSummary(
    id: 'c1',
    moodScore: 6,
    anxietyScore: 7,
    energyScore: 4,
    problemIntensityScore: 6,
    checkedInAt: DateTime(2026, 11, 17),
  );
  const timeline = [
    MentalMapTimelineSummary(
      id: 't1',
      title: 'Mudança de cidade',
      dateLabel: '2008',
      isSensitive: false,
    ),
    MentalMapTimelineSummary(
      id: 't2',
      title: 'Separação dos pais',
      dateLabel: '2011',
      isSensitive: true,
    ),
  ];
  final genogram = GenogramData(
    people: [
      _p('P', 'Marina', 'Paciente', GenogramGender.female, birth: 1994),
      _p('Mo', 'Carla', 'mother', GenogramGender.female, birth: 1968),
      _p('Fa', 'João', 'father', GenogramGender.male, birth: 1965),
      _p('Ir', 'Lucas', 'brother', GenogramGender.male, birth: 1997),
    ],
    relationships: const [],
  );
  final caseMap = buildMentalCaseMap(
    patientName: 'Marina Silveira',
    patientInitials: 'MS',
    questionnaires: questionnaires,
    activeProblems: problems,
    activeGoals: goals,
    recentCheckIn: checkIn,
    timelineEvents: timeline,
    genogramData: genogram,
  );
  return MentalMapData(
    patientName: 'Marina Silveira',
    caseMap: caseMap,
    caseSummary: const MentalMapCaseSummary(
      therapyDemands: 'Reduzir a ansiedade no trabalho e melhorar o sono.',
      currentLifeContext: 'Mora sozinha; rotina intensa de trabalho.',
      intakeSummary: 'Busca terapia após período de sobrecarga.',
      centralHypotheses: ['Padrão de autoexigência', 'Medo de rejeição'],
      currentFocuses: ['Regulação da ansiedade', 'Rotina de sono'],
    ),
    validationSummary: const MentalMapValidationSummary(
      pendingQuestionnaireReviewCount: 0,
      hasTherapistInputs: true,
      hasClinicalSynthesis: true,
    ),
    clinicalCore: MentalMapClinicalCore(
      topSchemas: ysqHighlights,
      topModes: yamiHighlights,
      topProblemsByIntensity: problems,
      attachmentStyles: attachHighlights,
      copingStyles: copingHighlights,
      ysqCompletedAt: done,
      yamiCompletedAt: done,
      attachmentCompletedAt: done,
      copingCompletedAt: done,
    ),
    historyLinks: const MentalMapHistoryLinks(
      timelineEvents: [
        MentalMapTimelineHighlight(
          id: 't1',
          displayTitle: 'Mudança de cidade',
          dateLabel: '2008',
          isSensitive: false,
          emotionalImpact: 6,
        ),
      ],
      genogramPeople: [
        MentalMapGenogramPersonHighlight(
          id: 'Mo',
          displayName: 'Carla',
          isSensitive: false,
          relationshipToPatient: 'Mãe',
        ),
      ],
      genogramRelationships: [],
      parentalFigures: [
        MentalMapParentalFigureHighlight(
          figureLabel: 'Mãe',
          dominantStyle: 'Superprotetora',
        ),
      ],
      topAttachmentStyle: 'Ansioso-ambivalente',
      peopleCount: 4,
      relationshipCount: 3,
      sensitiveItemCount: 1,
    ),
    therapyPlan: MentalMapTherapyPlan(
      activeGoals: goals,
      activeProblems: problems,
      recentCheckIns: [checkIn],
      sparkline: const MentalMapCheckInSparkline(
        moodPoints: [5, 6, 4, 6, 6, 7, 6],
        anxietyPoints: [8, 7, 7, 6, 7, 7, 7],
        energyPoints: [4, 3, 4, 4, 5, 4, 4],
        showChart: true,
      ),
      resources: const MentalMapResourcesSummary(
        releasedCount: 4,
        completedCount: 1,
        viewedCount: 3,
      ),
      latestCheckIn: checkIn,
    ),
    questionnaires: questionnaires,
    activeProblems: problems,
    activeGoals: goals,
    recentCheckIn: checkIn,
    recentMonitors: [
      MentalMapMonitorSummary(
        id: 'm1',
        summaryLine: 'Humor 6 · Ansiedade 7',
        createdAt: DateTime(2026, 11, 16),
      ),
    ],
    recentTimelineEvents: timeline,
    genogram: const MentalMapGenogramSummary(
      peopleCount: 4,
      relationshipCount: 3,
      sensitivePeopleCount: 0,
      sensitiveRelationshipCount: 1,
    ),
  );
}

/// Paciente recém-cadastrado, como o repositório monta: 9 nós, todos
/// "Pendente" (não o MentalMapData.empty cru, que nem tem nós).
MentalMapData emptyMapData() {
  final caseMap = buildMentalCaseMap(
    patientName: 'Marina Silveira',
    patientInitials: 'MS',
    questionnaires: const [],
    activeProblems: const [],
    activeGoals: const [],
    recentCheckIn: null,
    timelineEvents: const [],
    genogramData: const GenogramData(people: [], relationships: []),
  );
  return MentalMapData(
    patientName: 'Marina Silveira',
    caseMap: caseMap,
    caseSummary: MentalMapCaseSummary.empty,
    validationSummary: MentalMapValidationSummary.empty,
    clinicalCore: MentalMapClinicalCore.empty,
    historyLinks: MentalMapHistoryLinks.empty,
    therapyPlan: MentalMapTherapyPlan.empty,
    questionnaires: const [],
    activeProblems: const [],
    activeGoals: const [],
    recentMonitors: const [],
    recentTimelineEvents: const [],
    genogram: MentalMapGenogramSummary.empty,
  );
}

class FakeMyMap extends MyMentalMapNotifier {
  FakeMyMap(this.data);
  final MentalMapData data;
  @override
  Future<MentalMapData> build() async => data;
}

class FakeMapAuth extends AuthController {
  FakeMapAuth(UserProfile profile) : super(_DummyRef()) {
    _profile = profile;
    state = AsyncValue.data(profile);
  }

  late final UserProfile _profile;

  @override
  Future<void> signOut() async {
    state = const AsyncValue.data(null);
  }

  @override
  Future<void> loadProfile() async {
    state = AsyncValue.data(_profile);
  }
}

class _DummyRef implements Ref {
  @override
  ProviderSubscription<T> listen<T>(
    ProviderListenable<T> provider,
    void Function(T? previous, T next) listener, {
    void Function(Object error, StackTrace stackTrace)? onError,
    bool? fireImmediately,
  }) {
    return _DummySubscription<T>();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DummySubscription<T> implements ProviderSubscription<T> {
  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
