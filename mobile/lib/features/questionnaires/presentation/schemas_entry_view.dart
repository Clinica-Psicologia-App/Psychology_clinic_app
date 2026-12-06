import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/async_state_body.dart';
import '../../../shared/widgets/brand_loading.dart';
import '../../../shared/widgets/visibility_badge.dart';
import '../../clinical_dashboard/domain/clinical_dashboard_data.dart';
import '../../clinical_dashboard/providers/clinical_dashboard_providers.dart';
import '../../patients/presentation/releases/releases_actions.dart';
import '../../patients/presentation/releases/releases_summary.dart';
import '../../patients/providers/patients_providers.dart';
import '../../profile/domain/profile_role.dart';
import '../domain/questionnaire.dart';
import '../domain/questionnaire_patient_status.dart';
import '../providers/questionnaires_providers.dart';
import 'questionnaire_route_helpers.dart';
import 'questionnaire_routes.dart';
import 'widgets/schemas_widgets.dart';

/// Entrada única de Esquemas (psicóloga): o que já foi respondido, o que está
/// em andamento, o que falta enviar e o resultado, tudo numa tela só.
class SchemasEntryView extends ConsumerWidget {
  const SchemasEntryView({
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
    final dashCtx =
        StaffClinicalDashboardContext(role: role, patientId: patientId);
    final dashAsync = ref.watch(staffClinicalDashboardProvider(dashCtx));
    final statusMap =
        ref.watch(questionnairePatientStatusProvider(patientId)).valueOrNull ??
            const <String, QuestionnairePatientStatus>{};
    final released =
        ref.watch(patientAssignmentIdsProvider(patientId)).valueOrNull ??
            const <String>{};
    final resultsReleased = ref
            .watch(patientDetailProvider(patientId))
            .valueOrNull
            ?.resultsReleasedAt !=
        null;

    return AsyncStateBody<List<Questionnaire>>(
      asyncValue: listAsync,
      onRetry: () => ref.invalidate(questionnairesListProvider(listCtx)),
      emptyMessage: 'Nenhum instrumento habilitado para você.',
      emptyIcon: Icons.assignment_outlined,
      dataBuilder: (all) {
        final items = all.where((q) => !q.isAttachmentStyles).toList();
        final data = dashAsync.valueOrNull;
        final activated = data?.activatedSchemas ?? const [];
        final total = data?.consolidatedSchemas.length ?? 0;

        final answered = items
            .where(
                (q) => statusMap[q.id] == QuestionnairePatientStatus.completed)
            .length;
        final inProgress = items
            .where((q) => statusMap[q.id] == QuestionnairePatientStatus.draft)
            .length;
        final toSend = items
            .where((q) => !released.contains(q.id) && statusMap[q.id] == null)
            .length;

        final steps = _Steps(
          answered: answered,
          inProgress: inProgress,
          toSend: toSend,
          activatedCount: activated.length,
          hasResult: data?.hasConsolidatedSchemas ?? false,
          resultsReleased: resultsReleased,
        );

        final activatedCard = _ActivatedCard(
          data: data,
          loading: dashAsync.isLoading && data == null,
          failed: dashAsync.hasError && data == null,
          total: total,
          onOpen: () => context.push(
            QuestionnaireRoutes.schemasResult(role: role, patientId: patientId),
          ),
          onActivationChanged: () =>
              ref.invalidate(staffClinicalDashboardProvider(dashCtx)),
        );

        final questionnairesCard = SchemaSectionCard(
          icon: Icons.assignment_outlined,
          title: 'Questionários',
          subtitle: 'O que a paciente respondeu e o que falta.',
          children: [
            for (final q in items)
              _QuestionnaireRow(
                role: role,
                patientId: patientId,
                questionnaire: q,
                status: statusMap[q.id],
                released: released.contains(q.id),
                completedAt: data?.history
                    .where((h) =>
                        h.questionnaireCode.trim().toUpperCase() ==
                            q.code.trim().toUpperCase() &&
                        h.completedAt != null)
                    .map((h) => h.completedAt!)
                    .fold<DateTime?>(
                        null, (a, b) => a == null || b.isAfter(a) ? b : a),
              ),
          ],
        );

        final seesCard = _PatientSeesCard(
          resultsReleased: resultsReleased,
          releasedCount: items.where((q) => released.contains(q.id)).length,
          onOpen: () => context.push(QuestionnaireRoutes.schemasRelease(
              role: role, patientId: patientId)),
        );

        final history = Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('schemas_history_link'),
            onPressed: () => context.push(
              QuestionnaireRoutes.schemasHistory(
                  role: role, patientId: patientId),
            ),
            icon: const Icon(Icons.history_rounded, size: 18),
            label: const Text('Aplicações anteriores'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          ),
        );

        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(questionnairesListProvider(listCtx));
            ref.invalidate(staffClinicalDashboardProvider(dashCtx));
            ref.invalidate(questionnairePatientStatusProvider(patientId));
            ref.invalidate(patientAssignmentIdsProvider(patientId));
          },
          child: LayoutBuilder(builder: (context, box) {
            final wide = box.maxWidth >= 900;
            const pad = EdgeInsets.fromLTRB(
                AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xxxl);
            const gap = SizedBox(height: 12);
            Widget reveal(int i, Widget child) =>
                MotionReveal(delay: staggerDelay(i), child: child);
            if (wide) {
              return ListView(padding: pad, children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        reveal(0, steps),
                        gap,
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(children: [
                                reveal(1, activatedCard),
                                gap,
                                reveal(3, seesCard),
                              ]),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(children: [
                                reveal(2, questionnairesCard),
                                history,
                              ]),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ]);
            }
            return ListView(padding: pad, children: [
              reveal(0, steps),
              gap,
              reveal(1, activatedCard),
              gap,
              reveal(2, questionnairesCard),
              gap,
              reveal(3, seesCard),
              history,
            ]);
          }),
        );
      },
    );
  }
}

