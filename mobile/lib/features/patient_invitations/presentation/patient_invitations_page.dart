import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/errors/error_mapper.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_empty_state.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_page_header.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/async_state_body.dart';
import '../../../shared/widgets/brand_loading.dart';
import '../../../shared/widgets/desktop_admin/desktop_admin_kit.dart';
import '../../../shared/widgets/desktop_psychologist/desktop_psychologist_shell.dart';
import '../../../shared/widgets/psychologist_mobile/psychologist_mobile_shell.dart';
import '../../patients/presentation/widgets/staff_section_header.dart';
import '../../profile/domain/profile_role.dart';
import '../domain/create_patient_invitation_request.dart';
import '../domain/created_patient_invitation.dart';
import '../domain/patient_invitation.dart';
import '../domain/patient_invitation_status.dart';
import '../providers/patient_invitations_providers.dart';
import 'create_patient_invitation_page.dart';
import 'invitation_link.dart';
import 'patient_invitation_routes.dart';
import 'widgets/desktop_invitations_view.dart';
import 'widgets/invitation_actions.dart';

class PatientInvitationsPage extends ConsumerStatefulWidget {
  const PatientInvitationsPage({
    super.key,
    required this.role,
    this.refreshInterval = const Duration(seconds: 45),
  });

  final ProfileRole role;

  /// Intervalo do recarregamento silencioso enquanto a tela está visível.
  final Duration refreshInterval;

  @override
  ConsumerState<PatientInvitationsPage> createState() =>
      _PatientInvitationsPageState();
}

