import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../core/theme/app_animations.dart';
import '../../../core/theme/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/errors/app_exception.dart';
import '../../../shared/widgets/after_route_transition.dart';
import '../../../shared/widgets/app_page_header.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/desktop_admin/desktop_admin_kit.dart';
import '../../coach/domain/coach_step.dart';
import '../../coach/domain/coach_tour.dart';
import '../../coach/providers/coach_providers.dart';
import '../../clinical_reports/presentation/clinical_report_routes.dart';
import '../../patient_check_ins/presentation/patient_check_in_routes.dart';
import '../../patient_invitations/domain/patient_invitation_draft.dart';
import '../../patient_invitations/presentation/invitation_link.dart';
import '../../profile/domain/profile_role.dart';
import '../../questionnaires/presentation/questionnaire_routes.dart';
import '../../therapy_goals/presentation/therapy_goal_routes.dart';
import '../domain/patient.dart';
import '../domain/patient_vitals.dart';
import '../providers/patients_providers.dart';
import 'patient_routes.dart';
import 'releases/releases_entry_card.dart';
import 'widgets/desktop_patient_file.dart';
import 'widgets/future_modules_section.dart';
import 'widgets/patient_context_header.dart';
import 'widgets/patient_registration_widgets.dart';
import 'package:terapia_esquema/shared/widgets/clay_card.dart';
import '../../../shared/widgets/brand_loading.dart';

class PatientDetailsPage extends ConsumerStatefulWidget {
  const PatientDetailsPage({
    super.key,
    required this.patientId,
    required this.role,
  });

  final String patientId;
  final ProfileRole role;

  @override
  ConsumerState<PatientDetailsPage> createState() => _PatientDetailsPageState();
}

class _PatientDetailsPageState extends ConsumerState<PatientDetailsPage> {
  final _reportKey = GlobalKey();
  final _genogramKey = GlobalKey();
  final _vitalsKey = GlobalKey();
  bool _tourRequested = false;
  bool _contentShown = false;

  // O corpo pronto: o GoRouter reconstrói esta tela a cada rota aberta por
  // cima, e devolver o mesmo widget evita refazer a ficha inteira.
  Widget? _body;
  Patient? _bodyPatient;
  ProfileRole? _bodyRole;

  bool get _tourEnabled => widget.role == ProfileRole.psychologist;

  CoachTour _tour() => const CoachTour(
        id: 'tour_ficha_paciente',
        steps: [
          CoachStep(
            id: 'intro',
            text:
                'Esta é a ficha completa do paciente. Deixa eu te mostrar os '
                'atalhos clínicos principais.',
            pose: MascotPose.wave,
          ),
          CoachStep(
            id: 'relatorio',
            text:
                'Gere aqui um relatório clínico em PDF, com as seções revisadas '
                'por você antes de compartilhar.',
            pose: MascotPose.point,
          ),
          CoachStep(
            id: 'genograma',
            text:
                'Abra o Genograma para ver a família, os vínculos e os padrões '
                'que o paciente registrou.',
            pose: MascotPose.point,
          ),
          CoachStep(
            id: 'resumo',
            text:
                'O Resumo do paciente mostra último check-in, metas ativas e '
                'questionários. Toque em cada número para ir direto ao módulo. 🙂',
            pose: MascotPose.celebrate,
          ),
        ],
      );

  Future<void> _startTour({bool force = false}) async {
    if (!mounted) return;
    await ref
        .read(coachControllerProvider.notifier)
        .startTour(context, _tour(), force: force);
  }

