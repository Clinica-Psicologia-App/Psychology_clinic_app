import '../../clinic_entitlements/data/clinic_entitlements_repository.dart';
import '../../clinic_entitlements/domain/clinic_feature_entitlement.dart';
import '../../therapy_resources/data/therapy_resources_repository.dart';
import '../../therapy_resources/domain/patient_resource_access.dart';
import '../../therapy_resources/domain/therapy_resource.dart';
import '../demo_mode.dart';

/// Recursos liberados da clínica no exemplo: sem restrições (tudo habilitado).
class DemoClinicEntitlementsRepository
    implements ClinicEntitlementsRepository {
  @override
  Future<ClinicFeatureEntitlements> fetchCurrentClinicEntitlements() async =>
      ClinicFeatureEntitlements.empty;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}

/// Recursos terapêuticos de exemplo: biblioteca e liberações vazias.
class DemoTherapyResourcesRepository implements TherapyResourcesRepository {
  @override
  Future<List<TherapyResource>> listClinicResources(
          {bool activeOnly = true}) async =>
      const [];

  @override
  Future<List<PatientResourceAccess>> listAccessForPatient(
    String patientId, {
    bool activeOnly = false,
  }) async =>
      const [];

  @override
  Future<String> getPatientIdForCurrentProfile() async => '';

  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}
