import '../../demo/demo_mode.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../../daily_monitors/data/daily_monitors_repository.dart';
import '../../genogram/domain/genogram_data.dart';
import '../../profile/domain/avatar_type.dart';
import '../../genogram/data/genogram_repository.dart';
import '../../patient_check_ins/data/patient_check_ins_repository.dart';
import '../../patient_infographic/domain/authorized_timeline_entry.dart';
import '../../patient_problems/data/patient_problems_repository.dart';
import '../../patient_problems/domain/patient_problem_status.dart';
import '../../patients/data/patients_repository.dart';
import '../../patient_timeline/data/patient_timeline_repository.dart';
import '../../patient_timeline/domain/patient_timeline_event.dart';
import '../../patient_timeline/domain/patient_timeline_event_input.dart';
import '../../personality_assessment/data/personality_assessment_repository.dart';
import '../../personality_assessment/domain/personality_assessment.dart';
import '../../results/data/results_repository.dart';
import '../../results/domain/schema_activation.dart';
import '../../therapy_goals/data/therapy_goals_repository.dart';
import '../../therapy_goals/domain/therapy_goal_status.dart';
import '../../therapy_resources/data/therapy_resources_repository.dart';
import '../domain/mental_map_aggregator.dart';
import '../domain/mental_case_map.dart';
import '../domain/mental_case_map_builder.dart';
import '../domain/mental_map_case_summary.dart';
import '../domain/mental_map_check_in_summary.dart';
import '../domain/mental_map_clinical_core_builder.dart';
import '../domain/mental_map_data.dart';
import '../domain/mental_map_genogram_summary.dart';
import '../domain/mental_map_goal_summary.dart';
import '../domain/mental_map_history_links_builder.dart';
import '../domain/mental_map_monitor_summary.dart';
import '../domain/mental_map_problem_summary.dart';
import '../domain/mental_map_questionnaire_block.dart';
import '../domain/mental_map_therapy_plan_builder.dart';
import '../domain/mental_map_timeline_summary.dart';
import '../domain/mental_map_validation_summary.dart';

/// Os acontecimentos que a psicóloga autorizou para o paciente: a mesma lista
/// do infográfico.
typedef AuthorizedTimelineReader = Future<List<AuthorizedTimelineEntry>>
    Function(String patientId);

/// Sem quem leia a lista, nada está autorizado.
Future<List<AuthorizedTimelineEntry>> _noneAuthorized(String patientId) async =>
    const [];

class MentalMapRepository {
  MentalMapRepository({
    this.demoMode = false,
    AuthorizedTimelineReader? authorizedTimeline,
    ResultsRepository? resultsRepository,
    PatientProblemsRepository? problemsRepository,
    TherapyGoalsRepository? goalsRepository,
    PatientCheckInsRepository? checkInsRepository,
    DailyMonitorsRepository? monitorsRepository,
    PatientTimelineRepository? timelineRepository,
    GenogramRepository? genogramRepository,
    TherapyResourcesRepository? resourcesRepository,
    PatientsRepository? patientsRepository,
    PersonalityAssessmentRepository? personalityRepository,
  })  : _results = resultsRepository ?? ResultsRepository(),
        _problems = problemsRepository ?? PatientProblemsRepository(),
        _goals = goalsRepository ?? TherapyGoalsRepository(),
        _checkIns = checkInsRepository ?? PatientCheckInsRepository(),
        _monitors = monitorsRepository ?? DailyMonitorsRepository(),
        _timeline = timelineRepository ?? PatientTimelineRepository(),
        _genogram = genogramRepository ?? GenogramRepository(),
        _resources = resourcesRepository ?? TherapyResourcesRepository(),
        _patients = patientsRepository ?? PatientsRepository(),
        _personality = personalityRepository ?? PersonalityAssessmentRepository(),
        _authorizedTimeline = authorizedTimeline ?? _noneAuthorized;

  /// Modo exemplo: nenhum id consulta o banco (só os repositórios de exemplo).
  final bool demoMode;

  final ResultsRepository _results;
  final PatientProblemsRepository _problems;
  final TherapyGoalsRepository _goals;
  final PatientCheckInsRepository _checkIns;
  final DailyMonitorsRepository _monitors;
  final PatientTimelineRepository _timeline;
  final GenogramRepository _genogram;
  final TherapyResourcesRepository _resources;
  final PatientsRepository _patients;
  final PersonalityAssessmentRepository _personality;
  final AuthorizedTimelineReader _authorizedTimeline;

  Future<String> resolvePatientId({String? patientId}) async {
    if (patientId != null) return patientId;
    return _problems.getPatientIdForCurrentProfile();
  }

  /// Ativações manuais (◎) do YSQ. Falha aqui não derruba o mapa: sem elas
  /// valem só as automáticas. A paciente lê só o que a liberação permite (RPC).
  Future<List<SchemaActivation>> _activationsFor(
    MentalMapQuestionnaireBlock block, {
    required bool patientView,
  }) async {
    if (!block.questionnaireCode.toUpperCase().contains('YSQ')) return const [];
    try {
      return await _results.listSchemaActivations(
        block.responseId,
        includeObservation: !patientView,
      );
    } catch (_) {
      return const [];
    }
  }

