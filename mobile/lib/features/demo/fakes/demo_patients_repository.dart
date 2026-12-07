import '../../patients/data/patients_repository.dart';
import '../../patients/domain/patient.dart';
import '../../patients/domain/patient_data_completion.dart';
import '../../patients/domain/patient_vitals.dart';
import '../../patients/domain/psychologist_alert.dart';
import '../../patients/domain/psychologist_option.dart';
import '../demo_data.dart';
import '../demo_mode.dart';

/// Pacientes de exemplo: só leitura, em memória. Qualquer método que gravaria
/// (ou que não foi previsto aqui) avisa e lança [DemoReadOnly].
class DemoPatientsRepository implements PatientsRepository {
  @override
  Future<List<Patient>> listPatients() async => [demoPatient];

  @override
  Future<Patient?> getPatientById(String id) async =>
      isDemoPatient(id) ? demoPatient : null;

  @override
  Future<Patient?> getMyPatient() async => null;

  @override
  Future<List<PsychologistOption>> listPsychologistsInClinic() async =>
      const [];

  @override
  Future<PatientVitals?> fetchVitals(String patientId) async =>
      isDemoPatient(patientId) ? demoVitals : null;

  @override
  Future<List<PsychologistAlert>> fetchAlerts() async => const [];

  @override
  Future<Map<String, PatientDataCompletion>>
      fetchPatientsDataCompletion() async =>
          {kDemoPatientId: demoCompletion};

  @override
  Future<Set<String>> fetchPatientIdsPendingResultsRelease() async =>
      const <String>{};

  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}
