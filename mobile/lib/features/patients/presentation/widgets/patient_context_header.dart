import 'package:flutter/material.dart';
import '../../../../shared/widgets/visibility_badge.dart';
import '../../domain/patient_situation.dart';
import '../../providers/patient_situation_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../features/profile/domain/profile_role.dart';
import '../../../../features/profile/presentation/widgets/user_avatar.dart';
import '../../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../domain/patient.dart';
import '../../domain/patient_data_completion.dart';
import '../../providers/patients_providers.dart';
import '../../../demo/demo_mode.dart';
import '../../../demo/demo_overlay.dart';
import 'patient_list_tile.dart' show completionPercentLabel;

/// Cabeçalho padronizado para todas as telas de um paciente. Carrega o
/// paciente via [patientId] e aproveita o cache do Riverpod — sem requisição
/// extra quando vindo da ficha.
///
/// No celular é o [AppHeader] de nível paciente; para encolher com a rolagem,
/// use-o dentro de `SliverAppHeader` ou `AppHeaderScroll`. Em telas largas é a
/// barra compacta.
///
/// Uso:
/// ```dart
/// PatientContextHeader(
///   patientId: patientId,
///   pageTitle: 'Linha do Tempo',
///   role: role,
/// )
/// ```
class PatientContextHeader extends ConsumerWidget implements AppHeaderSource {
  const PatientContextHeader({
    super.key,
    required this.patientId,
    required this.pageTitle,
    required this.role,
    this.actions,
    this.onBack,
  });

  /// Substitui o "voltar" padrão (ex.: para confirmar alterações não salvas).
  final VoidCallback? onBack;

  final String patientId;

  /// Nome da tela, no topo do cabeçalho.
  final String pageTitle;

  /// Papel de quem está logado (define a cor e o que aparece).
  final ProfileRole role;

  /// Ações da tela: as duas primeiras viram ícones, as demais vão ao menu.
  final List<PatientHeaderActionBtn>? actions;

  @override
  AppHeader resolve(BuildContext context, WidgetRef ref) {
    final patient = ref.watch(patientDetailProvider(patientId)).valueOrNull;
    // O mesmo número do anel "Adesão" da lista de pacientes, só para a
    // psicóloga (como na lista).
    final showRing =
        role == ProfileRole.psychologist && (patient?.isActive ?? false);
    final all =
        showRing ? ref.watch(patientsDataCompletionProvider).valueOrNull : null;
    final completion = all == null ? null : all[patientId];
    return AppHeader(
      level: AppHeaderLevel.patient,
      role: role,
      title: pageTitle,
      subtitle: patient?.fullName,
      onBack: onBack,
      actions: [
        for (final action in actions ?? const <PatientHeaderActionBtn>[])
          AppHeaderAction(
            label: action.label,
            icon: action.icon,
            onPressed: action.onTap,
            inMenu: action.inMenu,
          ),
      ],
      content: patient == null
          ? const AppHeaderPersonPlaceholder()
          : _person(patient, completion,
              ref.watch(pendingInviteEmailsProvider)),
    );
  }

