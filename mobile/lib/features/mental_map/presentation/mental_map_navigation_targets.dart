import '../../daily_monitors/presentation/daily_monitor_routes.dart';
import '../../clinical_dashboard/presentation/clinical_dashboard_routes.dart';
import '../../life_story/presentation/life_story_routes.dart';
import '../../patient_check_ins/presentation/patient_check_in_routes.dart';
import '../../patient_problems/presentation/patient_problem_routes.dart';
import '../../patient_timeline/presentation/patient_timeline_routes.dart';
import '../../personality_assessment/presentation/personality_assessment_routes.dart';
import '../../personality_reference/presentation/personality_reference_routes.dart';
import '../../psychoeducation/presentation/psychoeducation_routes.dart';
import '../../profile/domain/profile_role.dart';
import '../../questionnaires/presentation/questionnaire_routes.dart';
import '../../results/presentation/result_routes.dart';
import '../../therapy_goals/presentation/therapy_goal_routes.dart';
import '../../therapy_resources/presentation/therapy_resource_routes.dart';
import '../domain/mental_map_tree.dart';

/// Rotas de "Ver detalhes" por seção do mapa mental.
abstract final class MentalMapNavigationTargets {
  static String clinicalDashboard({
    required ProfileRole role,
    String? patientId,
  }) {
    if (role == ProfileRole.patient) {
      return ClinicalDashboardRoutes.patientList;
    }
    if (patientId == null) {
      throw ArgumentError('patientId obrigatório para staff');
    }
    // Psicólogo: o painel consolidado agora vive na tela de Questionários
    // (aba Panorama), não mais numa dashboard isolada.
    return QuestionnaireRoutes.list(role: role, patientId: patientId);
  }

  static String? questionnaireResults({
    required ProfileRole role,
    String? patientId,
  }) {
    if (role == ProfileRole.patient) {
      return QuestionnaireRoutes.list(role: ProfileRole.patient);
    }
    if (patientId == null) return null;
    return ResultRoutes.list(role: role, patientId: patientId);
  }

  static String? problems({required ProfileRole role, String? patientId}) {
    if (role == ProfileRole.patient) {
      return PatientProblemRoutes.patientList;
    }
    if (patientId == null) return null;
    return PatientProblemRoutes.staffList(role: role, patientId: patientId);
  }

  static String? therapyGoals({required ProfileRole role, String? patientId}) {
    if (role == ProfileRole.patient) {
      return TherapyGoalRoutes.patientList;
    }
    if (patientId == null) return null;
    return TherapyGoalRoutes.staffList(role: role, patientId: patientId);
  }

  static String? checkIns({required ProfileRole role, String? patientId}) {
    if (role == ProfileRole.patient) {
      return PatientCheckInRoutes.patientList;
    }
    if (patientId == null) return null;
    return PatientCheckInRoutes.staffList(role: role, patientId: patientId);
  }

  static String? dailyMonitors({required ProfileRole role, String? patientId}) {
    if (role == ProfileRole.patient) {
      return DailyMonitorRoutes.patientList;
    }
    if (patientId == null) return null;
    return DailyMonitorRoutes.staffHistory(role: role, patientId: patientId);
  }

  static String? timeline({required ProfileRole role, String? patientId}) {
    if (role == ProfileRole.patient) {
      return PatientTimelineRoutes.patientList;
    }
    if (patientId == null) return null;
    return PatientTimelineRoutes.staffList(role: role, patientId: patientId);
  }

  static String? questionnaireResult({
    required ProfileRole role,
    String? patientId,
    String? responseId,
  }) {
    if (role == ProfileRole.patient ||
        patientId == null ||
        responseId == null) {
      return null;
    }
    return ResultRoutes.detail(
      role: role,
      patientId: patientId,
      responseId: responseId,
    );
  }

  static String? genogram({required ProfileRole role, String? patientId}) {
    if (role == ProfileRole.patient) {
      // Genograma do paciente = "Minha Família" (fluxo Conhecer, modelo A), e
      // não o construtor clínico de B — o paciente não edita relações tipadas.
      return LifeStoryRoutes.myFamily;
    }
    if (patientId == null) return null;
    // Terapeuta: cai no MESMO painel canônico que a ficha abre (ver + editar),
    // em vez do construtor em lista isolado.
    return LifeStoryRoutes.genogramPanelFor(patientId);
  }

  /// Biblioteca de psicoeducação: o módulo publicado ([moduleId]) ou, sem ele,
  /// a lista geral.
  static String library({
    required ProfileRole role,
    String? moduleId,
    int? card,
  }) {
    final patient = role == ProfileRole.patient;
    if (moduleId == null) {
      return patient
          ? PsychoeducationRoutes.patient
          : PsychoeducationRoutes.psychologist;
    }
    return patient
        ? PsychoeducationRoutes.patientModule(moduleId, card: card)
        : PsychoeducationRoutes.psychologistModule(moduleId, card: card);
  }

  /// Destino de uma ponta da árvore (bibliotecas: ver [library]). Nulo = não há
  /// destino para este papel; a paciente nunca recebe rota de equipe.
  static String? treeAction({
    required ProfileRole role,
    String? patientId,
    required MentalMapTreeAction action,
  }) {
    final psychologist =
        role == ProfileRole.psychologist && patientId != null;
    return switch (action.type) {
      MentalMapTreeActionType.schemaCard ||
      MentalMapTreeActionType.transformLibrary =>
        null,
      MentalMapTreeActionType.questionnaireResult => questionnaireResult(
          role: role,
          patientId: patientId,
          responseId: action.responseId,
        ),
      MentalMapTreeActionType.questionnaireResultsList =>
        questionnaireResults(role: role, patientId: patientId),
      MentalMapTreeActionType.clinicalDashboard => psychologist
          ? clinicalDashboard(role: role, patientId: patientId)
          : null,
      MentalMapTreeActionType.therapyProblems =>
        problems(role: role, patientId: patientId),
      MentalMapTreeActionType.therapyGoals =>
        therapyGoals(role: role, patientId: patientId),
      MentalMapTreeActionType.timeline =>
        timeline(role: role, patientId: patientId),
      MentalMapTreeActionType.genogram =>
        genogram(role: role, patientId: patientId),
      MentalMapTreeActionType.personalityGuide => psychologist &&
              action.domainIndex != null &&
              action.facetIndex != null
          ? PersonalityReferenceRoutes.staffFacet(
              role: role,
              patientId: patientId,
              factorIndex: action.domainIndex!,
              facetIndex: action.facetIndex!,
            )
          : null,
      MentalMapTreeActionType.personalityAssessments => psychologist
          ? PersonalityAssessmentRoutes.staffList(
              role: role, patientId: patientId)
          : null,
      MentalMapTreeActionType.personalitySharedProfile =>
        role == ProfileRole.patient
            ? PersonalityAssessmentRoutes.patientShared
            : null,
    };
  }

  static String? therapyResources({
    required ProfileRole role,
    String? patientId,
  }) {
    if (role == ProfileRole.patient) {
      return TherapyResourceRoutes.patientList;
    }
    if (patientId == null) return null;
    return TherapyResourceRoutes.staffList(role: role, patientId: patientId);
  }
}