  /// Dispara o tour uma vez, quando o paciente e o resumo já chegaram (o
  /// resumo fica vazio até carregar, e o destaque precisa de alvo) e o
  /// conteúdo já está na tela.
  void _maybeStartTour() {
    if (!_tourEnabled || _tourRequested || !_contentShown || !mounted) return;
    final id = widget.patientId;
    if (ref.read(patientDetailProvider(id)).valueOrNull == null) return;
    if (!ref.read(patientVitalsProvider(id)).hasValue) return;
    _tourRequested = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _startTour())
      ..ensureVisualUpdate();
  }

  void _onContentShown() {
    _contentShown = true;
    _maybeStartTour();
  }

  void _replayTour() => _startTour(force: true);

  Widget _bodyFor(Patient patient) {
    if (_body == null ||
        !identical(_bodyPatient, patient) ||
        _bodyRole != widget.role) {
      _bodyPatient = patient;
      _bodyRole = widget.role;
      _body = _PatientDetailsBody(
        patient: patient,
        role: widget.role,
        reportKey: _reportKey,
        genogramKey: _genogramKey,
        vitalsKey: _vitalsKey,
        onTourTap: _tourEnabled ? _replayTour : null,
        onContentShown: _onContentShown,
      );
    }
    return _body!;
  }

  @override
  Widget build(BuildContext context) {
    final asyncPatient = ref.watch(patientDetailProvider(widget.patientId));

    // Só avisa o tour: observar o resumo aqui remontaria a ficha inteira no
    // meio da troca de tela.
    if (_tourEnabled) {
      ref.listen(
        patientVitalsProvider(widget.patientId),
        (_, __) => _maybeStartTour(),
      );
      _maybeStartTour();
    }

    // Psicóloga a partir de 768 px: a ficha de desktop, com a própria barra.
    final desktop = widget.role == ProfileRole.psychologist &&
        isDesktopAdminWidth(context);
    Widget plain(Widget child) =>
        desktop ? DesktopPatientFileFrame(body: child) : child;

    final content = asyncPatient.when(
        loading: () => plain(const AfterRouteTransition(
          placeholder: SafeArea(child: ScreenSkeleton()),
          child: Center(child: BrandLoader()),
        )),
        error: (e, _) => plain(Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Não foi possível carregar o paciente.'),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () =>
                      ref.invalidate(patientDetailProvider(widget.patientId)),
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        )),
        data: (patient) {
          if (patient == null) {
            return plain(
                const Center(child: Text('Paciente não encontrado.')));
          }
          return _bodyFor(patient);
        },
      );

    return desktop ? content : AppCanopyScaffold(body: content);
  }
}

class _PatientDetailsBody extends StatefulWidget {
  const _PatientDetailsBody({
    required this.patient,
    required this.role,
    this.reportKey,
    this.genogramKey,
    this.vitalsKey,
    this.onTourTap,
    required this.onContentShown,
  });

  final Patient patient;
  final ProfileRole role;
  final Key? reportKey;
  final Key? genogramKey;
  final Key? vitalsKey;
  final VoidCallback? onTourTap;

  /// Os módulos já apareceram (depois da troca de tela).
  final VoidCallback onContentShown;

  @override
  State<_PatientDetailsBody> createState() => _PatientDetailsBodyState();
}

class _PatientDetailsBodyState extends State<_PatientDetailsBody> {
  bool _navigating = false;

  // Só trava o toque duplo: nada na tela depende disso, então sem setState.
  Future<Object?> _push(String route, {Object? extra}) async {
    if (_navigating || !mounted) return null;
    _navigating = true;
    try {
      return await context.push<Object?>(route, extra: extra);
    } finally {
      _navigating = false;
    }
  }

  void _openRegistration() => _push(
        PatientRoutes.registration(widget.role, widget.patient.id),
      );

  void _openReport() => _push(
        ClinicalReportRoutes.staffOptions(
          role: widget.role,
          patientId: widget.patient.id,
        ),
      );

  /// Na volta, o link gerado aparece e é copiado.
  Future<void> _invite() async {
    final patient = widget.patient;
    final result = await _push(
      PatientRoutes.invitationCreate(widget.role),
      extra: PatientInvitationDraft(
        fullName: patient.fullName,
        email: patient.email,
        phone: patient.phone,
        responsiblePsychologistId: patient.responsiblePsychologistId,
      ),
    );
    if (mounted) await showCreatedInvitation(context, result);
  }

