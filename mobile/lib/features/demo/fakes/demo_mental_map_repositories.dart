import '../../daily_monitors/data/daily_monitors_repository.dart';
import '../../daily_monitors/domain/daily_monitor.dart';
import '../../mental_map/data/case_conceptualization_repository.dart';
import '../../mental_map/data/mental_map_repository.dart';
import '../../mental_map/domain/case_conceptualization.dart';
import '../../mental_map/domain/demands_text_history.dart';
import '../../patient_check_ins/data/patient_check_ins_repository.dart';
import '../../patient_check_ins/domain/patient_check_in.dart';
import '../../patient_problems/data/patient_problems_repository.dart';
import '../../patient_problems/domain/patient_problem.dart';
import '../../personality_assessment/data/personality_assessment_repository.dart';
import '../../personality_assessment/domain/personality_assessment.dart';
import '../../therapy_goals/data/therapy_goals_repository.dart';
import '../../therapy_goals/domain/therapy_goal.dart';
import '../demo_mode.dart';
import 'demo_entitlements_resources_repositories.dart';
import 'demo_genogram_repository.dart';
import 'demo_patient_timeline_repository.dart';
import 'demo_patients_repository.dart';
import 'demo_results_repository.dart';

/// Mapa mental de exemplo: o MESMO repositório real, montado só com
/// repositórios de exemplo (nada vai ao Supabase; só leitura).
MentalMapRepository buildDemoMentalMapRepository() => MentalMapRepository(
      demoMode: true,
      resultsRepository: DemoResultsRepository(),
      problemsRepository: _DemoProblems(),
      goalsRepository: _DemoGoals(),
      checkInsRepository: _DemoCheckIns(),
      monitorsRepository: _DemoMonitors(),
      timelineRepository: DemoPatientTimelineRepository(),
      genogramRepository: DemoGenogramRepository(),
      resourcesRepository: DemoTherapyResourcesRepository(),
      patientsRepository: DemoPatientsRepository(),
      personalityRepository: DemoPersonalityRepository(),
    );

class _DemoProblems implements PatientProblemsRepository {
  @override
  Future<List<PatientProblem>> listForPatient(String patientId) async =>
      const [];
  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}

class _DemoGoals implements TherapyGoalsRepository {
  @override
  Future<List<TherapyGoal>> listForPatient(String patientId) async =>
      const [];
  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}

class _DemoCheckIns implements PatientCheckInsRepository {
  @override
  Future<List<PatientCheckIn>> listForPatient(String patientId) async =>
      const [];
  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}

class _DemoMonitors implements DailyMonitorsRepository {
  @override
  Future<List<DailyMonitor>> listForPatient(String patientId) async =>
      const [];
  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}

/// Avaliações de personalidade de exemplo: nenhuma.
class DemoPersonalityRepository implements PersonalityAssessmentRepository {
  @override
  Future<List<PersonalityAssessment>> listForPatient(String patientId) async =>
      const [];
  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}

/// Conceitualização de caso de exemplo (só leitura).
class DemoCaseConceptualizationRepository
    implements CaseConceptualizationRepository {
  @override
  Future<CaseConceptualization> load(String patientId) async =>
      CaseConceptualization.empty();

  @override
  Future<DemandsTextHistory> loadDemandsHistory(String patientId) async =>
      DemandsTextHistory.empty;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}
