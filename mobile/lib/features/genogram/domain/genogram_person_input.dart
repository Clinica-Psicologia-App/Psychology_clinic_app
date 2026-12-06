import 'genogram_gender.dart';
import 'genogram_person.dart';

class GenogramPersonInput {
  const GenogramPersonInput({
    required this.fullName,
    this.relationshipToPatient,
    this.gender,
    this.birthYear,
    this.deathYear,
    this.isDeceased = false,
    this.illnessType,
    this.pregnancyLossType,
    this.notes,
    this.writeNotes = true,
    this.isSensitive = false,
  });

  final String fullName;
  final String? relationshipToPatient;
  final GenogramGender? gender;
  final int? birthYear;
  final int? deathYear;
  final bool isDeceased;

  /// `physical` | `mental` | `both` — exibe meia-tinta no símbolo.
  final String? illnessType;

  /// `miscarriage` | `stillbirth` | `abortion` — exibe triângulo no genograma.
  final String? pregnancyLossType;

  final String? notes;

  /// Só envia `notes` ao banco quando true (carregadas com sucesso e alteradas).
  /// Omitir a chave no PATCH preserva a observação que está no banco.
  final bool writeNotes;
  final bool isSensitive;

  factory GenogramPersonInput.fromPerson(GenogramPerson person) {
    return GenogramPersonInput(
      fullName: person.fullName,
      relationshipToPatient: person.relationshipToPatient,
      gender: person.gender,
      birthYear: person.birthYear,
      deathYear: person.deathYear,
      isDeceased: person.isDeceased,
      illnessType: person.illnessType,
      pregnancyLossType: person.pregnancyLossType,
      notes: person.notes,
      writeNotes: false,
      isSensitive: person.isSensitive,
    );
  }

  String? validate() {
    if (fullName.trim().isEmpty) return 'Informe o nome.';
    if (fullName.trim().length > 200) {
      return 'Nome muito longo (máx. 200 caracteres).';
    }
    final yearError = _validateYear(birthYear, 'nascimento');
    if (yearError != null) return yearError;
    final deathError = _validateYear(deathYear, 'falecimento');
    if (deathError != null) return deathError;
    if (birthYear != null && deathYear != null && deathYear! < birthYear!) {
      return 'Ano de falecimento não pode ser anterior ao de nascimento.';
    }
    return null;
  }

  static String? _validateYear(int? year, String label) {
    if (year == null) return null;
    if (year < 1800 || year > 2200) {
      return 'Ano de $label inválido (use 1800-2200).';
    }
    return null;
  }

  Map<String, dynamic> toInsertJson() {
    return {
      'full_name': fullName.trim(),
      'nickname': null,
      'relationship_to_patient': _nullableTrim(relationshipToPatient),
      if (gender != null) 'gender': gender!.storageValue,
      if (birthYear != null) 'birth_year': birthYear,
      if (deathYear != null) 'death_year': deathYear,
      'is_deceased': isDeceased,
      'illness_type': illnessType,
      'pregnancy_loss_type': pregnancyLossType,
      if (writeNotes) 'notes': _nullableTrim(notes),
      'is_sensitive': isSensitive,
    };
  }

  Map<String, dynamic> toUpdateJson() => toInsertJson();

  static String? _nullableTrim(String? value) {
    if (value == null) return null;
    final t = value.trim();
    return t.isEmpty ? null : t;
  }
}
