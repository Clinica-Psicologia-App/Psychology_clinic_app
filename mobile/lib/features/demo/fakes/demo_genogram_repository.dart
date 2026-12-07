import '../../genogram/data/genogram_repository.dart';
import '../../genogram/domain/genogram_data.dart';
import '../../genogram/domain/genogram_family_patterns.dart';
import '../../genogram/domain/genogram_person.dart';
import '../../genogram/domain/genogram_relationship.dart';
import '../demo_data.dart';
import '../demo_mode.dart';

/// Genograma de exemplo (só leitura).
class DemoGenogramRepository implements GenogramRepository {
  @override
  Future<GenogramData> loadForPatient(String patientId) async => demoGenogram;

  @override
  Future<GenogramData> loadMyGenogram() async => demoGenogram;

  @override
  Future<String> getPatientIdForCurrentProfile() async => kDemoPatientId;

  @override
  Future<GenogramPerson?> getPersonById(String id) async {
    for (final p in demoGenogram.people) {
      if (p.id == id) return p;
    }
    return null;
  }

  @override
  Future<GenogramRelationship?> getRelationshipById(String id) async {
    for (final r in demoGenogram.relationships) {
      if (r.id == id) return r;
    }
    return null;
  }

  @override
  Future<GenogramFamilyPatterns> getFamilyPatterns(String patientId) async =>
      GenogramFamilyPatterns.empty(patientId);

  @override
  dynamic noSuchMethod(Invocation invocation) {
    showDemoNotice();
    throw DemoReadOnly();
  }
}
