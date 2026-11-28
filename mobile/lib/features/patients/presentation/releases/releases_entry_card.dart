import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import 'releases_page.dart' show releaseName;
import 'releases_summary.dart';
import 'releases_widgets.dart';

/// Entrada de "Liberações" na ficha do paciente.
class ReleasesEntryCard extends ConsumerWidget {
  const ReleasesEntryCard({
    super.key,
    required this.patientId,
    required this.fullName,
    required this.onTap,
  });

  final String patientId;
  final String fullName;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final summary = ref.watch(patientReleasesProvider(patientId));
    final count =
        summary.complete ? '${summary.released} de ${summary.total}' : null;
    final surface = theme.colorScheme.surface;

    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: AppRadius.xlAll,
          gradient: LinearGradient(
            colors: [
              Color.alphaBlend(AppColors.blue.withValues(alpha: 0.08), surface),
              Color.alphaBlend(
                  AppColors.purple.withValues(alpha: 0.14), surface),
            ],
          ),
        ),
        child: InkWell(
          borderRadius: AppRadius.xlAll,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: const LinearGradient(
                      colors: [AppColors.blue, AppColors.purple],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child:
                      const Icon(Icons.lock_open_outlined, color: Colors.white),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Liberações',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        'O que ${releaseName(fullName)} já vê no app '
                        '(sem filmes)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      ReleaseMiniRings(summary: summary, size: 26),
                    ],
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  ReleaseStateChip(state: summary.state, label: count),
                ],
                Icon(Icons.chevron_right_rounded,
                    color: theme.colorScheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