  /// Visão da psicóloga.
  Future<MentalMapData> loadForPatient(String patientId) =>
      _load(patientId, patientView: false);

  /// [patientView]: itens sensíveis saem na origem (nem título nem contagem), da
  /// linha do tempo só entra o que a psicóloga autorizou e a personalidade vem
  /// só da visão compartilhada.
  Future<MentalMapData> _load(
    String patientId, {
    required bool patientView,
  }) async {
    final patient = await _patients.getPatientById(patientId);
    final responses = await _results.listPatientResponses(patientId);
    var blocks = buildQuestionnaireBlocks(responses: responses);

    final enriched = <MentalMapQuestionnaireBlock>[];
    final questionnaireContexts = <MentalMapQuestionnaireContext>[];
    for (final block in blocks) {
      final detail = await _results.getResponseDetail(block.responseId);
      if (detail != null) {
        enriched.add(blockWithHighlights(
          block,
          detail,
          activations: await _activationsFor(block, patientView: patientView),
        ));
        if (detail.isParentalStyles) {
          questionnaireContexts.add(
            MentalMapQuestionnaireContext(
              responseId: block.responseId,
              questionnaireCode: block.questionnaireCode,
              completedAt: block.completedAt ?? detail.completedAt,
              figureSummaries: extractParentalFigureSummaries(detail),
            ),
          );
        }
      } else {
        enriched.add(block);
      }
    }
    blocks = enriched;

    final problems = await _problems.listForPatient(patientId);
    final activeProblems = problems
        .where((p) => p.status.isOpen)
        .map(
          (p) => MentalMapProblemSummary(
            id: p.id,
            title: p.title,
            intensity: p.intensity,
            statusLabel: p.status.label,
          ),
        )
        .toList();

    final goals = await _goals.listForPatient(patientId);
    final today = DateTime.now();
    final activeGoals = goals
        .where((g) => g.status == TherapyGoalStatus.active)
        .map(
          (g) => MentalMapGoalSummary(
            id: g.id,
            title: g.title,
            statusLabel: g.status.label,
            description: (g.description ?? '').trim().isEmpty
                ? null
                : g.description!.trim(),
            targetDateLabel:
                g.targetDate != null ? _formatDate(g.targetDate!) : null,
            isOverdue: g.targetDate != null &&
                DateTime(g.targetDate!.year, g.targetDate!.month,
                        g.targetDate!.day)
                    .isBefore(DateTime(today.year, today.month, today.day)),
            progress: g.progress,
            linkedLabels: [
              for (final l in g.linkedSchemas)
                if (l.name.trim().isNotEmpty) l.name.trim(),
            ],
          ),
        )
        .toList();

    final checkIns = await _checkIns.listForPatient(patientId);
    final checkInSummaries = checkIns
        .map(
          (c) => MentalMapCheckInSummary(
            id: c.id,
            moodScore: c.moodScore,
            anxietyScore: c.anxietyScore,
            energyScore: c.energyScore,
            problemIntensityScore: c.problemIntensityScore,
            checkedInAt: c.checkedInAt,
          ),
        )
        .toList(growable: false);
    MentalMapCheckInSummary? recentCheckIn;
    if (checkInSummaries.isNotEmpty) {
      recentCheckIn = checkInSummaries.first;
    }

    final resourceAccess = await _resources.listAccessForPatient(patientId);

    final monitors = await _monitors.listForPatient(patientId);
    final recentMonitors = monitors.take(3).map((m) {
      return MentalMapMonitorSummary(
        id: m.id,
        summaryLine: m.summaryLine,
        createdAt: m.createdAt,
      );
    }).toList();

    final allEvents = await _timeline.listForPatient(patientId);
    final timelineEvents =
        patientView ? await _forPatient(patientId, allEvents) : allEvents;
    final sorted = sortTimelineEventsChronologically(timelineEvents);
    final recentTimeline = sorted.take(5).map((e) {
      return MentalMapTimelineSummary(
        id: e.id,
        title: e.title,
        dateLabel: e.dateLabel,
        isSensitive: e.isSensitive,
      );
    }).toList();

    final personalityAssessments = patientView
        ? await _sharedPersonality()
        : await _personality.listForPatient(patientId);

    final fullGenogram = await _genogram.loadForPatient(patientId);
    final genogramData =
        patientView ? _withoutSensitive(fullGenogram) : fullGenogram;
    var sensitivePeople = 0;
    for (final p in genogramData.people) {
      if (p.isSensitive) sensitivePeople++;
    }
    var sensitiveRels = 0;
    for (final r in genogramData.relationships) {
      if (r.isSensitive) sensitiveRels++;
    }

    // Motivo da busca relatado pelo paciente no módulo Conhecer.
    String? patientReason;
    try {
      if (demoMode) throw DemoReadOnly();
      final intakeRow = await Supabase.instance.client
          .from('patient_intake')
          .select('reason_for_seeking')
          .eq('patient_id', patientId)
          .maybeSingle();
      final raw = intakeRow?['reason_for_seeking'] as String?;
      if ((raw ?? '').trim().isNotEmpty) patientReason = raw!.trim();
    } catch (_) {}

    final caseSummary = patient == null
        ? MentalMapCaseSummary.empty
        : buildCaseSummary(
            patient: patient,
            questionnaires: blocks,
            activeProblems: activeProblems,
            activeGoals: activeGoals,
            patientReason: patientReason,
          );
    final validationSummary = patient == null
        ? MentalMapValidationSummary.empty
        : buildValidationSummary(
            patient: patient,
            questionnaires: blocks,
            activeProblems: activeProblems,
            activeGoals: activeGoals,
            caseSummary: caseSummary,
          );

    return MentalMapData(
      patientName: patient?.fullName ?? 'Paciente',
      caseMap: buildMentalCaseMap(
        patientName: patient?.fullName ?? 'Paciente',
        patientInitials: _initialsOf(patient?.fullName ?? ''),
        patientAvatarType: _toMapAvatarType(
          patient?.avatarType ?? AvatarType.initials,
        ),
        patientPhotoUrl: patient?.photoUrl,
        patientAvatarConfig: patient?.avatarConfig?.toJson(),
        questionnaires: blocks,
        activeProblems: activeProblems,
        activeGoals: activeGoals,
        recentCheckIn: recentCheckIn,
        timelineEvents: recentTimeline,
        genogramData: genogramData,
        questionnaireContexts: questionnaireContexts,
        personalityAssessments: personalityAssessments,
        patientView: patientView,
      ),
      caseSummary: caseSummary,
      validationSummary: validationSummary,
      clinicalCore: buildMentalMapClinicalCore(
        questionnaires: blocks,
        activeProblems: activeProblems,
      ),
      historyLinks: buildMentalMapHistoryLinks(
        timelineEvents: timelineEvents,
        genogramData: genogramData,
        questionnaires: blocks,
        questionnaireContexts: questionnaireContexts,
      ),
      therapyPlan: buildMentalMapTherapyPlan(
        activeGoals: activeGoals,
        activeProblems: activeProblems,
        checkIns: checkInSummaries,
        resourceAccess: resourceAccess,
      ),
      questionnaires: blocks,
      activeProblems: activeProblems,
      activeGoals: activeGoals,
      recentCheckIn: recentCheckIn,
      recentMonitors: recentMonitors,
      recentTimelineEvents: recentTimeline,
      genogram: MentalMapGenogramSummary(
        peopleCount: genogramData.people.length,
        relationshipCount: genogramData.relationships.length,
        sensitivePeopleCount: sensitivePeople,
        sensitiveRelationshipCount: sensitiveRels,
      ),
      personalityAssessments: personalityAssessments,
    );
  }

