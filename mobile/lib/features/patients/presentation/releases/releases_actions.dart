import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/errors/error_mapper.dart';
import '../../../../core/session/session_scope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../personality_assessment/providers/personality_assessment_providers.dart';
import '../../../questionnaires/providers/questionnaires_providers.dart';
import '../../../therapy_resources/providers/therapy_resources_providers.dart';
import '../../../demo/demo_mode.dart';
import '../../providers/patients_providers.dart';
import 'releases_summary.dart';
import 'releases_widgets.dart';

/// Resultado de uma liberação ou revogação, para mostrar onde ela foi pedida.
class ReleaseNotice {
  const ReleaseNotice(this.message, {this.failed = false});

  final String message;
  final bool failed;
}

/// Pede a confirmação e executa pelo mesmo método que a tela do assunto usa.
/// Nulo = a pessoa desistiu.
Future<ReleaseNotice?> confirmAndApply(
  BuildContext context, {
  required String patientId,
  required ReleaseKind kind,
  required ReleaseItem item,
  VoidCallback? onConfirmed,
}) async {
  assert(kind != ReleaseKind.films && kind != ReleaseKind.timeline);
  final release = !item.released;
  // A folha de onde veio o toque pode fechar enquanto a gravação acontece.
  final container = ProviderScope.containerOf(context, listen: false);
  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => ReleaseConfirmSheet(
      kind: kind,
      item: item,
      release: release,
    ),
  );
  if (confirmed != true || isAccountOver(container)) return null;
  onConfirmed?.call();

  try {
    await _apply(container, patientId, kind, item, release);
  } catch (e) {
    // A conta saiu durante a gravação: nada a mostrar a quem entrou.
    if (isAccountOver(container)) return null;
    return ReleaseNotice(
      e is AppException
          ? userMessageFor(e)
          : 'Ocorreu um erro. Tente novamente.',
      failed: true,
    );
  }
  if (isAccountOver(container)) return null;
  if (!release) return const ReleaseNotice('Liberação revogada.');
  return ReleaseNotice(
    kind == ReleaseKind.results
        ? 'Resultados liberados para o paciente.'
        : 'Liberado para o paciente.',
  );
}

Future<void> _apply(
  ProviderContainer container,
  String patientId,
  ReleaseKind kind,
  ReleaseItem item,
  bool release,
) async {
  if (blockInDemoContainer(container)) throw DemoReadOnly();
  switch (kind) {
    case ReleaseKind.questionnaires:
      await container.read(assignQuestionnaireProvider.notifier).setReleased(
            patientId: patientId,
            questionnaireId: item.id,
            released: release,
          );
      // Este notificador guarda o erro no estado em vez de lançar.
      final state = container.read(assignQuestionnaireProvider);
      if (state.hasError) throw state.error!;
    case ReleaseKind.results:
      await container
          .read(releaseResultsProvider.notifier)
          .submit(patientId: patientId, released: release);
    case ReleaseKind.resources:
      if (release) {
        await container
            .read(assignResourceProvider(AssignResourceArgs(
              role: releasesRole,
              patientId: patientId,
              resourceId: item.id,
            )).notifier)
            .assign();
      } else {
        await container
            .read(therapyResourcesRepositoryProvider)
            .revokeAccess(item.accessId!);
        container.invalidate(patientResourceAccessProvider(patientId));
        container.invalidate(staffTherapyBundleProvider(
          StaffTherapyContext(role: releasesRole, patientId: patientId),
        ));
      }
    case ReleaseKind.personality:
      await container
          .read(personalityAssessmentRepositoryProvider)
          .setShared(id: item.id, shared: release);
      container.invalidate(personalityAssessmentsProvider(patientId));
      container.invalidate(personalityAssessmentByIdProvider(item.id));
    case ReleaseKind.films || ReleaseKind.timeline:
      throw StateError('Sem liberação por aqui: ${kind.name}');
  }
}

/// A mesma folha para os quatro tipos: o item, o que muda para o paciente e,
/// nos resultados, a caixa que acende o botão.
class ReleaseConfirmSheet extends StatefulWidget {
  const ReleaseConfirmSheet({
    super.key,
    required this.kind,
    required this.item,
    required this.release,
  });

  final ReleaseKind kind;
  final ReleaseItem item;
  final bool release;

  @override
  State<ReleaseConfirmSheet> createState() => _ReleaseConfirmSheetState();
}

class _ReleaseConfirmSheetState extends State<ReleaseConfirmSheet> {
  bool _checked = false;

  ({String title, String body}) get _texts {
    final name = widget.item.title;
    if (!widget.release) {
      return (
        title: 'Revogar liberação?',
        body: switch (widget.kind) {
          ReleaseKind.results =>
            'O paciente deixa de ver os resultados dos questionários e o '
                'mapa mental.',
          ReleaseKind.resources =>
            'O paciente não verá mais este recurso até uma nova liberação.',
          ReleaseKind.personality =>
            'O paciente deixa de ver o perfil de personalidade.',
          _ => 'O paciente deixa de ver este questionário até uma nova '
              'liberação.',
        },
      );
    }
    return switch (widget.kind) {
      ReleaseKind.results => (
          title: 'Liberar resultados?',
          body: 'O paciente passa a ver os resultados dos questionários e o '
              'mapa mental.',
        ),
      ReleaseKind.resources => (
          title: 'Liberar recurso',
          body: 'O paciente passa a ver “$name” em “Meus recursos”.',
        ),
      ReleaseKind.personality => (
          title: 'Compartilhar perfil com o paciente',
          body: 'O paciente passa a ver o perfil (só as faixas).',
        ),
      _ => (
          title: 'Liberar “$name”?',
          body: 'O paciente passa a ver este questionário e pode responder.',
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final texts = _texts;
    final needsCheck = widget.release && widget.kind == ReleaseKind.results;
    final ready = !needsCheck || _checked;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              texts.title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.5),
              borderRadius: AppRadius.mdAll,
            ),
            child: Row(
              children: [
                ReleaseIconTile(kind: widget.kind),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.item.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(widget.kind.title, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            texts.body,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          if (needsCheck) ...[
            const SizedBox(height: AppSpacing.sm),
            CheckboxListTile(
              value: _checked,
              onChanged: (v) => setState(() => _checked = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Confirmo que revisei as ativações do perfil esquemático '
                'deste paciente.',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancelar'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    backgroundColor: widget.release ? null : AppColors.error,
                    foregroundColor: widget.release ? null : Colors.white,
                  ),
                  onPressed:
                      ready ? () => Navigator.of(context).pop(true) : null,
                  child: Text(
                    widget.release
                        ? 'Confirmar liberação'
                        : 'Revogar liberação',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
