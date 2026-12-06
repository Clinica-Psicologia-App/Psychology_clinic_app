import '../../life_story/domain/life_story_enums.dart'
    show relationshipRoleDisplay;
import 'genogram_gender.dart';

class GenogramPerson {
  const GenogramPerson({
    required this.id,
    required this.clinicId,
    required this.patientId,
    this.createdBy,
    required this.fullName,
    this.nickname,
    this.relationshipToPatient,
    this.gender,
    this.birthYear,
    this.deathYear,
    required this.isDeceased,
    this.caregiverRole,
    this.illnessType,
    this.pregnancyLossType,
    this.notes,
    this.notesLoaded = false,
    this.notesLocked = false,
    required this.isSensitive,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String clinicId;
  final String patientId;
  final String? createdBy;
  final String fullName;
  final String? nickname;
  final String? relationshipToPatient;
  final GenogramGender? gender;
  final int? birthYear;
  final int? deathYear;
  final bool isDeceased;

  /// Papel de cuidado na criação do paciente (§22): chave crua do banco
  /// (`important` / `partial` / `no` / `dont_know`), sem acoplar ao enum de A.
  final String? caregiverRole;

  /// Condição de saúde/adoecimento: `physical`, `mental` ou `both`.
  /// Quando preenchido, o símbolo é desenhado com metade preenchida.
  final String? illnessType;

  /// Tipo de perda gestacional: `miscarriage` (aborto), `stillbirth` (natimorto)
  /// ou `abortion` (interrupção voluntária). Quando preenchido, o símbolo é um
  /// pequeno triângulo em vez de círculo/quadrado.
  final String? pregnancyLossType;

  final String? notes;

  /// false (padrão) = observações não lidas com sucesso: não editar nem enviar notes.
  final bool notesLoaded;

  /// true = já existe observação escrita pela equipe (a paciente não a lê nem a altera).
  final bool notesLocked;

  /// Cuidador(a) principal (teve papel importante) — destaque no genograma.
  bool get isPrimaryCaregiver => caregiverRole == 'important';

  /// Cuidador(a) parcial (em alguns períodos).
  bool get isPartialCaregiver => caregiverRole == 'partial';
  final bool isSensitive;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get displayName {
    return fullName.trim();
  }

  /// Parentesco em português (a chave gravada, como `mother`, nunca aparece).
  String? get relationshipLabel => relationshipRoleDisplay(relationshipToPatient);

  String? get lifeSpanLabel {
    if (birthYear == null && deathYear == null) return null;
    if (birthYear != null && deathYear != null) {
      return '$birthYear - $deathYear';
    }
    if (birthYear != null) return 'Nasc. $birthYear';
    return 'Falec. $deathYear';
  }

  factory GenogramPerson.fromJson(Map<String, dynamic> json) {
    return GenogramPerson(
      id: json['id'] as String,
      clinicId: json['clinic_id'] as String,
      patientId: json['patient_id'] as String,
      createdBy: json['created_by'] as String?,
      fullName: json['full_name'] as String,
      nickname: json['nickname'] as String?,
      relationshipToPatient: json['relationship_to_patient'] as String?,
      gender: genogramGenderFromStorage(json['gender'] as String?),
      birthYear: json['birth_year'] as int?,
      deathYear: json['death_year'] as int?,
      isDeceased: json['is_deceased'] as bool? ?? false,
      caregiverRole: json['caregiver_role'] as String?,
      illnessType: json['illness_type'] as String?,
      pregnancyLossType: json['pregnancy_loss_type'] as String?,
      notes: json['notes'] as String?,
      notesLoaded: json['notes_loaded'] as bool? ?? false,
      notesLocked: json['notes_locked'] as bool? ?? false,
      isSensitive: json['is_sensitive'] as bool? ?? false,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toLocal(),
    );
  }
}
