import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_page_header.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../daily_monitors/providers/daily_monitors_providers.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';
import '../../profile/domain/profile_role.dart';
import '../providers/patient_check_ins_providers.dart';
import 'patient_check_in_routes.dart';
import '../domain/check_in_evolution.dart';
import '../domain/patient_check_in.dart';
import 'widgets/check_in_day_content.dart';
import 'widgets/check_in_evolution_widgets.dart';
import 'widgets/patient_check_in_widgets.dart';
import '../../../shared/widgets/brand_loading.dart';

class PatientCheckInDetailPage extends ConsumerWidget {
  const PatientCheckInDetailPage({
    super.key,
    required this.role,
    required this.checkInId,
    this.patientId,
  });

  final ProfileRole role;
  final String checkInId;
  final String? patientId;

  bool get _isPatient => role == ProfileRole.patient;
  bool get _readOnly => !_isPatient;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!_isPatient && patientId != null) {
      return _StaffDetail(
          role: role, patientId: patientId!, checkInId: checkInId);
    }
    final checkInAsync = ref.watch(patientCheckInDetailProvider(checkInId));
    final patientIdAsync = ref.watch(myPatientIdProvider);

    final body = checkInAsync.when(
        loading: () => const BrandLoader(),
        error: (_, __) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Erro ao carregar check-in.'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () =>
                    ref.invalidate(patientCheckInDetailProvider(checkInId)),
                child: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
        data: (checkIn) {
          if (checkIn == null) {
            return const Center(child: Text('Check-in não encontrado.'));
          }

          final loc = MaterialLocalizations.of(context);
          final theme = Theme.of(context);

          return Column(
            children: [
              Expanded(
                child: MotionReveal(
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    children: [
                      AppPageHeader(
                        title: loc.formatFullDate(
                          checkIn.checkedInAt.toLocal(),
                        ),
                        subtitle: loc.formatTimeOfDay(
                          TimeOfDay.fromDateTime(
                            checkIn.checkedInAt.toLocal(),
                          ),
                        ),
                        icon: Icons.fact_check_outlined,
                        metadata: [
                          if (checkIn.isToday)
                            const Chip(label: Text('Check-in de hoje')),
                          if (_readOnly)
                            const Chip(label: Text('Somente leitura')),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      const AppSectionHeader(
                        title: 'Resumo do dia',
                        subtitle: 'Escalas preenchidas neste check-in.',
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      CheckInScoresSummary(checkIn: checkIn),
                      if (checkIn.moodEmotions.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        CheckInEmotionsCard(checkIn: checkIn),
                      ],
                      if (checkIn.effectiveModes.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        CheckInModesCard(checkIn: checkIn),
                      ],
                      if (checkIn.notes != null &&
                          checkIn.notes!.trim().isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xl),
                        AppInfoCard(
                          title: 'Observações',
                          body: checkIn.notes!,
                          icon: Icons.notes_outlined,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_isPatient && checkIn.isEditableToday) ...[
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: FilledButton.icon(
                    onPressed: () async {
                      await context.push(
                        PatientCheckInRoutes.patientEdit(checkInId),
                      );
                      ref.invalidate(patientCheckInDetailProvider(checkInId));
                    },
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Editar check-in de hoje'),
                  ),
                ),
              ],
              if (_readOnly)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Text(
                    'Visualização somente leitura para a equipe.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          );
        },
    );

    if (_isPatient) {
      return patientIdAsync.when(
        loading: () => const PatientHeaderState(
          title: 'Check-ins',
          wide: AppCanopyScaffold(body: Center(child: BrandLoader())),
          body: Center(child: BrandLoader()),
        ),
        error: (_, __) => const PatientHeaderState(
          title: 'Check-ins',
          wide: AppScaffold(
            title: 'Check-ins',
            accent: AppColors.turquoise,
            body: Center(child: Text('Erro ao identificar paciente.')),
          ),
          body: Center(child: Text('Erro ao identificar paciente.')),
        ),
        data: (myPatientId) => AppCanopyScaffold(
          body: AppHeaderScroll(
            header: PatientContextHeader(
              patientId: myPatientId,
              pageTitle: 'Check-ins',
              role: ProfileRole.patient,
            ),
            body: body,
          ),
        ),
      );
    }
    return AppScaffold(
      title: 'Check-in',
      accent: AppColors.turquoise,
      body: body,
    );
  }
}

/// Página do dia na visão da psicóloga: cabeçalho com o nome do paciente,
/// anterior/seguinte e o dia com as médias do período.
class _StaffDetail extends ConsumerWidget {
  const _StaffDetail({
    required this.role,
    required this.patientId,
    required this.checkInId,
  });

  final ProfileRole role;
  final String patientId;
  final String checkInId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final checkInAsync = ref.watch(patientCheckInDetailProvider(checkInId));
    final ctx = StaffCheckInsContext(role: role, patientId: patientId);
    final all = ref.watch(staffPatientCheckInsProvider(ctx)).valueOrNull ??
        const [];
    final checkIn = checkInAsync.valueOrNull;
    final title = checkIn == null
        ? 'Check-in'
        : 'Check-in · ${shortDayLabel(checkIn.checkedInAt)}';

    final body = checkInAsync.when(
      loading: () => const BrandLoader(),
      error: (_, __) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Erro ao carregar check-in.'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () =>
                  ref.invalidate(patientCheckInDetailProvider(checkInId)),
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
      data: (c) {
        if (c == null) {
          return const Center(child: Text('Check-in não encontrado.'));
        }
        final n = neighborsOf(all, c.id);
        void go(PatientCheckIn? target) {
          if (target == null) return;
          context.pushReplacement(PatientCheckInRoutes.staffDetail(
              role: role, patientId: patientId, checkInId: target.id));
        }

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: MotionReveal(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  Row(
                    children: [
                      CheckInNeighborButton(
                        checkIn: n.previous,
                        next: false,
                        onTap: () => go(n.previous),
                      ),
                      const Spacer(),
                      CheckInNeighborButton(
                        checkIn: n.next,
                        next: true,
                        onTap: () => go(n.next),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  CheckInDayContent(checkIn: c, all: all, footnote: true),
                ],
              ),
            ),
          ),
        );
      },
    );

    return AppCanopyScaffold(
      body: AppHeaderScroll(
        header: PatientContextHeader(
          patientId: patientId,
          pageTitle: title,
          role: role,
        ),
        body: body,
      ),
    );
  }
}