  AppHeaderPerson _person(Patient patient, PatientDataCompletion? completion,
      Set<String> pendingInviteEmails) {
    final situation = patientSituation(patient,
        pendingInviteEmails: pendingInviteEmails);
    final psychologist = patient.responsiblePsychologistName?.trim() ?? '';
    const size = AppHeaderPerson.avatarSize;
    return AppHeaderPerson(
      name: patient.fullName,
      avatar: UserAvatar.parts(
        fullName: patient.fullName,
        initials: _initialsOf(patient.fullName),
        role: ProfileRole.patient,
        avatarType: patient.avatarType,
        photoUrl: patient.photoUrl,
        avatarConfig: patient.avatarConfig,
        size: size,
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      progress: completion?.fraction,
      badge: completion == null ? null : '${completion.percent}',
      progressLabel:
          completion == null ? null : completionPercentLabel(completion),
      chips: [
        if (isDemoPatient(patient.id)) const AppHeaderChip('Exemplo'),
        if (!patient.isActive) const AppHeaderChip('Paciente inativo'),
        // Inativa já aparece acima; os outros três vêm da situação.
        if (situation != SituacaoPaciente.inativa)
          AppHeaderChip(
            situation.label,
            positive: situation == SituacaoPaciente.appAtivo,
          ),
        if (psychologist.isNotEmpty) AppHeaderChip(psychologist),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!AppBreakpoints.isWide(context)) return resolve(context, ref);

    final patient = ref.watch(patientDetailProvider(patientId)).valueOrNull;
    final back = AppBackButton(role: role, onPressed: onBack);
    return patient == null
        ? _PatientHeaderSkeleton(pageTitle: pageTitle, role: role, back: back)
        : _CompactPatientHeader(patient: patient, role: role, back: back);
  }
}

String _initialsOf(String fullName) {
  final parts =
      fullName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
      .toUpperCase();
}

/// Carregando ou erro nas telas de um paciente: o cabeçalho continua, com o
/// voltar. Em telas largas vale a tela [wide] de antes.
class PatientHeaderState extends StatelessWidget {
  const PatientHeaderState({
    super.key,
    required this.title,
    required this.body,
    required this.wide,
    this.role = ProfileRole.patient,
  });

  final String title;
  final Widget body;
  final Widget wide;
  final ProfileRole role;

  @override
  Widget build(BuildContext context) {
    if (AppBreakpoints.isWide(context)) return wide;
    return AppCanopyScaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppHeader(level: AppHeaderLevel.patient, role: role, title: title),
          Expanded(child: body),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Telas largas: barra compacta

class _CompactPatientHeader extends StatelessWidget {
  const _CompactPatientHeader({
    required this.patient,
    required this.role,
    required this.back,
  });

  final Patient patient;
  final ProfileRole role;
  final Widget back;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ambient = AppHeaderTheme.of(context, role);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.md,
      ),
      color: ambient.start,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          back,
          const SizedBox(width: AppSpacing.md),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.3),
                width: 2,
              ),
            ),
            child: UserAvatar.parts(
              fullName: patient.fullName,
              initials: _initialsOf(patient.fullName),
              role: ProfileRole.patient,
              avatarType: patient.avatarType,
              photoUrl: patient.photoUrl,
              avatarConfig: patient.avatarConfig,
              size: 48,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  patient.isActive ? 'PACIENTE ATIVO' : 'PACIENTE INATIVO',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: patient.isActive
                        ? appHeaderHighlight
                        : Colors.white.withValues(alpha: 0.7),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    fontSize: 9,
                  ),
                ),
                const SizedBox(height: 2),
                if (isDemoPatient(patient.id))
                  const Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Align(
                        alignment: Alignment.centerLeft, child: DemoBadge()),
                  ),
                Text(
                  patient.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                ),
                if (patient.responsiblePsychologistName != null &&
                    patient.responsiblePsychologistName!.trim().isNotEmpty)
                  Text(
                    patient.responsiblePsychologistName!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PatientHeaderSkeleton extends StatelessWidget {
  const _PatientHeaderSkeleton({
    required this.pageTitle,
    required this.role,
    required this.back,
  });

  final String pageTitle;
  final ProfileRole role;
  final Widget back;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final theme = Theme.of(context);
    Widget bar(double width, double height, double alpha) => Container(
          height: height,
          width: width,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: alpha),
            borderRadius: BorderRadius.circular(6),
          ),
        );

    return Container(
      width: double.infinity,
      color: AppHeaderTheme.of(context, role).start,
      padding: EdgeInsets.fromLTRB(
        AppSpacing.sm,
        topInset + AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              back,
              const SizedBox(width: AppSpacing.xs),
              Text(
                pageTitle,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Row(
              children: [
                bar(48, 48, 0.12),
                const SizedBox(width: AppSpacing.md),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bar(150, 18, 0.3),
                    const SizedBox(height: 8),
                    bar(80, 14, 0.12)
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Uma ação de [PatientContextHeader.actions].
@immutable
class PatientHeaderActionBtn {
  const PatientHeaderActionBtn({
    required this.label,
    required this.icon,
    required this.onTap,
    this.inMenu = false,
  });

  /// Dica do ícone e texto do item de menu.
  final String label;
  final IconData icon;

  /// Nulo = desabilitada.
  final VoidCallback? onTap;

  /// Sempre no menu "Mais opções".
  final bool inMenu;
}
