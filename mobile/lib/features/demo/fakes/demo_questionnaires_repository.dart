import '../../profile/domain/profile_role.dart';
import '../../questionnaires/data/questionnaires_repository.dart';
import '../../questionnaires/domain/questionnaire.dart';
import '../../questionnaires/domain/questionnaire_patient_status.dart';
import '../demo_data.dart';
import '../demo_mode.dart';

/// Questionários de exemplo: só leitura. Gravar avisa e lança [DemoReadOnly].
class DemoQuestionnairesRepository implements QuestionnairesRepository {
  @override
  Future<List<Questionnaire>> listVisibleQuestionnaires({
    required ProfileRole role,
    required String patientId,
  }) async =>
      demoQuestionnaires;

  @override
  Future<String> getPatientIdForCurrentProfile() async => kDemoPatientId;

  @override
  Future<Set<String>> listActiveAssignmentQuestionnaireIds(
          String patientId) async =>
      demoAssignedQuestionnaireIds;

  @override
  Future<Map<String, QuestionnairePatientStatus>> getPatientResponseStatuses(
          String patientId) async =>
      demoQuestionnaireStatuses;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}
