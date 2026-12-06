import 'genogram_relationship_type.dart';

class GenogramRelationship {
  const GenogramRelationship({
    required this.id,
    required this.clinicId,
    required this.patientId,
    this.createdBy,
    required this.personAId,
    required this.personBId,
    required this.relationshipType,
    this.notes,
    this.notesLoaded = false,
    this.notesLocked = false,
    this.isAdoptive = false,
    required this.isSensitive,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String clinicId;
  final String patientId;
  final String? createdBy;
  final String personAId;
  final String personBId;
  final GenogramRelationshipType relationshipType;
  final String? notes;

  /// false (padrão) = observações não lidas com sucesso: não editar nem enviar notes.
  final bool notesLoaded;

  /// true = já existe observação escrita pela equipe (a paciente não a lê nem a altera).
  final bool notesLocked;

  /// Só relevante em [GenogramRelationshipType.parentChild]: filiação adotiva.
  final bool isAdoptive;
  final bool isSensitive;
  final DateTime createdAt;
  final DateTime updatedAt;

  String labelBetween(String personAName, String personBName) {
    return '$personAName - ${relationshipType.label} - $personBName';
  }

  bool involvesPerson(String personId) =>
      personAId == personId || personBId == personId;

  String? otherPersonId(String personId) {
    if (personAId == personId) return personBId;
    if (personBId == personId) return personAId;
    return null;
  }

  factory GenogramRelationship.fromJson(Map<String, dynamic> json) {
    return GenogramRelationship(
      id: json['id'] as String,
      clinicId: json['clinic_id'] as String,
      patientId: json['patient_id'] as String,
      createdBy: json['created_by'] as String?,
      personAId: json['person_a_id'] as String,
      personBId: json['person_b_id'] as String,
      relationshipType: genogramRelationshipTypeFromStorage(
        json['relationship_type'] as String?,
      ),
      notes: json['notes'] as String?,
      notesLoaded: json['notes_loaded'] as bool? ?? false,
      notesLocked: json['notes_locked'] as bool? ?? false,
      isAdoptive: json['is_adoptive'] as bool? ?? false,
      isSensitive: json['is_sensitive'] as bool? ?? false,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toLocal(),
    );
  }
}
