import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../demo/demo_mode.dart';
import '../../demo/fakes/demo_patient_timeline_repository.dart';

import '../../profile/domain/profile_role.dart';
import '../data/patient_timeline_repository.dart';
import '../domain/patient_timeline_event.dart';

final patientTimelineRepositoryProvider =
    Provider<PatientTimelineRepository>((ref) {
  if (ref.watch(demoModeProvider)) return DemoPatientTimelineRepository();
  return PatientTimelineRepository();
});

final myPatientTimelineProvider = AsyncNotifierProvider<
    MyPatientTimelineNotifier, List<PatientTimelineEvent>>(
  MyPatientTimelineNotifier.new,
);

class MyPatientTimelineNotifier
    extends AsyncNotifier<List<PatientTimelineEvent>> {
  @override
  Future<List<PatientTimelineEvent>> build() async {
    return ref.read(patientTimelineRepositoryProvider).listMyEvents();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(patientTimelineRepositoryProvider).listMyEvents(),
    );
  }
}

class StaffPatientTimelineContext {
  const StaffPatientTimelineContext({
    required this.role,
    required this.patientId,
  });

  final ProfileRole role;
  final String patientId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StaffPatientTimelineContext &&
          role == other.role &&
          patientId == other.patientId;

  @override
  int get hashCode => Object.hash(role, patientId);
}

final staffPatientTimelineProvider = FutureProvider.family<
    List<PatientTimelineEvent>, StaffPatientTimelineContext>(
  (ref, ctx) {
    return ref
        .read(patientTimelineRepositoryProvider)
        .listForPatient(ctx.patientId);
  },
);

final patientTimelineEventDetailProvider =
    FutureProvider.family<PatientTimelineEvent?, String>((ref, id) {
  return ref.read(patientTimelineRepositoryProvider).getById(id);
});

class TimelineEventsForPersonContext {
  const TimelineEventsForPersonContext({
    required this.patientId,
    required this.personId,
  });

  final String patientId;
  final String personId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimelineEventsForPersonContext &&
          patientId == other.patientId &&
          personId == other.personId;

  @override
  int get hashCode => Object.hash(patientId, personId);
}

/// Eventos da linha do tempo vinculados a uma pessoa específica do genograma.
final timelineEventsForPersonProvider = FutureProvider.autoDispose
    .family<List<PatientTimelineEvent>, TimelineEventsForPersonContext>(
  (ref, ctx) {
    return ref.read(patientTimelineRepositoryProvider).listForPerson(
          patientId: ctx.patientId,
          personId: ctx.personId,
        );
  },
);
