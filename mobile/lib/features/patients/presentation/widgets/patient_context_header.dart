import 'package:flutter/material.dart';
import '../../../../shared/widgets/visibility_badge.dart';
import '../../domain/patient_situation.dart';
import '../../providers/patient_situation_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
import '../patient_routes.dart';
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
    // Avatar em círculo, como o anel em volta (o anel continua de
    // avatarSize + 14 = 68): 4 px menor que avatarSize deixa a mesma folga
    // de ~3,4 px até a borda interna do anel em toda a volta.
    const size = AppHeaderPerson.avatarSize - 4;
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
      ),
      progress: completion?.fraction,
      badge: completion == null ? null : '${completion.percent}',
      progressLabel:
          completion == null ? null : completionPercentLabel(completion),
      chips: role == ProfileRole.patient
          // A própria paciente vê só a psicóloga (nada de situação nem
          // "Paciente inativo"); sem nome, nenhum chip.
          ? [
              if (isDemoPatient(patient.id)) const AppHeaderChip('Exemplo'),
              if (psychologist.isNotEmpty)
                AppHeaderChip('Sua psicóloga: $psychologist'),
            ]
          : [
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
    return _CompactPatientHeader(
      patient: patient,
      patientId: patientId,
      pageTitle: pageTitle,
      role: role,
      back: back,
      actions: actions ?? const <PatientHeaderActionBtn>[],
      // Tela com "voltar" próprio (ex.: confirma alterações): sem atalhos que
      // pulem essa confirmação.
      trailEnabled: onBack == null,
    );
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

/// Barra compacta (>= 1024 px): trilha, identificação e título da tela.
/// Sem o paciente carregado mostra a mesma barra, com a identificação em
/// esqueleto (nunca o cabeçalho alto do celular).
class _CompactPatientHeader extends StatelessWidget {
  const _CompactPatientHeader({
    required this.patient,
    required this.patientId,
    required this.pageTitle,
    required this.role,
    required this.back,
    required this.trailEnabled,
    this.actions = const <PatientHeaderActionBtn>[],
  });

  final Patient? patient;
  final String patientId;
  final String pageTitle;
  final ProfileRole role;
  final Widget back;
  final bool trailEnabled;

  /// As mesmas ações do cabeçalho do celular: as de [inMenu] false viram
  /// botões; as demais vão ao menu "Mais opções".
  final List<PatientHeaderActionBtn> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ambient = AppHeaderTheme.of(context, role);
    final patient = this.patient;
    final white = Colors.white.withValues(alpha: 0.75);

    Widget bar(double width, double height, double alpha) => Container(
          height: height,
          width: width,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: alpha),
            borderRadius: BorderRadius.circular(6),
          ),
        );

    return Container(
      key: const Key('patient_header_compact'),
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
          if (patient == null)
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
            )
          else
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
                if (role == ProfileRole.psychologist)
                  _Trail(
                    patientId: patientId,
                    patientName: patient?.fullName,
                    pageTitle: pageTitle,
                    role: role,
                    enabled: trailEnabled,
                  )
                else
                  Text(
                    pageTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                const SizedBox(height: 2),
                if (patient != null &&
                    isDemoPatient(patient.id))
                  const Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child:
                        Align(alignment: Alignment.centerLeft, child: DemoBadge()),
                  ),
                if (patient == null) ...[
                  bar(150, 18, 0.3),
                  const SizedBox(height: 6),
                  bar(80, 12, 0.12),
                ] else ...[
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
                  if (role == ProfileRole.patient)
                    // Quem vê é a própria paciente: só a psicóloga, sem o
                    // estado ("Paciente ativo"); sem nome, a linha some.
                    if ((patient.responsiblePsychologistName ?? '')
                        .trim()
                        .isNotEmpty)
                      Text(
                        'Sua psicóloga: '
                        '${patient.responsiblePsychologistName!.trim()}',
                        key: const Key('header_sua_psicologa'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            theme.textTheme.bodySmall?.copyWith(color: white),
                      )
                    else
                      const SizedBox.shrink()
                  else
                  Text(
                    (patient.responsiblePsychologistName ?? '').trim().isEmpty
                        ? (patient.isActive
                            ? 'Paciente ativo'
                            : 'Paciente inativo')
                        : '${patient.isActive ? 'Paciente ativo' : 'Paciente inativo'}'
                            ' · ${patient.responsiblePsychologistName!.trim()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: white),
                  ),
                ],
              ],
            ),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(width: AppSpacing.md),
            _HeaderActions(actions: actions),
          ],
        ],
      ),
    );
  }
}