// ── Resumo em 3 passos ──────────────────────────────────────────────────────
class _Steps extends StatelessWidget {
  const _Steps({
    required this.answered,
    required this.inProgress,
    required this.toSend,
    required this.activatedCount,
    required this.hasResult,
    required this.resultsReleased,
  });

  final int answered;
  final int inProgress;
  final int toSend;
  final int activatedCount;
  final bool hasResult;
  final bool resultsReleased;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget step(IconData icon, Color color, String title, String text) =>
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    shape: BoxShape.circle),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(height: 6),
              Text(title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(text,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant, height: 1.3)),
            ]),
          ),
        );

    final q = [
      if (answered > 0) '$answered respondido${answered > 1 ? 's' : ''}',
      if (inProgress > 0) '$inProgress em andamento',
      if (toSend > 0) '$toSend a enviar',
    ];
    return Container(
      key: const Key('schemas_steps'),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        step(Icons.assignment_outlined, AppColors.warning, 'Questionários',
            q.isEmpty ? 'Nenhum ainda' : q.join(' · ')),
        step(
            Icons.insights_rounded,
            AppColors.success,
            'Resultado',
            hasResult
                ? 'Pronto · $activatedCount esquema${activatedCount == 1 ? '' : 's'} ativado${activatedCount == 1 ? '' : 's'}'
                : 'Ainda sem resultado'),
        step(
            resultsReleased
                ? Icons.visibility_outlined
                : Icons.lock_outline_rounded,
            resultsReleased ? AppColors.success : AppColors.disabled,
            'Paciente',
            resultsReleased
                ? 'A paciente vê o resultado'
                : 'Ainda não vê o resultado'),
      ]),
    );
  }
}

// ── Esquemas ativados ───────────────────────────────────────────────────────
class _ActivatedCard extends StatelessWidget {
  const _ActivatedCard({
    required this.data,
    required this.loading,
    required this.failed,
    required this.total,
    required this.onOpen,
    required this.onActivationChanged,
  });

  final ClinicalDashboardData? data;
  final bool loading;
  final bool failed;
  final int total;
  final VoidCallback onOpen;
  final VoidCallback onActivationChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activated = [...(data?.activatedSchemas ?? const [])]
      ..sort((a, b) => b.score.compareTo(a.score));
    final has = data?.hasConsolidatedSchemas ?? false;
    return SchemaSectionCard(
      icon: Icons.schema_outlined,
      title: 'Esquemas ativados',
      subtitle: 'Do mais alto para o mais baixo.',
      trailing: has
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.purple.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text('${activated.length} de $total',
                  style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.purple, fontWeight: FontWeight.w800)),
            )
          : null,
      children: [
        if (loading)
          const Padding(
              padding: EdgeInsets.all(24), child: Center(child: BrandLoader()))
        else if (failed)
          const Text('Não foi possível carregar o resultado agora.')
        else if (!has)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Ainda não há resultado. Quando a paciente responder, os esquemas ativados aparecem aqui.',
              key: const Key('schemas_no_result'),
              style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant, height: 1.4),
            ),
          )
        else ...[
          if (activated.isEmpty)
            Text('Nenhum esquema ativado neste resultado.',
                style: theme.textTheme.bodyMedium)
          else
            for (final s in activated.take(6))
              SchemaResultTile(
                  schema: s, onActivationChanged: onActivationChanged),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('schemas_open_result'),
            onPressed: onOpen,
            icon: const Icon(Icons.insights_rounded, size: 18),
            label: const Text('Ver resultado completo'),
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          ),
        ],
      ],
    );
  }
}

// ── Um questionário ─────────────────────────────────────────────────────────
class _QuestionnaireRow extends StatelessWidget {
  const _QuestionnaireRow({
    required this.role,
    required this.patientId,
    required this.questionnaire,
    required this.status,
    required this.released,
    required this.completedAt,
  });

