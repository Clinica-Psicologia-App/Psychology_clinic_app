import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../clinic_entitlements/providers/clinic_entitlements_providers.dart';
import '../../../initial_assessment/domain/timeline_entry.dart';
import '../../../initial_assessment/providers/patient_history_providers.dart';
import '../../../patient_journey/domain/journey_step.dart';
import '../../../patient_journey/domain/journey_step_id.dart';
import '../../../personality_assessment/providers/personality_assessment_providers.dart';
import '../../../profile/domain/profile_role.dart';
import '../../../questionnaires/domain/questionnaire_patient_status.dart';
import '../../../questionnaires/providers/questionnaires_providers.dart';
import '../../../therapy_resources/providers/therapy_resources_providers.dart';
import '../../domain/patient.dart';
import '../../providers/patients_providers.dart';

/// O que a psicóloga libera ao paciente, juntado dos providers que as telas de
/// cada assunto já usam. Nada aqui grava nem consulta algo novo.

const releasesRole = ProfileRole.psychologist;

enum ReleaseKind {
  questionnaires,
  results,
  resources,
  films,
  timeline,
  personality
}

extension ReleaseKindInfo on ReleaseKind {
  String get title => switch (this) {
        ReleaseKind.questionnaires => 'Questionários',
        ReleaseKind.results => 'Resultados e mapa mental',
        ReleaseKind.resources => 'Recursos terapêuticos',
        ReleaseKind.films => 'Filmes e séries',
        ReleaseKind.timeline => 'Acontecimentos no infográfico',
        ReleaseKind.personality => 'Perfil de personalidade',
      };

  /// Onde o paciente vê.
  String get where => switch (this) {
        ReleaseKind.questionnaires => 'Trilha › "Questionários"',
        ReleaseKind.results => 'Trilha: resultados, mapa mental e cartões',
        ReleaseKind.resources => 'Início › Biblioteca › "Meus recursos"',
        ReleaseKind.films => 'Trilha › "Biblioteca terapêutica"',
        ReleaseKind.timeline => 'Linha da vida › "Infográfico"',
        ReleaseKind.personality => 'Cartão "Personalidade" no início',
      };

  String get emptyText => switch (this) {
        ReleaseKind.questionnaires =>
          'Nenhum instrumento habilitado para você.',
        ReleaseKind.resources =>
          'Cadastre o primeiro material para começar a liberar.',
        ReleaseKind.timeline => 'Nenhum evento registrado ainda.',
        ReleaseKind.personality =>
          'Nenhuma avaliação de personalidade registrada.',
        ReleaseKind.results || ReleaseKind.films => '',
      };

  /// Módulos do plano da clínica de que o assunto depende (todos).
  List<String> get featureKeys => switch (this) {
        ReleaseKind.questionnaires => const ['questionnaires'],
        // A psicóloga chega aos resultados pelos questionários, e o paciente
        // só os vê com os relatórios.
        ReleaseKind.results => const ['questionnaires', 'reports'],
        ReleaseKind.resources || ReleaseKind.films => const ['resources'],
        ReleaseKind.timeline || ReleaseKind.personality => const [],
      };
}

class ReleaseItem {
  const ReleaseItem({
    required this.id,
    required this.title,
    required this.released,
    this.subtitle,
    this.group,
    this.releasedAt,
    this.accessId,
    this.entry,
  });

  /// Id do que se libera (questionário, recurso, evento, avaliação).
  final String id;
  final String title;
  final String? subtitle;

  /// Bloco dentro da folha ("Esquemas", "Apego").
  final String? group;
  final bool released;
  final DateTime? releasedAt;

  /// Liberação ativa de um recurso (é ela que se revoga).
  final String? accessId;

  /// Acontecimento, para abrir o editor de sempre.
  final TimelineEntry? entry;
}

enum ReleaseState { none, partial, all }

extension ReleaseStateLabel on ReleaseState {
  String get label => switch (this) {
        ReleaseState.none => 'Nada liberado',
        ReleaseState.partial => 'Parte liberada',
        ReleaseState.all => 'Tudo liberado',
      };
}

class ReleaseCategory {
  const ReleaseCategory(
    this.kind, {
    this.items,
    this.blocked = false,
    this.revocable,
  });

  final ReleaseKind kind;

  /// Nulo quando não há o que contar: filmes (a psicóloga não lê o que já
  /// indicou) e módulo fora do plano.
  final AsyncValue<List<ReleaseItem>>? items;
  final bool blocked;

  /// Liberado antes de o plano bloquear: revogar reduz a exposição, então
  /// continua possível. Não entra na conta.
  final ReleaseItem? revocable;

  bool get countable => !blocked && kind != ReleaseKind.films;

  List<ReleaseItem>? get list => items?.valueOrNull;

