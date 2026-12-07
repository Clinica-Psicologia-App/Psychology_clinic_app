import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../core/theme/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_empty_state.dart';
import '../../../shared/widgets/responsive_content.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/async_state_body.dart';
import '../../../shared/widgets/brand_loading.dart';
import '../../../shared/widgets/desktop_admin/desktop_admin_kit.dart';
import '../../auth/providers/auth_providers.dart';
import '../../initial_assessment/presentation/initial_assessment_routes.dart';
import '../../patient_invitations/presentation/invitation_link.dart';
import '../../results/presentation/result_routes.dart';
import '../../profile/domain/profile_role.dart';
import '../domain/patient.dart';
import '../domain/patient_data_completion.dart';
import '../domain/patient_attention.dart';
import '../providers/patients_providers.dart';
import 'patient_highlights.dart';
import '../providers/patient_situation_providers.dart';
import '../../demo/demo_mode.dart';
import 'patient_routes.dart';
import 'widgets/desktop_patients_view.dart';
import 'widgets/patient_list_tile.dart';

class PatientsPage extends ConsumerStatefulWidget {
  const PatientsPage({super.key, required this.role});

  final ProfileRole role;

  @override
  ConsumerState<PatientsPage> createState() => _PatientsPageState();
}

class _PatientsPageState extends ConsumerState<PatientsPage> {
  String _query = '';
  _PatientFilter _filter = _PatientFilter.active;
  _SortMode _sortMode = _SortMode.alphabetical;
  final _searchController = SearchController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// "Convidar": na volta, o link gerado aparece e é copiado.
  Future<void> _invite() async {
    final result = await context.push<Object?>(
      PatientRoutes.invitationCreate(widget.role),
    );
    if (mounted) await showCreatedInvitation(context, result);
  }

  void _openDemo() {
    ref.read(demoModeProvider.notifier).enter();
    context.push(PatientRoutes.detail(widget.role, kDemoPatientId));
  }

