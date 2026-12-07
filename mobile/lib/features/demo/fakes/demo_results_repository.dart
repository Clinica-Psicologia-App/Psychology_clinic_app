import '../../results/data/results_repository.dart';
import '../../results/domain/patient_response_summary.dart';
import '../../results/domain/patient_result_detail.dart';
import '../../results/domain/schema_activation.dart';
import '../demo_data.dart';
import '../demo_mode.dart';

/// Resultados de exemplo: só leitura. Ativar/remover esquema avisa e lança.
class DemoResultsRepository implements ResultsRepository {
  @override
  Future<List<PatientResponseSummary>> listPatientResponses(
    String patientId, {
    bool onlyReviewed = false,
  }) async =>
      isDemoPatient(patientId) ? demoResponses : const [];

  @override
  Future<PatientResultDetail?> getResponseDetail(
    String responseId, {
    bool requireReviewed = false,
  }) async =>
      demoResponseDetail(responseId);

  @override
  Future<List<SchemaActivation>> listSchemaActivations(
    String responseId, {
    bool includeObservation = false,
  }) async =>
      demoActivations(responseId);

  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}
