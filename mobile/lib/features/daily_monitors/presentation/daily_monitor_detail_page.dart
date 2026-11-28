import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';
import '../../profile/domain/profile_role.dart';
import '../providers/daily_monitors_providers.dart';
import 'daily_monitor_routes.dart';
import 'widgets/daily_monitor_widgets.dart';
import '../../../shared/widgets/brand_loading.dart';

class DailyMonitorDetailPage extends ConsumerWidget {
  const DailyMonitorDetailPage({
    super.key,
    required this.role,
    required this.monitorId,
    this.patientId,
    this.readOnly = false,
  });

  final ProfileRole role;
  final String monitorId;
  final String? patientId;
  final bool readOnly;

  bool get _isPatient => role == ProfileRole.patient;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monitorAsync = ref.watch(dailyMonitorDetailProvider(monitorId));
    final patientIdAsync = ref.watch(myPatientIdProvider);

    final body = monitorAsync.when(
      loading: () => const BrandLoader(),
      error: (_, __) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Erro ao carregar registro.'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () =>
                  ref.invalidate(dailyMonitorDetailProvider(monitorId)),
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
      data: (monitor) {
        if (monitor == null) {
          return const Center(child: Text('Registro não encontrado.'));
        }

        return Column(
          children: [
            Expanded(
              child: MotionReveal(
                child: DailyMonitorDetailBody(
                  monitor: monitor,
                  readOnly: readOnly || !_isPatient,
                ),
              ),
            ),
            if (_isPatient && monitor.isEditableToday) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: FilledButton.icon(
                  onPressed: () => context.push(
                    DailyMonitorRoutes.patientEdit(monitorId),
                  ),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Editar registro de hoje'),
                ),
              ),
            ],
          ],
        );
      },
    );

    return patientIdAsync.when(
      loading: () => const PatientHeaderState(
        title: 'Monitor diário',
        wide: AppCanopyScaffold(body: Center(child: BrandLoader())),
        body: Center(child: BrandLoader()),
      ),
      error: (_, __) => const PatientHeaderState(
        title: 'Monitor diário',
        wide: AppScaffold(
          title: 'Monitor Diário',
          accent: AppColors.cyan,
          body: Center(child: Text('Erro ao identificar paciente.')),
        ),
        body: Center(child: Text('Erro ao identificar paciente.')),
      ),
      data: (patientId) => AppCanopyScaffold(
        body: AppHeaderScroll(
          header: PatientContextHeader(
            patientId: patientId,
            pageTitle: 'Monitor diário',
            role: ProfileRole.patient,
          ),
          body: body,
        ),
      ),
    );
  }
}
