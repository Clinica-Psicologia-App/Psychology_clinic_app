import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/app_motion.dart';
import '../../../../shared/widgets/async_state_body.dart';
import '../../../../shared/widgets/clay_card.dart';
import '../../../../shared/widgets/loading_skeleton.dart';
import '../../../profile/domain/profile_role.dart';
import '../../../profile/presentation/widgets/user_avatar.dart';
import '../../domain/patient_data_completion.dart';
import '../../providers/patients_providers.dart';
import '../patient_highlights.dart';
import '../patient_routes.dart';
import 'patient_list_tile.dart';

/// "Meus pacientes" no início da psicóloga (celular): até três em destaque,
/// com o anel da lista, e "Ver todos".
class HomePatientsSection extends ConsumerWidget {
  const HomePatientsSection({super.key, required this.summary});

  /// Ex.: "5 pacientes · 1 convite".
  final String summary;

  static const _role = ProfileRole.psychologist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final patients = ref.watch(patientsListProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Meus pacientes',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  Text(
                    summary,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: AppColors.cyan,
              ),
              onPressed: () => context.go(PatientRoutes.list(_role)),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Ver todos'),
                  Icon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        patients.when(
          loading: () => const Column(
            children: [
              LoadingSkeleton.card(),
              SizedBox(height: AppSpacing.sm),
              LoadingSkeleton.card(),
              SizedBox(height: AppSpacing.sm),
              LoadingSkeleton.card(),
            ],
          ),
          error: (_, __) => ErrorStatePanel(
            message: 'Não conseguimos carregar. Pode tentar de novo?',
            onRetry: () => ref.read(patientsListProvider.notifier).refresh(),
          ),
          data: (list) {
            final alerts =
                ref.watch(psychologistAlertsProvider).valueOrNull ?? const [];
            final completion =
                ref.watch(patientsDataCompletionProvider).valueOrNull ??
                    const <String, PatientDataCompletion>{};
            final highlights = highlightedPatients(
              patients: list,
              checkinMissingDays: checkinMissingDaysFrom(alerts),
              checkinHours: checkinHoursFrom(alerts),
              pendingReleaseIds: ref
                      .watch(patientsPendingResultsReleaseProvider)
                      .valueOrNull ??
                  const {},
              completion: completion,
            );
            if (highlights.isEmpty) return const _Empty();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, highlight) in highlights.indexed)
                  MotionReveal(
                    key: ValueKey('destaque-${highlight.patient.id}'),
                    delay: Duration(milliseconds: 120 + 55 * index),
                    child: _HighlightCard(
                      highlight: highlight,
                      completion: completion[highlight.patient.id],
                      onTap: () => context.push(
                        PatientRoutes.detail(_role, highlight.patient.id),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Estado vazio: o da lista de pacientes, apontando o botão do início.
class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClayCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Text(
              'Nenhum paciente',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Nenhum paciente encontrado.\n'
              'Toque em Novo paciente para cadastrar o primeiro.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HighlightCard extends StatelessWidget {
  const _HighlightCard({
    required this.highlight,
    required this.completion,
    required this.onTap,
  });

  final PatientHighlight highlight;
  final PatientDataCompletion? completion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final patient = highlight.patient;
    final attention = highlight.attention;
    final accent =
        attention == null ? AppColors.success : attentionColor(attention.kind);

    return ClayCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgAll,
        side: attention == null
            ? BorderSide.none
            : BorderSide(color: accent.withValues(alpha: 0.4), width: 1.5),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Row(
            children: [
              _RingAvatar(highlight: highlight, completion: completion),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      patient.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      attention?.label ??
                          patientCheckInLabel(
                            patient,
                            // Recente = zero dias: "Check-in hoje".
                            highlight.checkedInRecently
                                ? 0
                                : highlight.checkinMissingDays,
                          ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  attention == null ? 'Em dia' : 'Atenção',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Avatar dentro do anel de preenchimento (o número "Adesão" da lista).
class _RingAvatar extends StatelessWidget {
  const _RingAvatar({required this.highlight, required this.completion});

  final PatientHighlight highlight;
  final PatientDataCompletion? completion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final patient = highlight.patient;
    final completion = this.completion;
    final color = completion == null ? null : completionColor(completion);
    final ring = SizedBox.square(
      dimension: 54,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: completion?.fraction ?? 0),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (_, value, __) => CircularProgressIndicator(
                value: value,
                strokeWidth: 3,
                strokeCap: StrokeCap.round,
                color: color,
                backgroundColor: theme.colorScheme.outline,
              ),
            ),
          ),
          UserAvatar.parts(
            fullName: patient.fullName,
            initials: patientInitials(patient.fullName),
            role: ProfileRole.patient,
            avatarType: patient.avatarType,
            photoUrl: patient.photoUrl,
            avatarConfig: patient.avatarConfig,
            size: 42,
          ),
          if (completion != null)
            Positioned(
              right: -4,
              bottom: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x330D1B3D),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  '${completion.percent}',
                  textScaler: TextScaler.noScaling,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (completion == null) return ring;
    final label = completionPercentLabel(completion);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(label: label, excludeSemantics: true, child: ring),
    );
  }
}
