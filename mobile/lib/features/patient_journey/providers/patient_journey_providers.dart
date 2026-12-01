import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';
import '../../clinic_entitlements/domain/clinic_feature_entitlement.dart';
import '../../clinic_entitlements/providers/clinic_entitlements_providers.dart';
import '../../patients/providers/patients_providers.dart';
import '../data/patient_journey_repository.dart';
import '../domain/journey_step.dart';
import '../domain/patient_journey_progress.dart';

final patientJourneyRepositoryProvider =
    Provider<PatientJourneyRepository>((ref) {
  return PatientJourneyRepository();
});

final patientJourneyPatientIdProvider = FutureProvider<String>((ref) async {
  return ref
      .read(patientJourneyRepositoryProvider)
      .getPatientIdForCurrentProfile();
});

final patientJourneyProgressProvider =
    FutureProvider<PatientJourneyProgress>((ref) async {
  final patientId = await ref.watch(patientJourneyPatientIdProvider.future);
  return ref.read(patientJourneyRepositoryProvider).loadProgress(patientId);
});

final patientJourneyStepsProvider =
    FutureProvider<List<JourneyStep>>((ref) async {
  // Só um plano lido com sucesso libera o que depende dele. Carregando, com
  // erro ou sem perfil (aí o provider do plano devolve vazio, que libera
  // tudo), essas etapas ficam indisponíveis; puxar para atualizar relê.
  final plan = ref.watch(currentClinicEntitlementsProvider);
  final signedIn = ref.watch(authControllerProvider).valueOrNull != null;
  final entitlements = signedIn && !plan.isLoading && !plan.hasError
      ? plan.valueOrNull
      : null;
  final progress = await ref.watch(patientJourneyProgressProvider.future);
  final myPatient = await ref.watch(myPatientProvider.future);
  return buildPatientJourneySteps(
    progress,
    entitlements: entitlements ?? ClinicFeatureEntitlements.empty,
    planKnown: entitlements != null,
    // Sem registro/liberação → bloqueado (não expõe resultados antes da hora).
    resultsReleased: myPatient?.resultsReleased ?? false,
  );
});