  Future<MentalMapData> loadMyMentalMap() async {
    final patientId = await resolvePatientId();
    return _load(patientId, patientView: true);
  }

  /// Falha aqui deixa só a Personalidade pendente, sem derrubar o mapa.
  Future<List<PersonalityAssessment>> _sharedPersonality() async {
    try {
      return await _personality.listSharedForCurrentPatient();
    } catch (e) {
      _logFailure('personalidade compartilhada', e);
      return const [];
    }
  }

  /// Autorizados e não sensíveis. Sem conseguir ler a lista, nenhum.
  Future<List<PatientTimelineEvent>> _forPatient(
    String patientId,
    List<PatientTimelineEvent> events,
  ) async {
    try {
      final authorized = {
        for (final entry in await _authorizedTimeline(patientId)) entry.id,
      };
      return [
        for (final e in events)
          if (!e.isSensitive && authorized.contains(e.id)) e,
      ];
    } catch (e) {
      _logFailure('linha do tempo autorizada', e);
      return const [];
    }
  }

  /// Só o que se tentou ler e o tipo da falha: a mensagem do erro pode trazer
  /// dado da pessoa.
  static void _logFailure(String what, Object error) {
    final kind = error is AppException ? error.code : '${error.runtimeType}';
    debugPrint('Mapa mental: falha ao ler $what ($kind).');
  }

  /// Sem pessoas nem relações sensíveis, nem relações ligadas a quem é.
  static GenogramData _withoutSensitive(GenogramData data) {
    final hidden = {
      for (final p in data.people)
        if (p.isSensitive) p.id,
    };
    return GenogramData(
      people: data.people.where((p) => !p.isSensitive).toList(),
      relationships: data.relationships
          .where((r) =>
              !r.isSensitive &&
              !hidden.contains(r.personAId) &&
              !hidden.contains(r.personBId))
          .toList(),
    );
  }

  static String _formatDate(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$d/$m/${date.year}';
  }

  static String _initialsOf(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'P';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  static MentalCaseMapAvatarType _toMapAvatarType(AvatarType t) => switch (t) {
        AvatarType.photo => MentalCaseMapAvatarType.photo,
        AvatarType.custom => MentalCaseMapAvatarType.custom,
        AvatarType.initials => MentalCaseMapAvatarType.initials,
      };
}