  @override
  Widget build(BuildContext context) {
    final listState = ref.watch(patientsListProvider);
    final profile = ref.watch(authControllerProvider).valueOrNull;
    final pendingReleaseIds = widget.role == ProfileRole.psychologist
        ? ref.watch(patientsPendingResultsReleaseProvider).valueOrNull
        : null;

    final dataCompletionMap = widget.role == ProfileRole.psychologist
        ? ref.watch(patientsDataCompletionProvider).valueOrNull
        : null;

    final checkinMissingMap = widget.role == ProfileRole.psychologist
        ? checkinMissingDaysFrom(
            ref.watch(psychologistAlertsProvider).valueOrNull ?? const [])
        : const <String, int>{};
    final recentCheckins = widget.role == ProfileRole.psychologist
        ? recentCheckinIdsFrom(
            ref.watch(psychologistAlertsProvider).valueOrNull ?? const [])
        : const <String>{};

    final isWide = AppBreakpoints.isWide(context);

    // Derived always-available values (empty lists during loading/error).
    final patients = listState.valueOrNull ?? [];
    final normalized = _query.trim().toLowerCase();
    final searched = normalized.isEmpty
        ? patients
        : patients.where((p) {
            return p.fullName.toLowerCase().contains(normalized) ||
                (p.email?.toLowerCase().contains(normalized) ?? false) ||
                (p.responsiblePsychologistName
                        ?.toLowerCase()
                        .contains(normalized) ??
                    false);
          }).toList();
    final filtered = searched.where((p) {
      return switch (_filter) {
        _PatientFilter.all => true,
        _PatientFilter.active => p.isActive,
        _PatientFilter.inactive => !p.isActive,
      };
    }).toList();
    final totalActive = patients.where((p) => p.isActive).length;
    final totalAll = patients.length;
    final alertCount =
        checkinMissingMap.length + (pendingReleaseIds?.length ?? 0);
    final isStaff = widget.role.isStaff;
    final showDemoEntry = widget.role == ProfileRole.psychologist &&
        profile != null &&
        !ref.watch(demoModeProvider);

    void doRefresh() => ref.read(patientsListProvider.notifier).refresh();

    // Psicóloga a partir de 768 px: a carteira em tabela.
    if (widget.role == ProfileRole.psychologist &&
        isDesktopAdminWidth(context)) {
      final sorted = _sorted(
        patients: filtered,
        pendingReleaseIds: pendingReleaseIds,
        checkinMissingMap: checkinMissingMap,
        dataCompletionMap: dataCompletionMap,
      );
      return DesktopPatientsView(
        totalActive: totalActive,
        totalAll: totalAll,
        alertCount: alertCount,
        showActions: profile != null && isStaff,
        onInvite: _invite,
        onNew: () => context.push(PatientRoutes.create(widget.role)),
        onDemo: showDemoEntry ? _openDemo : null,
        onRefresh: doRefresh,
        filters: [for (final f in _PatientFilter.values) f.label],
        filterIndex: _filter.index,
        onFilter: (i) => setState(() => _filter = _PatientFilter.values[i]),
        sorts: [for (final m in _SortMode.values) (m.icon, m.label)],
        sortIndex: _sortMode.index,
        onSort: (i) => setState(() => _sortMode = _SortMode.values[i]),
        searchController: _searchController,
        onSearch: (v) => setState(() => _query = v),
        onClearSearch: () {
          _searchController.clear();
          setState(() => _query = '');
        },
        onClearAll: _clearSearchAndFilters,
        loading: listState.isLoading,
        failed: !listState.isLoading && listState.hasError,
        hasPatients: patients.isNotEmpty,
        rows: [
          for (final patient in sorted.patients)
            DesktopPatientRow(
              patient: patient,
              attention: sorted.attentions[patient.id],
              checkinMissingDays: checkinMissingMap[patient.id],
              checkedInRecently: recentCheckins.contains(patient.id),
              completion: dataCompletionMap?[patient.id],
              onOpen: () => _openPatient(context, patient),
              onQuickAction: _quickActionFor(
                  context, patient, sorted.attentions[patient.id]),
            ),
        ],
      );
    }

    return AppCanopyScaffold(
      body: RefreshIndicator(
        onRefresh: () async => doRefresh(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // ── Header full-bleed (inclui status bar + nav embutida) ──────
            SliverAppHeader(
              header: _PatientsHeader(
                role: widget.role,
                totalActive: totalActive,
                totalAll: totalAll,
                alertCount: alertCount,
                showActions: profile != null && isStaff,
                onRefresh: doRefresh,
                onInvite: _invite,
                onNew: () => context.push(PatientRoutes.create(widget.role)),
              ),
            ),

            // ── Estados de carregamento / erro ───────────────────────────
            if (listState.isLoading)
              const SliverFillRemaining(
                child: Center(child: BrandLoader()),
              )
            else if (listState.hasError)
              SliverFillRemaining(
                child: ErrorStatePanel(
                  message:
                      'Não conseguimos carregar. Pode tentar de novo?',
                  onRetry: doRefresh,
                ),
              )
            else ...[
              // ── Busca + filtros ────────────────────────────────────────
              SliverToBoxAdapter(
                child: () {
                  final inner = Column(
                    children: [
                      SearchBar(
                        controller: _searchController,
                        hintText: 'Buscar por nome, e-mail ou psicólogo',
                        leading: const Icon(Icons.search),
                        trailing: [
                          if (_query.isNotEmpty)
                            IconButton(
                              tooltip: 'Limpar busca',
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(Icons.close),
                            ),
                        ],
                        onChanged: (v) => setState(() => _query = v),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            ..._PatientFilter.values.map((f) {
                              return FilterChip(
                                selected: _filter == f,
                                label: Text(f.label),
                                onSelected: (_) =>
                                    setState(() => _filter = f),
                              );
                            }),
                            const SizedBox(width: 4),
                            ..._SortMode.values.map((s) {
                              return FilterChip(
                                selected: _sortMode == s,
                                showCheckmark: false,
                                label: Text(s.label),
                                avatar: Icon(s.icon, size: 13),
                                onSelected: (_) =>
                                    setState(() => _sortMode = s),
                              );
                            }),
                            if (showDemoEntry)
                              ActionChip(
                                key: const Key('demo_entry'),
                                avatar: const Icon(Icons.science_outlined,
                                    size: 16),
                                label: const Text('Ver paciente de exemplo'),
                                onPressed: _openDemo,
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                  if (isWide) {
                    return ResponsiveContent(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.sm,
                        ),
                        child: inner,
                      ),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.md,
                      AppSpacing.sm,
                    ),
                    child: inner,
                  );
                }(),
              ),

              // ── Lista ou estado vazio ──────────────────────────────────
              if (patients.isEmpty)
                const SliverFillRemaining(
                  child: Center(
                    child: AppEmptyState(
                      icon: Icons.people_outline,
                      title: 'Nenhum paciente',
                      message: 'Nenhum paciente encontrado.\n'
                          'Toque em + para cadastrar o primeiro.',
                    ),
                  ),
                )
              else if (filtered.isEmpty)
                SliverFillRemaining(
                  child: Center(
                    child: AppEmptyState(
                      icon: Icons.search_off_outlined,
                      title: 'Nenhum resultado',
                      message:
                          'Nenhum paciente corresponde à busca ou aos filtros.',
                      action: TextButton.icon(
                        onPressed: _clearSearchAndFilters,
                        icon: const Icon(Icons.filter_alt_off_outlined),
                        label: const Text('Limpar busca e filtros'),
                      ),
                    ),
                  ),
                )
              else
                ...() {
                  final listSlivers = _flatSortedSlivers(
                    context: context,
                    patients: filtered,
                    pendingReleaseIds: pendingReleaseIds,
                    checkinMissingMap: checkinMissingMap,
                    recentCheckins: recentCheckins,
                    dataCompletionMap: dataCompletionMap,
                    showEmail: normalized.isNotEmpty,
                  );
                  if (isWide && listSlivers.isNotEmpty) {
                    return [
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xxxl,
                        ),
                        sliver: listSlivers.first,
                      ),
                    ];
                  }
                  return listSlivers;
                }(),

              const SliverToBoxAdapter(
                child: SizedBox(height: AppSpacing.xl),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _clearSearchAndFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _filter = _PatientFilter.all;
    });
  }

  /// Motivos de atenção e a lista na ordem do modo selecionado.
  ({List<Patient> patients, Map<String, PatientAttention> attentions}) _sorted({
    required List<Patient> patients,
    required Set<String>? pendingReleaseIds,
    required Map<String, int> checkinMissingMap,
    required Map<String, PatientDataCompletion>? dataCompletionMap,
  }) {
    final attentions = <String, PatientAttention>{};
    for (final p in patients) {
      final a = attentionFor(
        patient: p,
        hasPendingResultsRelease: pendingReleaseIds?.contains(p.id) ?? false,
        checkinMissingDays: checkinMissingMap[p.id],
        completion: dataCompletionMap?[p.id],
      );
      if (a != null) attentions[p.id] = a;
    }

    final sorted = [...patients];
    switch (_sortMode) {
      case _SortMode.alphabetical:
        sorted.sort(
          (a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()),
        );
      case _SortMode.lastAccess:
        sorted.sort((a, b) {
          final ma = checkinMissingMap[a.id] ?? 999;
          final mb = checkinMissingMap[b.id] ?? 999;
          if (ma != mb) return ma.compareTo(mb);
          return a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase());
        });
      case _SortMode.alerts:
        sorted.sort((a, b) {
          final aa = attentions[a.id];
          final ab = attentions[b.id];
          if (aa != null && ab == null) return -1;
          if (aa == null && ab != null) return 1;
          if (aa != null && ab != null) return aa.rank.compareTo(ab.rank);
          return a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase());
        });
    }

    return (patients: sorted, attentions: attentions);
  }

  void _openPatient(BuildContext context, Patient patient) =>
      context.push(PatientRoutes.detail(widget.role, patient.id));

  /// Ação direta do motivo; nulo quando a linha só leva à ficha.
  VoidCallback? _quickActionFor(
    BuildContext context,
    Patient patient,
    PatientAttention? attention,
  ) =>
      attention != null &&
              attention.kind.hasDirectAction &&
              widget.role == ProfileRole.psychologist
          ? () => _runQuickAction(context, patient, attention)
          : null;

  /// Ações do menu ⋮ para motivos sem ação direta (noCheckin, fewCheckins).
  List<({String label, IconData icon, VoidCallback onTap})>? _menuActionsFor(
    BuildContext context,
    Patient patient,
    PatientAttention? attention,
  ) {
    if (widget.role != ProfileRole.psychologist) return null;
    if (attention == null || attention.kind.hasDirectAction) return null;
    return [
      (
        label: 'Abrir ficha',
        icon: Icons.person_rounded,
        onTap: () => _openPatient(context, patient),
      ),
    ];
  }

  /// Lista plana ordenada pelo modo selecionado (sem agrupamentos).
  List<Widget> _flatSortedSlivers({
    required BuildContext context,
    required List<Patient> patients,
    required Set<String>? pendingReleaseIds,
    required Map<String, int> checkinMissingMap,
    required Set<String> recentCheckins,
    required Map<String, PatientDataCompletion>? dataCompletionMap,
    required bool showEmail,
  }) {
    final (patients: sorted, :attentions) = _sorted(
      patients: patients,
      pendingReleaseIds: pendingReleaseIds,
      checkinMissingMap: checkinMissingMap,
      dataCompletionMap: dataCompletionMap,
    );

    return [
      SliverList.builder(
        itemCount: sorted.length,
        itemBuilder: (context, i) {
          final patient = sorted[i];
          final attention = attentions[patient.id];
          return MotionReveal(
            delay: staggerDelay(i),
            child: PatientListTile(
              patient: patient,
              attention: attention,
              checkinMissingDays: checkinMissingMap[patient.id],
              checkedInRecently: recentCheckins.contains(patient.id),
              dataCompletion: dataCompletionMap?[patient.id],
              showEmail: showEmail,
              pendingInviteEmails: ref.watch(pendingInviteEmailsProvider),
              onQuickAction: _quickActionFor(context, patient, attention),
              menuItems: _menuActionsFor(context, patient, attention),
              onTap: () => _openPatient(context, patient),
            ),
          );
        },
      ),
    ];
  }

  /// Botão do motivo: leva direto para onde a coisa se resolve, em vez de
  /// jogar o psicólogo na ficha para ele procurar. Só é chamado para motivos
  /// com `hasDirectAction`.
  void _runQuickAction(
    BuildContext context,
    Patient patient,
    PatientAttention attention,
  ) {
    switch (attention.kind) {
      case PatientAttentionKind.pendingRelease:
        context.push(
          ResultRoutes.list(role: widget.role, patientId: patient.id),
        );
      case PatientAttentionKind.emptyData:
        context.push(
          InitialAssessmentRoutes.staff(
            role: widget.role,
            patientId: patient.id,
          ),
        );
      // Sem ação direta hoje: a linha mostra a seta e leva à ficha.
      case PatientAttentionKind.noCheckin:
      case PatientAttentionKind.fewCheckins:
        context.push(PatientRoutes.detail(widget.role, patient.id));
    }
  }
}

/// Cabeçalho de Pacientes: no celular, o [AppHeader] de seção; em telas
/// largas, a barra compacta.
class _PatientsHeader extends StatelessWidget implements AppHeaderSource {
  const _PatientsHeader({
    required this.role,
    required this.totalActive,
    required this.totalAll,
    required this.alertCount,
    required this.showActions,
    required this.onRefresh,
    required this.onInvite,
    required this.onNew,
  });