  static const _inviteWarning =
      'O convite cria uma nova ficha quando o paciente aceita. '
      'Os dados desta ficha não passam para a nova.';

  Future<void> _inviteWithConfirmation() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: const Text(_inviteWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _invite();
  }

  @override
  Widget build(BuildContext context) {
    final patient = widget.patient;
    final role = widget.role;
    final reportKey = widget.reportKey;
    final genogramKey = widget.genogramKey;
    final vitalsKey = widget.vitalsKey;
    final onTourTap = widget.onTourTap;
    final canEdit = role == ProfileRole.psychologist ||
        role == ProfileRole.platformAdmin;
    final isWide = AppBreakpoints.isWide(context);
    final needsInvite = patient.isActive &&
        patient.accessStatus == PatientAccessStatus.noAppAccess;

    if (role == ProfileRole.psychologist && isDesktopAdminWidth(context)) {
      return AfterRouteTransition(
        onShown: widget.onContentShown,
        child: Consumer(
          builder: (context, ref, _) => DesktopPatientFile(
            patient: patient,
            vitals: ref.watch(patientVitalsProvider(patient.id)).valueOrNull,
            reportKey: reportKey,
            vitalsKey: vitalsKey,
            onTour: onTourTap,
            onRegistration: _openRegistration,
            onReport: _openReport,
            onInvite: needsInvite ? _inviteWithConfirmation : null,
            onCheckIns: () => _push(_checkInsRoute(role, patient.id)),
            onGoals: () => _push(_goalsRoute(role, patient.id)),
            onQuestionnaires: () =>
                _push(_questionnairesRoute(role, patient.id)),
            modules: FutureModulesSection(
              key: genogramKey,
              role: role,
              patientId: patient.id,
              layout: (groups) => DesktopModuleBoard(groups: groups),
            ),
          ),
        ),
      );
    }

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverAppHeader(
          header: PatientContextHeader(
            patientId: patient.id,
            pageTitle: 'Ficha do paciente',
            role: role,
            actions: [
              if (role == ProfileRole.psychologist)
                // Os dados pessoais ficam numa página própria, para a ficha
                // abrir direto nos módulos clínicos.
                PatientHeaderActionBtn(
                  label: 'Dados cadastrais',
                  icon: Icons.badge_outlined,
                  onTap: _openRegistration,
                )
              else if (canEdit)
                PatientHeaderActionBtn(
                  label: 'Editar paciente',
                  icon: Icons.edit_outlined,
                  onTap: () => _push(
                    PatientRoutes.edit(role, patient.id),
                    extra: patient,
                  ),
                ),
              if (onTourTap != null)
                PatientHeaderActionBtn(
                  label: 'Tour',
                  icon: Icons.help_outline_rounded,
                  onTap: onTourTap,
                ),
            ],
          ),
        ),
        AfterRouteTransition(
          onShown: widget.onContentShown,
          placeholder:
              const SliverToBoxAdapter(child: ScreenSkeleton()),
          child: SliverPadding(
            padding: isWide
                ? const EdgeInsets.fromLTRB(
                    AppSpacing.xxxl, AppSpacing.md, AppSpacing.xxxl, AppSpacing.md)
                : const EdgeInsets.all(AppSpacing.md),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
          if (role == ProfileRole.platformAdmin) ...[
            PatientRegistrationDataCard(patient: patient),
            const SizedBox(height: AppSpacing.md),
            PatientLifecycleCard(patient: patient),
            const SizedBox(height: AppSpacing.md),
            const SizedBox(height: AppSpacing.xs),
            _PatientDeleteCard(patient: patient),
            const SizedBox(height: AppSpacing.md),
          ],
          if (role == ProfileRole.psychologist) ...[
            ReleasesEntryCard(
              patientId: patient.id,
              fullName: patient.fullName,
              onTap: () => _push(PatientRoutes.releases(role, patient.id)),
            ),
            const SizedBox(height: AppSpacing.md),
            // Identificação resumida: o nome e a situação já estão no
            // cabeçalho; o resto dos dados fica em "Dados cadastrais".
            PatientIdentificationSummary(patient: patient),
            const SizedBox(height: AppSpacing.md),
            if (needsInvite) ...[
              AppInfoCard(
                icon: Icons.mark_email_unread_outlined,
                title: 'Convidar paciente',
                body:
                    'Gere um link para o paciente criar senha e concluir o primeiro acesso.',
                action: IconButton(
                  tooltip: 'Convidar paciente',
                  onPressed: _inviteWithConfirmation,
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            _SummaryHeading(
              reportKey: reportKey,
              onReport: _openReport,
            ),
            const SizedBox(height: AppSpacing.xs),
            _PatientVitalsSummary(
                key: vitalsKey, role: role, patient: patient),
            const SizedBox(height: AppSpacing.xl),
            // Genograma vive aqui, no card da grade "Avaliação Inicial"
            // (o card avulso foi removido — era um segundo caminho para a
            // mesma tela). A key do tour aponta para esta seção.
            FutureModulesSection(
              key: genogramKey,
              role: role,
              patientId: patient.id,
            ),
          ],
              ]),
            ),
          ),
        ),
      ],
    );
  }
}


