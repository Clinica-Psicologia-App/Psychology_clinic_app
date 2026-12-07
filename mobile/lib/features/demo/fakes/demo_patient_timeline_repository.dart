import '../../patient_timeline/data/patient_timeline_repository.dart';
import '../../patient_timeline/domain/patient_timeline_event.dart';
import '../demo_data.dart';
import '../demo_mode.dart';

/// Linha do tempo de exemplo (só leitura).
class DemoPatientTimelineRepository implements PatientTimelineRepository {
  @override
  Future<List<PatientTimelineEvent>> listForPatient(String patientId) async =>
      isDemoPatient(patientId) ? demoTimelineEvents : const [];

  @override
  Future<PatientTimelineEvent?> getById(String id) async {
    for (final e in demoTimelineEvents) {
      if (e.id == id) return e;
    }
    return null;
  }

  @override
  Future<int> countForPatient(String patientId) async =>
      isDemoPatient(patientId) ? demoTimelineEvents.length : 0;

  @override
  Future<List<PatientTimelineEvent>> listMyEvents() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}