  int get released => list?.where((i) => i.released).length ?? 0;
  int get total => list?.length ?? 0;

  double get fraction => total == 0 ? 0 : released / total;

  ReleaseState get state {
    if (released == 0) return ReleaseState.none;
    return released < total ? ReleaseState.partial : ReleaseState.all;
  }
}

class ReleasesSummary {
  const ReleasesSummary({
    required this.categories,
    this.completedQuestionnaires,
    this.patientTrail,
  });

  final List<ReleaseCategory> categories;

  /// A trilha do paciente quanto ao plano e à liberação dos resultados (sem o
  /// progresso dele). Nula enquanto um dos dois não se sabe.
  final List<JourneyStep>? patientTrail;

  /// Dos questionários liberados, quantos o paciente concluiu (nulo se ainda
  /// não se sabe).
  final int? completedQuestionnaires;

  ReleaseCategory of(ReleaseKind kind) =>
      categories.firstWhere((c) => c.kind == kind);

  Iterable<ReleaseCategory> get _counted =>
      categories.where((c) => c.countable);

  /// Só há total quando todas as fontes que entram na conta carregaram.
  bool get complete => _counted.every(
        (c) => c.items != null && !c.items!.hasError && c.items!.hasValue,
      );

  JourneyStep? patientStep(JourneyStepId id) =>
      patientTrail?.where((step) => step.id == id).firstOrNull;

  int get released => _counted.fold(0, (sum, c) => sum + c.released);
  int get total => _counted.fold(0, (sum, c) => sum + c.total);

  ReleaseState get state {
    if (released == 0) return ReleaseState.none;
    return released < total ? ReleaseState.partial : ReleaseState.all;
  }
}

/// Erro vence (não mostrar como atual o que não deu para atualizar).
AsyncValue<T> _join<A, B, T>(
  AsyncValue<A> a,
  AsyncValue<B> b,
  T Function(A a, B b) build,
) {
  if (a.hasError) return AsyncValue.error(a.error!, a.stackTrace!);
  if (b.hasError) return AsyncValue.error(b.error!, b.stackTrace!);
  if (a.hasValue && b.hasValue) {
    return AsyncValue.data(build(a.requireValue, b.requireValue));
  }
  return const AsyncValue.loading();
}

AsyncValue<T> _map<A, T>(AsyncValue<A> a, T Function(A a) build) =>
    _join(a, const AsyncValue.data(null), (value, _) => build(value));

String formatReleaseDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';