// ---------------------------------------------------------------------------
// Resumo vital do paciente
// ---------------------------------------------------------------------------

// Para onde cada número do resumo leva (celular e desktop).
String _checkInsRoute(ProfileRole role, String patientId) =>
    PatientCheckInRoutes.staffList(role: role, patientId: patientId);

String _goalsRoute(ProfileRole role, String patientId) =>
    TherapyGoalRoutes.staffList(role: role, patientId: patientId);

String _questionnairesRoute(ProfileRole role, String patientId) =>
    QuestionnaireRoutes.list(role: role, patientId: patientId);

/// Painel de três métricas que dá ao psicólogo um panorama imediato
/// antes de entrar nos módulos: último check-in, metas ativas e
/// questionários em andamento. Cada coluna é tappable.
class _PatientVitalsSummary extends ConsumerWidget {
  const _PatientVitalsSummary(
      {super.key, required this.role, required this.patient});

  final ProfileRole role;
  final Patient patient;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vitalsAsync = ref.watch(patientVitalsProvider(patient.id));

    return vitalsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (vitals) {
        if (vitals == null) return const SizedBox.shrink();
        return _VitalsPanel(role: role, patient: patient, vitals: vitals);
      },
    );
  }
}


/// Título "Resumo do paciente" com um botão discreto do Relatório clínico.
class _SummaryHeading extends StatelessWidget {
  const _SummaryHeading({this.reportKey, required this.onReport});

  final Key? reportKey;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            'Resumo do paciente',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
        TextButton.icon(
          key: reportKey,
          onPressed: onReport,
          icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
          label: const Text('Relatório clínico'),
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            textStyle: theme.textTheme.labelLarge,
          ),
        ),
      ],
    );
  }
}

class _VitalsPanel extends StatefulWidget {
  const _VitalsPanel({
    required this.role,
    required this.patient,
    required this.vitals,
  });

  final ProfileRole role;
  final Patient patient;
  final PatientVitals vitals;

  @override
  State<_VitalsPanel> createState() => _VitalsPanelState();
}

class _VitalsPanelState extends State<_VitalsPanel> {
  bool _navigating = false;