  final ProfileRole role;
  final int totalActive;
  final int totalAll;
  final int alertCount;
  final bool showActions;
  final VoidCallback onRefresh;
  final VoidCallback onInvite;
  final VoidCallback onNew;

  AppHeader _compose() => AppHeader(
        level: AppHeaderLevel.section,
        role: role,
        title: 'Pacientes',
        actions: [
          if (showActions) ...[
            AppHeaderAction(
              label: 'Convidar',
              icon: Icons.mark_email_unread_outlined,
              onPressed: onInvite,
            ),
            AppHeaderAction(
              label: 'Novo paciente',
              icon: Icons.person_add_outlined,
              onPressed: onNew,
            ),
          ],
          AppHeaderAction(
            label: 'Atualizar',
            icon: Icons.refresh_rounded,
            onPressed: onRefresh,
            inMenu: true,
          ),
        ],
        content: AppHeaderSummary(
          highlight: '$totalActive',
          text: ' pacientes ativos hoje',
          chips: [
            AppHeaderChip('Ativos', value: '$totalActive'),
            AppHeaderChip(
              'Alertas',
              value: alertCount > 0 ? '$alertCount' : '—',
            ),
            AppHeaderChip('Total', value: '$totalAll'),
          ],
        ),
      );

  @override
  AppHeader resolve(BuildContext context, WidgetRef ref) => _compose();