final patientReleasesProvider =
    Provider.autoDispose.family<ReleasesSummary, String>((ref, patientId) {
  final entitlements = ref.watch(currentClinicEntitlementsProvider);
  bool enabled(String key) => entitlements.valueOrNull?.isEnabled(key) ?? true;

  int? completed;

  ReleaseCategory category(
    ReleaseKind kind,
    AsyncValue<List<ReleaseItem>> Function() items,
  ) {
    final keys = kind.featureKeys;
    if (keys.isNotEmpty) {
      // Sem saber o plano, nada de consultar nem mostrar ação.
      if (!entitlements.hasValue) {
        return ReleaseCategory(
          kind,
          items: entitlements.hasError
              ? AsyncValue.error(entitlements.error!, entitlements.stackTrace!)
              : const AsyncValue.loading(),
        );
      }
      if (!keys.every(enabled)) return ReleaseCategory(kind, blocked: true);
    }
    return ReleaseCategory(kind, items: items());
  }

  final questionnaires = category(ReleaseKind.questionnaires, () {
    final list = ref.watch(questionnairesListProvider(
      QuestionnaireListContext(role: releasesRole, patientId: patientId),
    ));
    final ids = ref.watch(patientAssignmentIdsProvider(patientId));
    final status = ref.watch(questionnairePatientStatusProvider(patientId));
    final assigned = ids.valueOrNull;
    final answers = status.valueOrNull;
    if (assigned != null && answers != null) {
      completed = assigned
          .where((id) => answers[id] == QuestionnairePatientStatus.completed)
          .length;
    }
    return _join(list, ids, (all, released) {
      return [
        // Esquemas primeiro, apego depois (as duas telas de hoje).
        for (final attachment in const [false, true])
          for (final q in all)
            if (q.isAttachmentStyles == attachment)
              ReleaseItem(
                id: q.id,
                title: q.name,
                subtitle: q.code,
                group: attachment ? 'Apego' : 'Esquemas',
                released: released.contains(q.id),
              ),
      ];
    });
  });

  ReleaseItem resultsItem(Patient patient) => ReleaseItem(
        id: patientId,
        title: 'Resultados dos questionários e mapa mental',
        subtitle: 'Tudo ou nada, por paciente',
        released: patient.resultsReleased,
        releasedAt: patient.resultsReleasedAt,
      );

  var results = category(ReleaseKind.results, () {
    return _map(ref.watch(patientDetailProvider(patientId)), (patient) {
      return [if (patient != null) resultsItem(patient)];
    });
  });
  if (results.blocked) {
    final patient = ref.watch(patientDetailProvider(patientId)).valueOrNull;
    if (patient != null && patient.resultsReleased) {
      results = ReleaseCategory(
        ReleaseKind.results,
        blocked: true,
        revocable: resultsItem(patient),
      );
    }
  }

  final resources = category(ReleaseKind.resources, () {
    final bundle = ref.watch(staffTherapyBundleProvider(
      StaffTherapyContext(role: releasesRole, patientId: patientId),
    ));
    return _map(bundle, (data) {
      final active = {
        for (final a in data.assigned)
          if (a.isActive) a.resourceId: a,
      };
      final revoked = {
        for (final a in data.assigned)
          if (!a.isActive) a.resourceId,
      };
      final listed = {for (final r in data.library) r.id};
      return [
        for (final resource in [
          ...data.library,
          // Liberado, mas fora da biblioteca (material desativado).
          for (final a in active.values)
            if (!listed.contains(a.resourceId)) a.resource,
        ])
          ReleaseItem(
            id: resource.id,
            title: resource.title,
            subtitle: [
              resource.type.label,
              if (!active.containsKey(resource.id) &&
                  revoked.contains(resource.id))
                'Revogado anteriormente',
            ].join(' · '),
            released: active.containsKey(resource.id),
            accessId: active[resource.id]?.id,
          ),
      ];
    });
  });

  final timeline = category(ReleaseKind.timeline, () {
    final history = ref.watch(patientHistoryProvider(
      InitialAssessmentContext(role: releasesRole, patientId: patientId),
    ));
    return _map(history, (data) {
      final entries = [...data.entries]..sort((a, b) {
          final byAge = (a.ageAtEvent ?? 999).compareTo(b.ageAtEvent ?? 999);
          return byAge != 0 ? byAge : a.title.compareTo(b.title);
        });
      return [
        for (final entry in entries)
          ReleaseItem(
            id: entry.id,
            title: entry.title,
            subtitle: switch (entry.ageAtEvent) {
              null => null,
              1 => '1 ano',
              final age => '$age anos',
            },
            released: entry.sharedWithPatient,
            entry: entry,
          ),
      ];
    });
  });

  final personality = category(ReleaseKind.personality, () {
    return _map(ref.watch(personalityAssessmentsProvider(patientId)), (all) {
      return [
        for (final a in all)
          ReleaseItem(
            id: a.id,
            title: 'Perfil de personalidade',
            subtitle: [
              a.instrumentDef.name,
              if (a.appliedOn != null) formatReleaseDate(a.appliedOn!),
            ].join(' · '),
            released: a.sharedWithPatient,
          ),
      ];
    });
  });

  final plan = entitlements.valueOrNull;
  final patient = ref.watch(patientDetailProvider(patientId)).valueOrNull;

  return ReleasesSummary(
    patientTrail: plan == null || patient == null
        ? null
        : buildPatientJourneySteps(
            null,
            entitlements: plan,
            resultsReleased: patient.resultsReleased,
          ),
    categories: [
      questionnaires,
      results,
      resources,
      category(ReleaseKind.films, () => const AsyncValue.data([])),
      timeline,
      personality,
    ],
    completedQuestionnaires: completed,
  );
});

/// Recarrega as fontes de um assunto ("Tentar de novo" e puxar para atualizar).
void refreshReleases(WidgetRef ref, String patientId, [ReleaseKind? only]) {
  bool wants(ReleaseKind kind) => only == null || only == kind;
  final plan = ref.read(currentClinicEntitlementsProvider);
  if (only == null || plan.hasError) {
    ref.invalidate(currentClinicEntitlementsProvider);
  }
  if (wants(ReleaseKind.questionnaires)) {
    ref.invalidate(questionnairesListProvider(
      QuestionnaireListContext(role: releasesRole, patientId: patientId),
    ));
    ref.invalidate(patientAssignmentIdsProvider(patientId));
    ref.invalidate(questionnairePatientStatusProvider(patientId));
  }
  if (wants(ReleaseKind.results)) {
    ref.invalidate(patientDetailProvider(patientId));
  }
  if (wants(ReleaseKind.resources)) {
    ref.invalidate(staffTherapyBundleProvider(
      StaffTherapyContext(role: releasesRole, patientId: patientId),
    ));
  }
  if (wants(ReleaseKind.timeline)) {
    ref.invalidate(patientHistoryProvider(
      InitialAssessmentContext(role: releasesRole, patientId: patientId),
    ));
  }
  if (wants(ReleaseKind.personality)) {
    ref.invalidate(personalityAssessmentsProvider(patientId));
  }
}
