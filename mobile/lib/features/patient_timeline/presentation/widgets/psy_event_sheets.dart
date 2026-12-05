// Folhas da linha do tempo da psicóloga: ver, registrar e editar por cima da
// linha. Mesmos dados e rótulos da tela de detalhe e do formulário.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../genogram/presentation/genogram_routes.dart';
import '../../../genogram/providers/genogram_providers.dart';
import '../../../profile/domain/profile_role.dart';
import '../../../timeline_line/presentation/timeline_look.dart';
import '../../../timeline_line/presentation/timeline_sheet.dart';
import '../../domain/patient_timeline_event.dart';
import '../../domain/psychologist_option_labels.dart';
import '../../providers/patient_timeline_providers.dart';
import '../patient_timeline_event_form_page.dart';

/// Registra ([eventId] nulo) ou edita. Devolve o acontecimento salvo.
Future<PatientTimelineEvent?> showPsyEventForm(
  BuildContext context, {
  required ProfileRole role,
  String? patientId,
  String? eventId,
  String? initialStage,
}) {
  if (eventId != null) {
    // Editar parte do que está gravado agora, como na tela de edição.
    ProviderScope.containerOf(context, listen: false)
        .invalidate(patientTimelineEventDetailProvider(eventId));
  }
  return showTimelineSheet<PatientTimelineEvent>(
    context,
    (_) => PatientTimelineEventForm(
      role: role,
      patientId: patientId,
      eventId: eventId,
      initialStage: initialStage,
      inSheet: true,
    ),
  );
}

/// O que a pessoa pediu na folha de ver.
sealed class PsyViewAction {
  const PsyViewAction();
}

class PsyViewEdit extends PsyViewAction {
  const PsyViewEdit();
}

class PsyViewOpen extends PsyViewAction {
  const PsyViewOpen(this.location);
  final String location;
}

Future<PsyViewAction?> showPsyEventView(
  BuildContext context, {
  required PatientTimelineEvent event,
  required String when,
  required ProfileRole role,
  String? patientId,
}) {
  return showTimelineSheet<PsyViewAction>(
    context,
    (_) => _EventView(
        event: event, when: when, role: role, patientId: patientId),
  );
}

bool _has(String? value) => value != null && value.trim().isNotEmpty;

String _labels(List<String> keys, Map<String, String> labels, [String? other]) {
  final values = [
    for (final key in keys)
      key == 'other' && _has(other) ? other!.trim() : labels[key] ?? key,
  ];
  return values.join(' · ');
}

class _EventView extends StatelessWidget {
  const _EventView({
    required this.event,
    required this.when,
    required this.role,
    required this.patientId,
  });

  final PatientTimelineEvent event;
  final String when;
  final ProfileRole role;
  final String? patientId;

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    final need = _labels(event.emotionalNeedKeys, kEmotionalNeedLabels,
        event.emotionalNeedOther);
    final coping = _labels(
        event.copingKeys, psychologistCopingLabels, event.copingOther);
    final fields = <(String, String?)>[
      ('Descrição do evento', event.description),
      ('Observações', event.category),
      ('Etapa da vida', event.periodLabel),
      (
        'Intensidade sentida',
        event.emotionalImpact == null ? null : '${event.emotionalImpact}/10'
      ),
      ('Necessidade em jogo', need.isEmpty ? event.emotionalNeedOther : need),
      ('Emoções', event.emotionsFelt),
      ('Sobre si', event.selfMeaning),
      ('Sobre os outros', event.othersMeaning),
      ('Sobre o mundo', event.worldMeaning),
      ('Como lidou com isso', coping.isEmpty ? event.copingOther : coping),
      (
        'Influência hoje',
        event.presentInfluence == null ? null : '${event.presentInfluence}/10'
      ),
      ('Áreas afetadas', _labels(event.presentAreaKeys, kPresentAreaLabels)),
      ('Como reage hoje', event.presentReaction),
    ];
    return TimelineSheetFrame(
      title: event.title,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(when,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.accent)),
          if (event.isSensitive)
            Semantics(
              container: true,
              child: Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.panel,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.lock_outline, size: 20, color: p.accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Evento marcado como sensível',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: p.ink)),
                          Text(
                              'Este conteúdo deve ser acessado com atenção ao contexto clínico.',
                              style: TextStyle(
                                  fontSize: 13, height: 1.4, color: p.ink2)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          for (final (label, value) in fields)
            if (_has(value))
              TimelineReadField(label: label, value: value!.trim()),
          for (final personId in event.relatedPersonIds)
            _PersonLink(role: role, patientId: patientId, personId: personId),
          const SizedBox(height: AppSpacing.xs),
        ],
      ),
      footer: FilledButton.icon(
        onPressed: () => Navigator.of(context).pop(const PsyViewEdit()),
        icon: const Icon(Icons.edit_outlined),
        label: const Text('Editar evento'),
      ),
    );
  }
}

/// Atalho para a pessoa do genograma vinculada a este evento.
class _PersonLink extends ConsumerWidget {
  const _PersonLink({
    required this.role,
    required this.patientId,
    required this.personId,
  });

  final ProfileRole role;
  final String? patientId;
  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(genogramPersonDetailProvider(personId)).valueOrNull;
    if (person == null) return const SizedBox.shrink();
    final location = role == ProfileRole.patient
        ? GenogramRoutes.patientPersonDetail(person.id)
        // Rota standalone: reentrar no shell duplicaria a página na pilha.
        : GenogramRoutes.personDetailFor(
            patientId ?? person.patientId, person.id);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: OutlinedButton.icon(
        onPressed: () => Navigator.of(context).pop(PsyViewOpen(location)),
        icon: const Icon(Icons.account_tree_outlined),
        label: Text('Ver no genograma: ${person.displayName}'),
      ),
    );
  }
}