class _PatientInvitationsPageState
    extends ConsumerState<PatientInvitationsPage> with WidgetsBindingObserver {
  Timer? _timer;
  bool _foreground = true;
  CreatedPatientInvitation? _recentInvitation;

  /// Convite com cancelamento ou reenvio em andamento.
  String? _actingId;

  /// Rolagem da lista do celular (o cartão do link fica no topo).
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _silentReload());
    _timer = Timer.periodic(widget.refreshInterval, (_) {
      if (_visible) _silentReload();
    });
  }

  /// Tela à frente (não coberta por outra rota nem fora do ramo ativo) e app em
  /// primeiro plano.
  bool get _visible =>
      mounted &&
      _foreground &&
      TickerMode.of(context) &&
      (ModalRoute.of(context)?.isCurrent ?? true);

  void _silentReload() {
    if (!mounted) return;
    ref.read(patientInvitationsListProvider.notifier).reload();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) _silentReload();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final listAsync = ref.watch(patientInvitationsListProvider);
    final items = listAsync.valueOrNull;
    // Falha ao recarregar com dados na tela: mantém a lista e avisa uma vez.
    ref.listen(patientInvitationsListProvider, (previous, next) {
      if (next.hasError &&
          next.valueOrNull != null &&
          !(previous?.hasError ?? false)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível atualizar agora. Mostrando os dados anteriores.',
            ),
          ),
        );
      }
    });
    final showError = listAsync.hasError && items == null;

    // Derive stats when data is available.
    final pendingCount =
        items?.where((i) => i.status == PatientInvitationStatus.pending).length;
    final acceptedCount = items
        ?.where((i) => i.status == PatientInvitationStatus.accepted)
        .length;
    final totalCount = items?.length;

    final stats = items != null
        ? [
            StaffSectionStat(
              value: '$pendingCount',
              label: 'Pendentes',
            ),
            StaffSectionStat(
              value: '$acceptedCount',
              label: 'Aceitos',
            ),
            StaffSectionStat(
              value: '$totalCount',
              label: 'Total',
            ),
          ]
        : null;

    // Psicóloga a partir de 768 px: histórico em tabela e formulário em painel.
    if (widget.role == ProfileRole.psychologist &&
        inDesktopPsychologistShell(context)) {
      final recent = _recentInvitation;
      return DesktopInvitationsView(
        items: items,
        loading: listAsync.isLoading,
        failed: !listAsync.isLoading && showError,
        situation: _situation,
        expiry: _formatShort,
        recent: recent,
        onNew: _openInvitationPanel,
        onRefresh: () =>
            ref.read(patientInvitationsListProvider.notifier).refresh(),
        onCopy: () => copyInviteUrl(context, recent!.inviteUrl),
        onDismiss: () => setState(() => _recentInvitation = null),
        menu: _menu,
      );
    }

    final page = AppCanopyScaffold(
      body: RefreshIndicator(
        onRefresh: () async =>
            ref.read(patientInvitationsListProvider.notifier).refresh(),
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // ── Header ───────────────────────────────────────────────────
            SliverAppHeader(
              header: StaffSectionHeader(
                role: widget.role,
                navTitle: 'Convites',
                eyebrow: 'CONVITES DE PACIENTES',
                highlight: 'Convites',
                headline: ' de pacientes',
                onRefresh: () =>
                    ref.read(patientInvitationsListProvider.notifier).refresh(),
                stats: stats,
                actions: [
                  GlassActionButton(
                    icon: Icons.mark_email_unread_outlined,
                    label: 'Novo convite',
                    filled: true,
                    onPressed: _openCreateInvitation,
                  ),
                ],
              ),
            ),

            // ── Loading ───────────────────────────────────────────────────
            if (listAsync.isLoading && items == null)
              const SliverFillRemaining(
                child: Center(child: BrandLoader()),
              )
            // ── Error ─────────────────────────────────────────────────────
            else if (showError)
              SliverFillRemaining(
                child: ErrorStatePanel(
                  message: 'Não conseguimos carregar os convites. Tente novamente.',
                  onRetry: () =>
                      ref.read(patientInvitationsListProvider.notifier).refresh(),
                ),
              )
            // ── Data ──────────────────────────────────────────────────────
            else ...[
              // Recent invitation banner (shown after creating one)
              if (_recentInvitation != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md,
                      0,
                    ),
                    child: RecentInvitationCard(
                      invitation: _recentInvitation!,
                      onCopy: () =>
                          copyInviteUrl(context, _recentInvitation!.inviteUrl),
                      onDismiss: () => setState(() => _recentInvitation = null),
                    ),
                  ),
                ),

              // Section header
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  child: AppSectionHeader(
                    title: 'Histórico de convites',
                    subtitle: 'Status dos links enviados pela clínica.',
                  ),
                ),
              ),

              // Empty state
              if (items == null || items.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: AppEmptyState(
                      icon: Icons.mail_outline,
                      title: 'Nenhum convite',
                      message: 'Nenhum convite encontrado.\n'
                          'Toque em "Novo convite" para enviar o primeiro.',
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    0,
                    AppSpacing.md,
                    88,
                  ),
                  sliver: SliverList.builder(
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      return MotionReveal(
                        delay: staggerDelay(index),
                        child: _InvitationTile(
                          invitation: items[index],
                          menu: _menu(items[index]),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ],
        ),
      ),
    );
    // Para a psicóloga no celular é tela de primeiro nível: guarda o lugar do
    // menu inferior (nas outras situações não muda nada).
    return PsychologistMenuSpace(child: page);
  }

  /// Menu ⋯: só o convite pendente tem.
  Widget? _menu(PatientInvitation invitation) {
    if (!invitation.isPending) return null;
    return InvitationMenu(
      key: ValueKey('menu-${invitation.id}'),
      canResend: canResendInvitation(widget.role),
      busy: _actingId == invitation.id,
      enabled: _actingId == null,
      onSelected: (action) => _act(action, invitation),
    );
  }

  /// Cancelar: revoga. Reenviar: revoga e cria outro com os mesmos dados.
  /// A lista é recarregada em qualquer desfecho.
  Future<void> _act(
    InvitationAction action,
    PatientInvitation invitation,
  ) async {
    final confirmed =
        await confirmInvitationAction(context, action, invitation.email);
    if (!confirmed || !mounted || _actingId != null) return;
    // Guardados antes: o desfecho vale mesmo se a tela for fechada.
    final repository = ref.read(patientInvitationsRepositoryProvider);
    final list = ref.read(patientInvitationsListProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _actingId = invitation.id);

    var revoked = false;
    CreatedPatientInvitation? created;
    String message;
    try {
      await repository.revokeInvitation(invitation.id);
      revoked = true;
      if (action == InvitationAction.resend) {
        created = await repository.createInvitation(
          CreatePatientInvitationRequest(
            email: invitation.email,
            fullName: invitation.fullName,
            phone: invitation.phone,
            responsiblePsychologistId: invitation.responsiblePsychologistId,
          ),
        );
        message = 'Novo convite enviado.';
      } else {
        message = 'Convite cancelado.';
      }
    } catch (e) {
      final error = e is AppException
          ? userMessageFor(e)
          : 'Ocorreu um erro. Tente novamente.';
      // Cancelou e não criou o novo: as duas coisas precisam ser ditas.
      message = revoked ? 'Convite cancelado. $error' : error;
    }
    if (mounted) {
      setState(() {
        _actingId = null;
        if (created != null) {
          _recentInvitation = created;
        } else if (revoked &&
            _recentInvitation?.invitation.id == invitation.id) {
          _recentInvitation = null; // o link do cartão morreu
        }
      });
      // O cartão do novo link fica no topo, mesmo reenviando lá de baixo.
      if (created != null && _scroll.hasClients) _scroll.jumpTo(0);
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
    await list.refresh();
  }

  Future<void> _openCreateInvitation() async => _received(
        await context.push(PatientInvitationRoutes.create(widget.role)),
      );

  /// Desktop: o mesmo formulário, em painel lateral (Esc fecha).
  Future<void> _openInvitationPanel() async => _received(
        await showDesktopSlideOver<CreatedPatientInvitation>(
          context,
          title: 'Convidar paciente',
          child: CreatePatientInvitationPage(role: widget.role, embedded: true),
        ),
      );

  Future<void> _received(Object? result) async {
    if (!mounted || result is! CreatedPatientInvitation) return;
    setState(() => _recentInvitation = result);
    await copyInviteUrl(context, result.inviteUrl);
  }
}

