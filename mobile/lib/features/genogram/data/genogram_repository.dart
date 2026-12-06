import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/error_mapper.dart';
import '../../../core/supabase/supabase_bootstrap.dart';
import '../domain/genogram_data.dart';
import '../domain/genogram_family_patterns.dart';
import '../domain/genogram_person.dart';
import '../domain/genogram_person_input.dart';
import '../domain/genogram_relationship.dart';
import '../domain/genogram_relationship_input.dart';

class GenogramRepository {
  GenogramRepository({SupabaseClient? client})
      : _client = client ?? SupabaseBootstrap.client;

  final SupabaseClient _client;

  // `notes` NÃO entra nos selects acima: a coluna só é legível pela função
  // get_genogram_notes (a paciente não lê observações escritas pela equipe).
  // Nunca usar select('*') nestas tabelas.

  /// Quem está logado (para decidir o que a paciente pode editar).
  String? get currentUserId => _client.auth.currentUser?.id;

  /// A paciente só altera o que ela criou, e a própria pessoa (vínculo
  /// 'Paciente'/'self'); linhas da equipe ficam só leitura para ela.
  static bool patientMayEdit({
    required String? createdBy,
    required String? currentUserId,
    String? relationshipToPatient,
  }) {
    if (relationshipToPatient == 'Paciente' || relationshipToPatient == 'self') {
      return true;
    }
    return createdBy != null && createdBy == currentUserId;
  }

  /// Observações (pessoas e relações) pela função do banco. Chaves
  /// `person:<id>` e `relationship:<id>`. Falha ou função ausente: `ok = false`
  /// (o genograma carrega, mas as observações NÃO são editáveis nem enviadas, para
  /// nunca gravar vazio por cima do que está no banco).
  Future<_Notes> _loadNotes(String patientId) async {
    try {
      final rows = await _client
          .rpc('get_genogram_notes', params: {'p_patient_id': patientId});
      final texts = <String, String>{};
      final locked = <String>{};
      for (final r in rows as List) {
        final row = Map<String, dynamic>.from(r as Map);
        final key = '${row['kind']}:${row['id']}';
        final text = row['notes'] as String?;
        if (row['locked'] == true) locked.add(key);
        if (text != null && text.trim().isNotEmpty) texts[key] = text;
      }
      return _Notes(texts, locked, ok: true);
    } catch (e) {
      debugPrint('Genograma: observações indisponíveis (${e.runtimeType}).');
      return const _Notes({}, {}, ok: false);
    }
  }

  /// Linha devolvida por insert/update (sem a coluna notes): usa o texto do
  /// formulário, que é o que a pessoa vê depois de salvar.
  static Map<String, dynamic> _returned(
    Object? row,
    String? notes, {
    required bool loaded,
  }) {
    final t = notes?.trim();
    return {
      ...Map<String, dynamic>.from(row as Map),
      'notes': (t == null || t.isEmpty) ? null : t,
      // Falha fechada: o objeto devolvido pelo save só vale como "notas lidas"
      // se o texto acabou de ser gravado; senão, recarregar antes de editar.
      'notes_loaded': loaded,
    };
  }

  static Map<String, dynamic> _withNotes(
    Map<String, dynamic> row,
    _Notes notes,
    String key,
  ) =>
      {
        ...row,
        'notes': notes.texts[key],
        'notes_loaded': notes.ok,
        'notes_locked': notes.locked.contains(key),
      };

  static const _personSelect =
      'id, clinic_id, patient_id, created_by, full_name, nickname, relationship_to_patient, gender, birth_year, death_year, is_deceased, caregiver_role, is_sensitive, created_at, updated_at';

  static const _relationshipSelect =
      'id, clinic_id, patient_id, created_by, person_a_id, person_b_id, relationship_type, is_adoptive, is_sensitive, created_at, updated_at';

