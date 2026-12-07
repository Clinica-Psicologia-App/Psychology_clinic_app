import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/async_state_body.dart';
import '../../../shared/widgets/visibility_badge.dart';
import '../../clinical_dashboard/providers/clinical_dashboard_providers.dart';
import '../../patients/presentation/releases/releases_actions.dart';
import '../../patients/presentation/releases/releases_sheets.dart';
import '../../patients/presentation/releases/releases_summary.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';
import '../../patients/providers/patients_providers.dart';
import '../../profile/domain/profile_role.dart';
import '../domain/questionnaire.dart';
import '../domain/questionnaire_patient_status.dart';
import '../providers/questionnaires_providers.dart';
import 'widgets/schemas_widgets.dart';

/// Liberação de Esquemas numa tela só, com duas liberações separadas:
/// 1) deixar a paciente RESPONDER (um interruptor por questionário) e
/// 2) deixar a paciente VER O RESULTADO (um interruptor por paciente).
/// As mesmas ações e confirmações das Liberações de sempre.
class SchemasReleasePage extends ConsumerWidget {
  const SchemasReleasePage({
    super.key,
    required this.role,
    required this.patientId,
  });

  final ProfileRole role;
  final String patientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listCtx = QuestionnaireListContext(role: role, patientId: patientId);
    final listAsync = ref.watch(questionnairesListProvider(listCtx));
    final released =
        ref.watch(patientAssignmentIdsProvider(patientId)).valueOrNull ??
            const <String>{};
    final statusMap =
        ref.watch(questionnairePatientStatusProvider(patientId)).valueOrNull ??
            const <String, QuestionnairePatientStatus>{};
    final patient = ref.watch(patientDetailProvider(patientId)).valueOrNull;
    final resultsReleased = patient?.resultsReleasedAt != null;
    final hasResult = ref
            .watch(staffClinicalDashboardProvider(StaffClinicalDashboardContext(
                role: role, patientId: patientId)))
            .valueOrNull
            ?.hasConsolidatedSchemas ??
        false;
    final name = patient?.fullName ?? 'a paciente';