  @override
  Widget build(BuildContext context) =>
      AppBreakpoints.isWide(context) ? _buildCompact(context) : _compose();

  Widget _buildCompact(BuildContext context) {
    final theme = Theme.of(context);

    const gradient = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [Color(0xFF1B2D5B), Color(0xFF1E4D8C), Color(0xFF0D7A75)],
      stops: [0.0, 0.55, 1.0],
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        gradient: gradient,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E4D8C).withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'PACIENTES',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.55),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '$totalActive',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFF00D4C9),
                        height: 1,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'ativos · $totalAll total',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                    if (alertCount > 0) ...[
                      const SizedBox(width: AppSpacing.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFBBF24).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: const Color(0xFFFBBF24).withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          '$alertCount alertas',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFFFBBF24),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (showActions) ...[
            const SizedBox(width: AppSpacing.md),
            _GlassButton(
              onPressed: onInvite,
              icon: Icons.mark_email_unread_outlined,
              label: 'Convidar',
            ),
            const SizedBox(width: AppSpacing.xs),
            _GlassButton(
              onPressed: onNew,
              icon: Icons.person_add_outlined,
              label: 'Novo paciente',
              filled: true,
            ),
          ],
          const SizedBox(width: AppSpacing.xs),
          IconButton(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Atualizar',
          ),
        ],
      ),
    );
  }
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({
    required this.onPressed,
    required this.icon,
    required this.label,
    this.filled = false,
  });

  final VoidCallback onPressed;
  final IconData icon;
  final String label;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled
          ? AppColors.turquoise
          : Colors.white.withValues(alpha: 0.12),
      borderRadius: AppRadius.smAll,
      child: InkWell(
        onTap: onPressed,
        borderRadius: AppRadius.smAll,
        child: Container(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.sm,
            horizontal: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            borderRadius: AppRadius.smAll,
            border: filled
                ? null
                : Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

extension on ProfileRole {
  bool get isStaff => this == ProfileRole.psychologist;
}

enum _PatientFilter { active, inactive, all }

extension on _PatientFilter {
  String get label => switch (this) {
        _PatientFilter.active => 'Ativos',
        _PatientFilter.inactive => 'Inativos',
        _PatientFilter.all => 'Todos',
      };
}

enum _SortMode { alphabetical, lastAccess, alerts }

extension on _SortMode {
  String get label => switch (this) {
        _SortMode.alphabetical => 'A–Z',
        _SortMode.lastAccess => 'Último acesso',
        _SortMode.alerts => 'Alertas',
      };

  IconData get icon => switch (this) {
        _SortMode.alphabetical => Icons.sort_by_alpha_rounded,
        _SortMode.lastAccess => Icons.access_time_rounded,
        _SortMode.alerts => Icons.notifications_rounded,
      };
}