  Future<String> getPatientIdForCurrentProfile() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) {
        throw AppException(
          code: AppExceptionCodes.unauthorized,
          message: 'Sessão não encontrada.',
        );
      }

      final row = await _client
          .from('patients')
          .select('id')
          .eq('profile_id', userId)
          .maybeSingle();

      if (row == null) {
        throw AppException(
          code: AppExceptionCodes.notFound,
          message: 'Cadastro de paciente não encontrado para este login.',
        );
      }

      return row['id'] as String;
    } catch (e) {
      throw mapToAppException(e);
    }
  }

  Future<({String patientId, String clinicId})> resolvePatientContext({
    String? patientId,
  }) async {
    try {
      final id = patientId ?? await getPatientIdForCurrentProfile();
      final row = await _client
          .from('patients')
          .select('id, clinic_id')
          .eq('id', id)
          .maybeSingle();

      if (row == null) {
        throw AppException(
          code: AppExceptionCodes.notFound,
          message: 'Paciente não encontrado.',
        );
      }

      return (
        patientId: row['id'] as String,
        clinicId: row['clinic_id'] as String,
      );
    } catch (e) {
      throw mapToAppException(e);
    }
  }

  Future<GenogramData> loadForPatient(String patientId) async {
    try {
      final viewerIsPatient = await _ensurePatientPerson(patientId);

      final peopleRows = await _client
          .from('genogram_people')
          .select(_personSelect)
          .eq('patient_id', patientId)
          .order('full_name');

      final relationshipRows = await _client
          .from('genogram_relationships')
          .select(_relationshipSelect)
          .eq('patient_id', patientId)
          .order('created_at', ascending: false);

      final notes = await _loadNotes(patientId);

      var people = (peopleRows as List)
          .map(
            (r) => GenogramPerson.fromJson(
              _withNotes(
                Map<String, dynamic>.from(r),
                notes,
                'person:${r['id']}',
              ),
            ),
          )
          .toList();

      var relationships = (relationshipRows as List)
          .map(
            (r) => GenogramRelationship.fromJson(
              _withNotes(
                Map<String, dynamic>.from(r),
                notes,
                'relationship:${r['id']}',
              ),
            ),
          )
          .toList();

      if (viewerIsPatient) {
        // Defesa em profundidade: o banco já esconde o sensível da paciente.
        people = people.where((p) => !p.isSensitive).toList();
        final visible = {for (final p in people) p.id};
        relationships = relationships
            .where(
              (r) =>
                  !r.isSensitive &&
                  visible.contains(r.personAId) &&
                  visible.contains(r.personBId),
            )
            .toList();
      }

      return GenogramData(people: people, relationships: relationships);
    } catch (e) {
      throw mapToAppException(e);
    }
  }

  Future<GenogramData> loadMyGenogram() async {
    final patientId = await getPatientIdForCurrentProfile();
    return loadForPatient(patientId);
  }

  /// Garante a pessoa do paciente; devolve true se quem está logado é a própria paciente.
  Future<bool> _ensurePatientPerson(String patientId) async {
    final existing = await _client
        .from('genogram_people')
        .select('id, gender, birth_year')
        .eq('patient_id', patientId)
        .eq('relationship_to_patient', 'Paciente')
        .limit(1);

    final patient = await _client
        .from('patients')
        .select('id, clinic_id, profile_id, full_name, gender, birth_date')
        .eq('id', patientId)
        .maybeSingle();

    if (patient == null) return false;
    final viewerIsPatient =
        _client.auth.currentUser?.id == patient['profile_id'];

    final rawGender = patient['gender'] as String?;
    final genderValue = GenogramRepository.mapPatientGender(rawGender);

    final rawBirthDate = patient['birth_date'] as String?;
    final birthYear = rawBirthDate != null
        ? DateTime.tryParse(rawBirthDate)?.year
        : null;

    final existingList = existing as List;
    if (existingList.isNotEmpty) {
      final row = existingList.first as Map<String, dynamic>;
      final needsUpdate =
          (genderValue != null && row['gender'] == null) ||
          (birthYear != null && row['birth_year'] == null);
      if (needsUpdate) {
        await _client.from('genogram_people').update({
          if (genderValue != null && row['gender'] == null)
            'gender': genderValue,
          if (birthYear != null && row['birth_year'] == null)
            'birth_year': birthYear,
        }).eq('id', row['id'] as String);
      }
      return viewerIsPatient;
    }

    final userId = _client.auth.currentUser?.id;
    await _client.from('genogram_people').insert({
      'clinic_id': patient['clinic_id'],
      'patient_id': patient['id'],
      if (userId != null) 'created_by': userId,
      'full_name': patient['full_name'],
      'nickname': null,
      'relationship_to_patient': 'Paciente',
      'is_deceased': false,
      'is_sensitive': false,
      if (genderValue != null) 'gender': genderValue,
      if (birthYear != null) 'birth_year': birthYear,
    });
    return viewerIsPatient;
  }

  static String? mapPatientGender(String? patientGender) {
    return switch (patientGender) {
      'male' || 'Masculino' || 'masculino' => 'male',
      'female' || 'Feminino' || 'feminino' => 'female',
      'other' || 'non_binary' || 'Não binário' || 'Outro' => 'other',
      'unknown' || 'Prefiro não informar' => 'unknown',
      _ => null,
    };
  }

  Future<GenogramPerson?> getPersonById(String id) async {
    try {
      final row = await _client
          .from('genogram_people')
          .select(_personSelect)
          .eq('id', id)
          .maybeSingle();

      if (row == null) return null;
      final notes = await _loadNotes(row['patient_id'] as String);
      return GenogramPerson.fromJson(
        _withNotes(Map<String, dynamic>.from(row), notes, 'person:$id'),
      );
    } catch (e) {
      throw mapToAppException(e);
    }
  }

  Future<GenogramRelationship?> getRelationshipById(String id) async {
    try {
      final row = await _client
          .from('genogram_relationships')
          .select(_relationshipSelect)
          .eq('id', id)
          .maybeSingle();

      if (row == null) return null;
      final notes = await _loadNotes(row['patient_id'] as String);
      return GenogramRelationship.fromJson(
        _withNotes(Map<String, dynamic>.from(row), notes, 'relationship:$id'),
      );
    } catch (e) {
      throw mapToAppException(e);
    }
  }

  Future<GenogramFamilyPatterns> getFamilyPatterns(String patientId) async {
    try {
      final row = await _client
          .from('genogram_family_patterns')
          .select('patient_id, pattern_keys, other_text')
          .eq('patient_id', patientId)
          .maybeSingle();

      if (row == null) return GenogramFamilyPatterns.empty(patientId);
      return GenogramFamilyPatterns.fromJson(Map<String, dynamic>.from(row));
    } catch (e) {
      throw mapToAppException(e);
    }
  }

  Future<void> saveFamilyPatterns({
    required String patientId,
    required Set<String> selectedKeys,
    String? otherText,
  }) async {
    final hasOther =
        selectedKeys.contains(GenogramFamilyPatternOption.other.key);
    final trimmedOther = otherText?.trim() ?? '';
    if (hasOther && trimmedOther.isEmpty) {
      throw AppException(
        code: AppExceptionCodes.validation,
        message: 'Descreva o outro padrão familiar percebido.',
      );
    }

    try {
      final ctx = await resolvePatientContext(patientId: patientId);
      await _client.from('genogram_family_patterns').upsert(
        {
          'clinic_id': ctx.clinicId,
          'patient_id': ctx.patientId,
          'pattern_keys': selectedKeys.toList()..sort(),
          'other_text': hasOther ? trimmedOther : null,
        },
        onConflict: 'patient_id',
      );
    } catch (e) {
      throw mapToAppException(e);
    }
  }

  Future<GenogramPerson> createPerson({
    required String clinicId,
    required String patientId,
    required GenogramPersonInput input,
    String? createdBy,
  }) async {
    final validation = input.validate();
    if (validation != null) {
      throw AppException(
        code: AppExceptionCodes.validation,
        message: validation,
      );
    }

    try {
      final userId = createdBy ?? _client.auth.currentUser?.id;
      final row = await _client
          .from('genogram_people')
          .insert({
            'clinic_id': clinicId,
            'patient_id': patientId,
            if (userId != null) 'created_by': userId,
            ...input.toInsertJson(),
          })
          .select(_personSelect)
          .single();

      return GenogramPerson.fromJson(
        _returned(row, input.notes, loaded: input.writeNotes),
      );
    } catch (e) {
      throw mapToAppException(e);
    }
  }

  Future<GenogramPerson> updatePerson({
    required String id,
    required GenogramPersonInput input,
  }) async {
    final validation = input.validate();
    if (validation != null) {
      throw AppException(
        code: AppExceptionCodes.validation,
        message: validation,
      );
    }

    try {
      final row = await _client
          .from('genogram_people')
          .update(input.toUpdateJson())
          .eq('id', id)
          .select(_personSelect)
          .single();

      return GenogramPerson.fromJson(
        _returned(row, input.notes, loaded: input.writeNotes),
      );
    } catch (e) {
      throw mapToAppException(e);
    }
  }

  Future<GenogramRelationship> createRelationship({
    required String clinicId,
    required String patientId,
    required GenogramRelationshipInput input,
    String? createdBy,
  }) async {
    final validation = input.validate();
    if (validation != null) {
      throw AppException(
        code: AppExceptionCodes.validation,
        message: validation,
      );
    }

    try {
      final userId = createdBy ?? _client.auth.currentUser?.id;
      final row = await _client
          .from('genogram_relationships')
          .insert({
            'clinic_id': clinicId,
            'patient_id': patientId,
            if (userId != null) 'created_by': userId,
            ...input.toInsertJson(),
          })
          .select(_relationshipSelect)
          .single();

      return GenogramRelationship.fromJson(
        _returned(row, input.notes, loaded: input.writeNotes),
      );
    } catch (e) {
      throw mapToAppException(e);
    }
  }

  Future<GenogramRelationship> updateRelationship({
    required String id,
    required GenogramRelationshipInput input,
  }) async {
    final validation = input.validate();
    if (validation != null) {
      throw AppException(
        code: AppExceptionCodes.validation,
        message: validation,
      );
    }

    try {
      final row = await _client
          .from('genogram_relationships')
          .update(input.toUpdateJson())
          .eq('id', id)
          .select(_relationshipSelect)
          .single();

      return GenogramRelationship.fromJson(
        _returned(row, input.notes, loaded: input.writeNotes),
      );
    } catch (e) {
      throw mapToAppException(e);
    }
  }
}

/// Resultado de get_genogram_notes: textos, linhas "locked" (observação da equipe
/// que a paciente não lê) e se a leitura deu certo.
class _Notes {
  const _Notes(this.texts, this.locked, {required this.ok});

  final Map<String, String> texts;
  final Set<String> locked;
  final bool ok;
}