    return AppCanopyScaffold(
      body: AppHeaderScroll(
        header: PatientContextHeader(
          patientId: patientId,
          pageTitle: 'Liberar para a paciente',
          role: role,
        ),
        body: AsyncStateBody<List<Questionnaire>>(
          asyncValue: listAsync,
          onRetry: () => ref.invalidate(questionnairesListProvider(listCtx)),
          emptyMessage: 'Nenhum instrumento habilitado para você.',
          emptyIcon: Icons.assignment_outlined,
          dataBuilder: (all) {
            final items = all.where((q) => !q.isAttachmentStyles).toList();
            final sent = items.where((q) => released.contains(q.id)).length;

            final intro = Text.rich(
              const TextSpan(children: [
                TextSpan(
                    text:
                        'São duas liberações diferentes. Uma deixa a paciente '),
                TextSpan(
                    text: 'responder',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                TextSpan(text: '; a outra deixa a paciente '),
                TextSpan(
                    text: 'ver o resultado',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                TextSpan(text: '.'),
              ]),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.45),
            );

            final respond = SchemaSectionCard(
              icon: Icons.edit_note_rounded,
              title: 'Liberar para responder',
              subtitle: 'A paciente vê o questionário no app e pode responder.',
              trailing: _Count('$sent de ${items.length}'),
              children: [
                for (final q in items)
                  _SwitchRow(
                    key: Key('release_q_${q.code}'),
                    title: q.name,
                    subtitle: switch (statusMap[q.id]) {
                      QuestionnairePatientStatus.completed => 'Concluído',
                      QuestionnairePatientStatus.draft => 'Em andamento',
                      null => released.contains(q.id)
                          ? 'Enviado, aguardando a paciente'
                          : 'Ainda não enviado',
                    },
                    value: released.contains(q.id),
                    onChanged: () => _toggleQuestionnaire(
                        context, q, released.contains(q.id)),
                  ),
                const _Tip(
                    'Prefere responder junto, na sessão? Use "Responder com a paciente agora" na tela de Esquemas.'),
              ],
            );

            final result = SchemaSectionCard(
              icon: Icons.insights_rounded,
              title: 'Liberar resultado para a paciente',
              subtitle: 'O perfil com os esquemas, em linguagem simples.',
              children: [
                _SwitchRow(
                  key: const Key('release_result'),
                  title: 'Resultado dos questionários',
                  subtitle: resultsReleased
                      ? 'Liberado'
                      : hasResult
                          ? 'Resultado pronto, aguardando liberação'
                          : 'Ainda sem resultado',
                  value: resultsReleased,
                  onChanged: () => _toggleResult(context, resultsReleased),
                ),
                const SizedBox(height: 4),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    VisibilityBadge(resultsReleased
                        ? Visibilidade.pacienteVe
                        : Visibilidade.soEquipe),
                    Text(
                      resultsReleased
                          ? 'A paciente vê o resultado no app dela.'
                          : 'Só você vê o resultado.',
                      key: const Key('release_result_text'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('release_preview'),
                  onPressed: () => showReleasePreview(context,
                      patientId: patientId, name: name),
                  icon: const Icon(Icons.visibility_outlined, size: 18),
                  label: const Text('Ver como a paciente vê'),
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                ),
                const _Tip('Você pode bloquear de novo quando quiser.'),
              ],
            );

            return LayoutBuilder(builder: (context, box) {
              final wide = box.maxWidth >= 900;
              const pad = EdgeInsets.fromLTRB(
                  AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xxxl);
              Widget reveal(int i, Widget c) =>
                  MotionReveal(delay: staggerDelay(i), child: c);
              if (wide) {
                return ListView(padding: pad, children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1200),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          intro,
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: reveal(0, respond)),
                              const SizedBox(width: 16),
                              Expanded(child: reveal(1, result)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ]);
              }
              return ListView(padding: pad, children: [
                intro,
                const SizedBox(height: 12),
                reveal(0, respond),
                const SizedBox(height: 12),
                reveal(1, result),
              ]);
            });
          },
        ),
      ),
    );
  }

  Future<void> _run(BuildContext context, Future<ReleaseNotice?> action) async {
    final messenger = ScaffoldMessenger.of(context);
    final notice = await action;
    if (notice != null && messenger.mounted) {
      messenger.showSnackBar(SnackBar(
        content: Text(notice.message),
        backgroundColor: notice.failed ? AppColors.error : null,
      ));
    }
  }

  Future<void> _toggleQuestionnaire(
          BuildContext context, Questionnaire q, bool released) =>
      _run(
        context,
        confirmAndApply(
          context,
          patientId: patientId,
          kind: ReleaseKind.questionnaires,
          item: ReleaseItem(id: q.id, title: q.name, released: released),
        ),
      );

  Future<void> _toggleResult(BuildContext context, bool released) => _run(
        context,
        confirmAndApply(
          context,
          patientId: patientId,
          kind: ReleaseKind.results,
          item: ReleaseItem(
              id: patientId,
              title: 'Resultado dos questionários',
              released: released),
        ),
      );
}

class _Count extends StatelessWidget {
  const _Count(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(text,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.primary)),
      );
}

/// Linha com interruptor. Enquanto a confirmação está aberta ou a gravação
/// acontece, o interruptor fica desligado para toque (com indicador): um toque
/// repetido não abre outra confirmação nem faz outra chamada.
class _SwitchRow extends StatefulWidget {
  const _SwitchRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final Future<void> Function() onChanged;

  @override
  State<_SwitchRow> createState() => _SwitchRowState();
}

class _SwitchRowState extends State<_SwitchRow> {
  bool _busy = false;

  Future<void> _go() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onChanged();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.title,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w800, height: 1.3)),
                Text(widget.subtitle,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(right: 8),
              child: SizedBox(
                key: Key('release_busy'),
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          // O interruptor só pede a mudança: quem muda é a confirmação.
          Switch(
            value: widget.value,
            onChanged: _busy ? null : (_) => _go(),
          ),
        ]),
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.lightbulb_outline_rounded,
                size: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      height: 1.4)),
            ),
          ],
        ),
      );
}
