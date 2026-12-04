// Síntese clínica do mapa mental: o que ficava abaixo do mapa e é só da
// psicóloga (síntese do caso, aviso e situação da revisão), com os mesmos
// widgets e textos.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/error_mapper.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/async_state_body.dart';
import '../../auth/providers/auth_providers.dart';
import '../../profile/domain/profile_role.dart';
import '../providers/mental_map_providers.dart';
import 'widgets/mental_map_widgets.dart';

/// Recusa das páginas da equipe: sem pedir nenhum dado.
class MentalMapRefusedPage extends StatelessWidget {
  const MentalMapRefusedPage({
    super.key,
    required this.title,
    required this.loading,
    this.message,
    this.onRetry,
  });

  /// Texto da recusa (por padrão, o de falta de permissão).
  final String? message;

  /// Só quando tentar outra vez faz sentido (recusa numa atualização).
  final VoidCallback? onRetry;

  final String title;

  /// Ainda sem saber quem está logado.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return AppFormScaffold(
      title: title,
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      message ??
                          userMessageForCode(AppExceptionCodes.forbidden),
                      textAlign: TextAlign.center,
                    ),
                    if (onRetry != null) ...[
                      const SizedBox(height: AppSpacing.xl),
                      FilledButton(
                        onPressed: onRetry,
                        child: const Text('Tentar de novo'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}

class MentalMapClinicalSummaryPage extends ConsumerWidget {
  const MentalMapClinicalSummaryPage({
    super.key,
    required this.role,
    required this.patientId,
  });

  static const title = 'Síntese clínica';

  final ProfileRole role;
  final String patientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    // A rota é da psicóloga; o perfil logado também precisa ser. Sem isso o
    // dado nem é pedido.
    final allowed = role == ProfileRole.psychologist &&
        auth.valueOrNull?.role == ProfileRole.psychologist;
    if (!allowed) {
      return MentalMapRefusedPage(title: title, loading: auth.isLoading);
    }

    final ctx = StaffMentalMapContext(role: role, patientId: patientId);
    return AppFormScaffold(
      title: title,
      body: AsyncStateBody(
        asyncValue: ref.watch(staffMentalMapProvider(ctx)),
        onRetry: () => ref.invalidate(staffMentalMapProvider(ctx)),
        dataBuilder: (data) => ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            const MentalMapDisclaimerBanner(),
            const SizedBox(height: AppSpacing.md),
            MentalMapValidationBanner(summary: data.validationSummary),
            const SizedBox(height: AppSpacing.md),
            MentalMapCaseSummaryCard(summary: data.caseSummary),
          ],
        ),
      ),
    );
  }
}
