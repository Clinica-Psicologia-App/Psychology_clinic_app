import '../../clinical_dashboard/data/clinical_dashboard_repository.dart';
import '../../clinical_dashboard/domain/clinical_dashboard_data.dart';
import '../demo_data.dart';
import '../demo_mode.dart';

/// Painel clínico de exemplo (só leitura).
class DemoClinicalDashboardRepository implements ClinicalDashboardRepository {
  @override
  Future<ClinicalDashboardData> loadForPatient(String patientId) async =>
      demoDashboard();

  @override
  Future<ClinicalDashboardData> loadMyDashboard() async => demoDashboard();

  @override
  Future<String> getPatientIdForCurrentProfile() async => kDemoPatientId;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}