  Future<void> _push(String route) async {
    if (_navigating || !mounted) return;
    setState(() => _navigating = true);
    try {
      await context.push(route);
    } finally {
      if (mounted) setState(() => _navigating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.role;
    final patient = widget.patient;
    final vitals = widget.vitals;

    return ClayCard(
      shape: RoundedRectangleBorder(borderRadius: AppRadius.xlAll),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: _VitalCell(
                    icon: Icons.favorite_border,
                    accent: AppColors.turquoise,
                    label: 'Último check-in',
                    value: vitals.lastCheckinLabel,
                    daysCount: vitals.lastCheckinDays,
                    onTap: _navigating
                        ? null
                        : () => _push(_checkInsRoute(role, patient.id)),
                  ),
                ),
                Container(width: 1, height: 52, color: Theme.of(context).colorScheme.outline),
                Expanded(
                  child: _VitalCell(
                    icon: Icons.flag_outlined,
                    accent: AppColors.purple,
                    label: 'Metas ativas',
                    value: '${vitals.activeGoals}',
                    onTap: _navigating
                        ? null
                        : () => _push(_goalsRoute(role, patient.id)),
                  ),
                ),
                Container(width: 1, height: 52, color: Theme.of(context).colorScheme.outline),
                Expanded(
                  child: _VitalCell(
                    icon: Icons.assignment_outlined,
                    accent: AppColors.blue,
                    label: 'Questionários',
                    value: vitals.pendingQuestionnaires == 0
                        ? 'Em dia'
                        : '${vitals.pendingQuestionnaires} pend.',
                    highlight: vitals.pendingQuestionnaires > 0,
                    onTap: _navigating
                        ? null
                        : () => _push(
                            _questionnairesRoute(role, patient.id)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VitalCell extends StatelessWidget {
  const _VitalCell({
    required this.icon,
    required this.accent,
    required this.label,
    required this.value,
    required this.onTap,
    this.daysCount,
    this.highlight = false,
  });

  final IconData icon;
  final Color accent;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final int? daysCount;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveAccent = highlight ? AppColors.warning : accent;

    // Anima o número para dar vida ao painel sem pesar.
    Widget valueWidget;
    final numericValue = int.tryParse(value.replaceAll(RegExp(r'\D'), ''));
    if (numericValue != null && !highlight) {
      final duration = AppAnimations.resolve(
        context,
        const Duration(milliseconds: 320),
      );
      valueWidget = TweenAnimationBuilder<int>(
        duration: duration,
        tween: IntTween(begin: 0, end: numericValue),
        builder: (_, v, __) => Text(
          value.replaceAll(RegExp(r'\d+'), '$v'),
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    } else {
      valueWidget = Text(
        value,
        style: theme.textTheme.titleMedium?.copyWith(
          color: highlight ? effectiveAccent : theme.colorScheme.onSurface,
          fontWeight: FontWeight.w700,
        ),
      );
    }

    return Semantics(
      button: true,
      label: '$label: $value',
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.mdAll,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 19, color: effectiveAccent),
              const SizedBox(height: 4),
              valueWidget,
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Exclusão permanente (platform_admin)
// ---------------------------------------------------------------------------
class _PatientDeleteCard extends ConsumerStatefulWidget {
  const _PatientDeleteCard({required this.patient});

  final Patient patient;

  @override
  ConsumerState<_PatientDeleteCard> createState() => _PatientDeleteCardState();
}

class _PatientDeleteCardState extends ConsumerState<_PatientDeleteCard> {
  bool _deleting = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ClayCard(
      color: colors.errorContainer.withValues(alpha: 0.3),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.delete_forever_outlined, color: colors.error),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Zona perigosa',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: colors.error,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'A exclusão é permanente e irreversível. Todo o histórico clínico, questionários, genograma e demais registros serão apagados.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.error,
                side: BorderSide(color: colors.error),
              ),
              onPressed: _deleting ? null : _confirmDelete,
              icon: _deleting
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.error,
                      ),
                    )
                  : const Icon(Icons.delete_forever_outlined),
              label: const Text('Excluir paciente definitivamente'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete() async {
    final patient = widget.patient;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir paciente definitivamente?'),
        content: Text(
          'Esta ação apagará permanentemente o cadastro de ${patient.fullName} '
          'e todos os seus dados clínicos (questionários, genograma, monitores, etc.).\n\n'
          'Esta operação não pode ser desfeita.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Excluir definitivamente'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    try {
      await ref.read(patientsRepositoryProvider).deletePatient(patient.id);

      if (!mounted) return;
      ref.invalidate(patientsListProvider);
      context.pop();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${patient.fullName} excluído definitivamente.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is AppException ? e.message : 'Erro ao excluir. Tente novamente.',
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
}
