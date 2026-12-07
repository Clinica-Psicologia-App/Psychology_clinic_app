import '../../initial_assessment/data/initial_assessment_repository.dart';
import '../../initial_assessment/domain/assessment_catalog_item.dart';
import '../../initial_assessment/domain/initial_assessment.dart';
import '../demo_data.dart';
import '../demo_mode.dart';

/// Dados iniciais e contexto de vida de exemplo (só leitura).
class DemoInitialAssessmentRepository implements InitialAssessmentRepository {
  @override
  Future<InitialAssessment> load(String patientId) async =>
      isDemoPatient(patientId)
          ? demoInitialAssessment
          : InitialAssessment(patientId: patientId);

  @override
  Future<List<AssessmentCatalogItem>> loadEmotionalNeeds() async => const [];

  @override
  Future<String> getPatientIdForCurrentProfile() async => kDemoPatientId;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}
