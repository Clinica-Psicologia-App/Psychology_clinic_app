import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/app_motion.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/brand_loading.dart';
import '../domain/journey_step.dart' show JourneyStep, buildPatientJourneySteps;
import '../domain/journey_step_availability.dart';
import '../domain/journey_step_id.dart';
import '../providers/patient_journey_providers.dart';

/// Etapa que ainda não abre: mostra o que falta, com o mesmo motivo que a
/// trilha já calcula, e o caminho de volta.
class JourneyPlaceholderPage extends ConsumerWidget {
  const JourneyPlaceholderPage({super.key, required this.title, this.stepId});

  factory JourneyPlaceholderPage.forStep(JourneyStepId step) =>
      JourneyPlaceholderPage(
        title: _find(buildPatientJourneySteps(null), step)?.title ?? 'Módulo',
        stepId: step,
      );

  final String title;

  /// Nulo quando o endereço não é de nenhuma etapa.
  final JourneyStepId? stepId;

  static JourneyStep? _find(List<JourneyStep> steps, JourneyStepId? id) {
    for (final step in steps) {
      if (step.id == id) return step;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // Os passos com o progresso do paciente: é neles que está o motivo.
    final live = stepId == null ? null : ref.watch(patientJourneyStepsProvider);
    final step = _find(live?.valueOrNull ?? const [], stepId);
    final subtitle =
        (step ?? _find(buildPatientJourneySteps(null), stepId))?.subtitle;
    final blocked = step?.availability == JourneyStepAvailability.blocked;
    final reason = blocked ? step?.progressHint : null;

    return AppScaffold(
      title: title,
      accent: AppColors.turquoise,
      body: live != null && live.isLoading && step == null
          ? const Center(child: BrandLoader())
          : Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
                child: MotionReveal(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        step == null || blocked
                            ? Icons.lock_outline_rounded
                            : step.icon,
                        size: 64,
                        color: theme.colorScheme.primary,
                        semanticLabel: blocked
                            ? JourneyStepAvailability.blocked.label
                            : null,
                      ),
                      if (reason != null) ...[
                        const SizedBox(height: 24),
                        Text(
                          reason,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium,
                        ),
                      ],
                      if (subtitle != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          subtitle,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 32),
                      FilledButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        child: const Text('Voltar à trilha'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
