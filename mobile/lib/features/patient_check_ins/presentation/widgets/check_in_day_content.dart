import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/app_page_header.dart';
import '../../domain/check_in_evolution.dart';
import '../../domain/patient_check_in.dart';
import 'patient_check_in_widgets.dart';

/// Conteúdo de um dia na visão da psicóloga: data, resumo das escalas com a
/// média dos 30 dias até aquele dia, emoções, modos e observações. É o mesmo
/// bloco da página do dia e do painel do web.
class CheckInDayContent extends StatelessWidget {
  const CheckInDayContent({
    super.key,
    required this.checkIn,
    required this.all,
    this.footnote = false,
  });

  final PatientCheckIn checkIn;

  /// Todos os check-ins do paciente (para a média do período).
  final List<PatientCheckIn> all;

  /// "Visualização somente leitura para a equipe." no fim.
  final bool footnote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    final at = checkIn.checkedInAt.toLocal();
    final day = dayOf(at);
    final from = DateTime(day.year, day.month, day.day - 29);
    final averages = {
      for (final s in CheckInScale.values) s: scaleAverage(all, s, from, day),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppPageHeader(
          title: loc.formatFullDate(at),
          subtitle: loc.formatTimeOfDay(TimeOfDay.fromDateTime(at),
              alwaysUse24HourFormat: true),
          icon: Icons.fact_check_outlined,
          metadata: const [Chip(label: Text('Somente leitura'))],
        ),
        const SizedBox(height: AppSpacing.lg),
        const AppSectionHeader(
          title: 'Resumo do dia',
          subtitle: 'Escalas preenchidas neste check-in.',
        ),
        const SizedBox(height: AppSpacing.sm),
        CheckInScoresSummary(
          checkIn: checkIn,
          averages: averages,
          averageLabel: 'média 30 dias',
        ),
        Row(
          children: [
            Container(
              width: 3,
              height: 14,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 6),
            Text('média do período',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
        if (checkIn.moodEmotions.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          CheckInEmotionsCard(checkIn: checkIn),
        ],
        if (checkIn.effectiveModes.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          CheckInModesCard(checkIn: checkIn),
        ],
        if (checkIn.notes != null && checkIn.notes!.trim().isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          AppInfoCard(
            title: 'Observações',
            body: checkIn.notes!,
            icon: Icons.notes_outlined,
          ),
        ],
        if (footnote)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.lg),
            child: Text(
              'Visualização somente leitura para a equipe.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}
