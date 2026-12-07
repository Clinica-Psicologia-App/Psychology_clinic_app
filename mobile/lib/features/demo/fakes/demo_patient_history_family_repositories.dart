import '../../initial_assessment/data/patient_family_repository.dart';
import '../../initial_assessment/data/patient_history_repository.dart';
import '../../initial_assessment/domain/patient_family.dart';
import '../../initial_assessment/domain/patient_history.dart';
import '../demo_mode.dart';

/// História (Mapa da Vida) de exemplo: sem entradas (só leitura).
class DemoPatientHistoryRepository implements PatientHistoryRepository {
  @override
  Future<String> getPatientIdForCurrentProfile() async => kDemoPatientId;

  @override
  Future<PatientHistory> load(String patientId) async =>
      PatientHistory(patientId: patientId);

  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}

/// Família de exemplo: sem pessoas extras (só leitura).
class DemoPatientFamilyRepository implements PatientFamilyRepository {
  @override
  Future<String> getPatientIdForCurrentProfile() async => kDemoPatientId;

  @override
  Future<PatientFamily> load(String patientId) async =>
      PatientFamily(patientId: patientId);

  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}