  final ProfileRole role;
  final String patientId;
  final Questionnaire questionnaire;
  final QuestionnairePatientStatus? status;
  final bool released;
  final DateTime? completedAt;

  void _answerNow(BuildContext context) => context.push(
        QuestionnaireRoutes.intro(role: role, patientId: patientId),
        extra: QuestionnaireIntroArgs(
            questionnaire: questionnaire, patientId: patientId),
      );

  Future<void> _toggleSend(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final notice = await confirmAndApply(
      context,
      patientId: patientId,
      kind: ReleaseKind.questionnaires,
      item: ReleaseItem(
        id: questionnaire.id,
        title: questionnaire.name,
        released: released,
      ),
    );
    if (notice != null && messenger.mounted) {
      messenger.showSnackBar(SnackBar(
        content: Text(notice.message),
        backgroundColor: notice.failed ? AppColors.error : null,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = status == QuestionnairePatientStatus.completed;
    final draft = status == QuestionnairePatientStatus.draft;

    final (chipText, chipColor, chipBg) = done
        ? (
            'Concluído',
            AppColors.onSuccessContainer,
            AppColors.successContainer
          )
        : draft
            ? ('Em andamento', const Color(0xFF9A5B00), const Color(0xFFFDF0CC))
            : released
                ? (
                    'Enviado',
                    theme.colorScheme.primary,
                    theme.colorScheme.primary.withValues(alpha: 0.12)
                  )
                : (
                    'Ainda não enviado',
                    theme.colorScheme.onSurfaceVariant,
                    theme.colorScheme.surfaceContainerHighest
                  );

    final buttons = <Widget>[
      if (done)
        OutlinedButton.icon(
          key: Key('schemas_result_${questionnaire.code}'),
          onPressed: () => context.push(
            QuestionnaireRoutes.schemasResult(role: role, patientId: patientId),
            extra: questionnaire.code,
          ),
          icon: const Icon(Icons.insights_rounded, size: 18),
          label: const Text('Ver resultado deste questionário'),
          style:
              OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        )
      else if (draft)
        OutlinedButton.icon(
          key: Key('schemas_continue_${questionnaire.code}'),
          onPressed: () => _answerNow(context),
          icon: const Icon(Icons.groups_2_outlined, size: 18),
          label: const Text('Continuar com a paciente agora'),
          style:
              OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        )
      else ...[
        if (!released)
          FilledButton.icon(
            key: Key('schemas_send_${questionnaire.code}'),
            onPressed: () => _toggleSend(context),
            icon: const Icon(Icons.send_outlined, size: 18),
            label: const Text('Enviar para a paciente responder'),
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          ),
        OutlinedButton.icon(
          key: Key('schemas_now_${questionnaire.code}'),
          onPressed: () => _answerNow(context),
          icon: const Icon(Icons.groups_2_outlined, size: 18),
          label: const Text('Responder com a paciente agora'),
          style:
              OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        ),
        if (released)
          TextButton(
            key: Key('schemas_unsend_${questionnaire.code}'),
            onPressed: () => _toggleSend(context),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: const Text('Cancelar o envio'),
          ),
      ],
    ];

    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(questionnaire.name,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w800, height: 1.3)),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                    color: chipBg, borderRadius: BorderRadius.circular(99)),
                child: Text(chipText,
                    style: theme.textTheme.labelMedium?.copyWith(
                        color: chipColor, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          if (done && completedAt != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Concluído em ${MaterialLocalizations.of(context).formatFullDate(completedAt!.toLocal())}',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            )
          else if (draft)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('A paciente começou e ainda não terminou.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ),
          const SizedBox(height: 8),
          for (final b in buttons) ...[b, const SizedBox(height: 6)],
        ],
      ),
    );
  }
}

// ── O que a paciente vê ─────────────────────────────────────────────────────
class _PatientSeesCard extends StatelessWidget {
  const _PatientSeesCard({
    required this.resultsReleased,
    required this.releasedCount,
    required this.onOpen,
  });

  final bool resultsReleased;
  final int releasedCount;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SchemaSectionCard(
      icon: Icons.remove_red_eye_outlined,
      title: 'O que a paciente vê',
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: VisibilityBadge(
            resultsReleased ? Visibilidade.pacienteVe : Visibilidade.soEquipe,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          [
            resultsReleased
                ? 'A paciente vê o resultado.'
                : 'Só você vê o resultado.',
            releasedCount == 0
                ? 'Nenhum questionário enviado para ela responder.'
                : 'A paciente vê $releasedCount questionário${releasedCount == 1 ? '' : 's'} para responder.',
          ].join(' '),
          style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          key: const Key('schemas_open_releases'),
          onPressed: onOpen,
          style:
              OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: const Text('Liberar para a paciente'),
        ),
      ],
    );
  }
}