/// Ações da tela, à direita da barra compacta (>= 1024 px).
class _HeaderActions extends StatelessWidget {
  const _HeaderActions({required this.actions});

  final List<PatientHeaderActionBtn> actions;

  @override
  Widget build(BuildContext context) {
    final buttons = [for (final a in actions) if (!a.inMenu) a];
    final menu = [for (final a in actions) if (a.inMenu) a];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Wrap(
        key: const Key('patient_header_actions'),
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        children: [
          for (final a in buttons)
            OutlinedButton.icon(
              key: Key('header_action_${a.label}'),
              onPressed: a.onTap,
              icon: Icon(a.icon, size: 18),
              label: Text(a.label, maxLines: 1),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                disabledForegroundColor: Colors.white.withValues(alpha: 0.45),
                side: BorderSide(color: Colors.white.withValues(alpha: 0.5)),
                minimumSize: const Size(0, 40),
              ),
            ),
          if (menu.isNotEmpty)
            PopupMenuButton<PatientHeaderActionBtn>(
              key: const Key('patient_header_menu'),
              tooltip: 'Mais opções',
              icon: const Icon(Icons.more_horiz_rounded, color: Colors.white),
              onSelected: (a) => a.onTap?.call(),
              itemBuilder: (_) => [
                for (final a in menu)
                  PopupMenuItem<PatientHeaderActionBtn>(
                    value: a,
                    enabled: a.onTap != null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(a.icon, size: 20),
                        const SizedBox(width: AppSpacing.sm),
                        Text(a.label),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Trilha "Pacientes › nome › tela": os dois primeiros levam à lista e à
/// ficha; o último é a tela atual. Só nomes que já existem no app.
class _Trail extends StatelessWidget {
  const _Trail({
    required this.patientId,
    required this.patientName,
    required this.pageTitle,
    required this.role,
    required this.enabled,
  });

  final String patientId;
  final String? patientName;
  final String pageTitle;
  final ProfileRole role;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.textTheme.labelMedium?.copyWith(
      color: Colors.white.withValues(alpha: 0.75),
      fontWeight: FontWeight.w700,
    );

    Widget link(String label, String route, Key key) {
      if (!enabled) {
        return Text(label,
            style: base, maxLines: 1, overflow: TextOverflow.ellipsis);
      }
      return InkWell(
        key: key,
        onTap: () => context.go(route),
        borderRadius: BorderRadius.circular(4),
        child: Text(label,
            style: base?.copyWith(decoration: TextDecoration.underline),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
      );
    }

    final sep = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Icon(Icons.chevron_right,
          size: 16, color: Colors.white.withValues(alpha: 0.6)),
    );

    return Row(
      key: const Key('patient_header_trail'),
      mainAxisSize: MainAxisSize.min,
      children: [
        // Tudo que é texto encolhe com reticências; só os ícones são fixos.
        Flexible(
          child: link('Pacientes', PatientRoutes.list(role),
              const Key('trail_pacientes')),
        ),
        if ((patientName ?? '').isNotEmpty) ...[
          sep,
          Flexible(
            child: link(patientName!, PatientRoutes.detail(role, patientId),
                const Key('trail_paciente')),
          ),
        ],
        sep,
        Flexible(
          child: Text(
            pageTitle,
            key: const Key('trail_tela'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: base?.copyWith(color: Colors.white),
          ),
        ),
      ],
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
