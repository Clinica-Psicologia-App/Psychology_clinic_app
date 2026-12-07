import '../../life_story/data/life_story_repository.dart';
import '../../life_story/domain/clinical_hypothesis.dart';
import '../../life_story/domain/family_context.dart';
import '../../life_story/domain/family_person.dart';
import '../../life_story/domain/life_timeline_event.dart';
import '../../life_story/domain/timeline_person.dart';
import '../demo_mode.dart';

/// História de vida de exemplo (só leitura; vazia onde não há dado de exemplo).
class DemoLifeStoryRepository implements LifeStoryRepository {
  @override
  Future<String> getPatientIdForCurrentProfile() async => kDemoPatientId;

  @override
  Future<List<LifeTimelineEvent>> loadTimeline(String patientId) async =>
      const [];

  @override
  Future<List<TimelinePerson>> loadPeople(String patientId) async => const [];

  @override
  Future<List<FamilyPerson>> loadFamily(String patientId) async => const [];

  @override
  Future<FamilyContext> loadFamilyContext(String patientId) async =>
      const FamilyContext();

  @override
  Future<String?> loadClinicalComment(String personId) async => null;

  @override
  Future<List<ClinicalHypothesis>> loadHypotheses(String patientId) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}