class _InvitationTile extends StatelessWidget {
  const _InvitationTile({required this.invitation, this.menu});

  final PatientInvitation invitation;

  /// Menu ⋯ (convite pendente).
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final status = invitation.status;
    final statusColor = switch (status) {
      PatientInvitationStatus.pending => colors.primary,
      PatientInvitationStatus.accepted => Colors.green,
      PatientInvitationStatus.expired => colors.error,
      PatientInvitationStatus.revoked => colors.outline,
    };

    final tile = ListTile(
      leading: CircleAvatar(
        backgroundColor: statusColor.withValues(alpha: 0.14),
        child: Icon(Icons.mail_outline, color: statusColor),
      ),
      title: Text(invitation.fullName ?? invitation.email),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(invitation.email),
          if (invitation.responsiblePsychologistName != null)
            Text(
              'Responsavel: ${invitation.responsiblePsychologistName}',
            ),
          Text(_situation(invitation)),
        ],
      ),
      trailing: DecoratedBox(
        decoration: BoxDecoration(
          color: statusColor.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(
            status.label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: statusColor,
                ),
          ),
        ),
      ),
      isThreeLine: true,
    );
    final actions = menu;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      // O menu fica embaixo da etiqueta, sem apertar o texto.
      child: actions == null
          ? tile
          : Stack(
              children: [
                tile,
                Positioned(right: 8, bottom: 2, child: actions),
              ],
            ),
    );
  }
}

/// Frase de situação do convite (celular e desktop).
String _situation(PatientInvitation invitation) {
  switch (invitation.status) {
    case PatientInvitationStatus.pending:
      return 'Expira em ${_formatShort(invitation.expiresAt)}';
    case PatientInvitationStatus.accepted:
      return invitation.acceptedAt == null
          ? 'Convite aceito'
          : 'Aceito em ${_formatShort(invitation.acceptedAt!)}';
    case PatientInvitationStatus.expired:
      return 'Expirou em ${_formatShort(invitation.expiresAt)}';
    case PatientInvitationStatus.revoked:
      return 'Convite revogado';
  }
}

/// Data curta (dd/mm/aaaa).
String _formatShort(DateTime date) {
  final local = date.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final year = local.year.toString();
  return '$day/$month/$year';
}
