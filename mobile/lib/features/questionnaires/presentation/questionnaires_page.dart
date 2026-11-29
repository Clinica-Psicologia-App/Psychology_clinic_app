import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../core/config/env_config.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_page_header.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/async_state_body.dart';
import '../../clinical_dashboard/presentation/widgets/clinical_dashboard_widgets.dart';
import '../../clinical_dashboard/providers/clinical_dashboard_providers.dart';
import '../../coach/domain/coach_step.dart';
import '../../coach/domain/coach_tour.dart';
import '../../coach/providers/coach_providers.dart';
import '../../patients/presentation/widgets/results_release_card.dart';
import '../../patients/providers/patients_providers.dart';
import '../../profile/domain/profile_role.dart';
import '../../results/presentation/result_routes.dart';
import '../domain/questionnaire.dart';
import '../providers/questionnaires_providers.dart';
import 'questionnaire_route_helpers.dart';
import 'questionnaire_routes.dart';
import 'widgets/questionnaire_list_tile.dart';
import '../../../shared/widgets/brand_loading.dart';
import '../../patients/presentation/releases/releases_actions.dart';
import '../../patients/presentation/releases/releases_summary.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';

class QuestionnairesPage extends ConsumerStatefulWidget {
  const QuestionnairesPage({
    super.key,
    required this.role,
    this.patientId,
    this.attachmentOnly = false,
  });

  final ProfileRole role;
  final String? patientId;

  /// `true` → mostra só instrumentos de apego; `false` → exclui apego (esquemas YP/YSQ etc.).
  final bool attachmentOnly;

  @override
  ConsumerState<QuestionnairesPage> createState() => _QuestionnairesPageState();
}

class _QuestionnairesPageState extends ConsumerState<QuestionnairesPage> {
  String? _resolvedPatientId;
  final _tabBarKey = GlobalKey();
  bool _tourRequested = false;

  QuestionnaireListContext get _listContext => QuestionnaireListContext(
        role: widget.role,
        patientId: widget.patientId,
      );

  CoachTour _esquemasTour() => CoachTour(
        id: 'tour_esquemas_paciente',
        steps: [
          CoachStep(
            id: 'abas',
            text:
                'Esta é a central clínica do paciente, organizada em três abas.',
            pose: MascotPose.wave,
            targetKey: _tabBarKey,
          ),
          const CoachStep(
            id: 'o-que-tem',
            text:
                'Panorama traz a visão geral; Esquemas, os instrumentos; Histórico, as aplicações concluídas.',
            pose: MascotPose.point,
          ),
          const CoachStep(
            id: 'liberar-dashboard',
            text:
                'Na aba Esquemas você libera um instrumento para o paciente e toca nele para ver o dashboard individual. Bom trabalho!',
            pose: MascotPose.celebrate,
          ),
        ],
      );

  Future<void> _startTour({bool force = false}) async {
    if (!mounted) return;
    await ref
        .read(coachControllerProvider.notifier)
        .startTour(context, _esquemasTour(), force: force);
  }

  @override
  Widget build(BuildContext context) {
    final patientIdAsync =
        ref.watch(questionnairePatientIdProvider(_listContext));

    // Paciente usa AppCanopyScaffold; psicólogo usa AppCanopyScaffold com
    // header teal imersivo.
    if (widget.role == ProfileRole.patient) {
      return patientIdAsync.when(
        loading: () => const PatientHeaderState(
          title: 'Questionários',
          wide: AppCanopyScaffold(body: Center(child: BrandLoader())),
          body: Center(child: BrandLoader()),
        ),
        error: (e, _) => const PatientHeaderState(
          title: 'Questionários',
          wide: AppScaffold(
            title: 'Questionários',
            accent: AppColors.blue,
            body: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Não foi possível identificar o paciente.'),
              ),
            ),
          ),
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('Não foi possível identificar o paciente.'),
            ),
          ),
        ),
        data: (patientId) {
          _resolvedPatientId = patientId;
          return AppCanopyScaffold(
            body: AppHeaderScroll(
              header: PatientContextHeader(
                patientId: patientId,
                pageTitle: 'Questionários',
                role: ProfileRole.patient,
              ),
              body: _buildInstrumentsList(patientId, includeHeader: true),
            ),
          );
        },
      );
    }

    // Carregando e erro mantêm o cabeçalho.
    Widget state(Widget child) => PatientHeaderState(
      title: widget.attachmentOnly ? 'Apego' : 'Esquemas',
      role: widget.role,
      wide: AppCanopyScaffold(body: child),
      body: child,
    );
    return patientIdAsync.when(
      loading: () => state(const BrandLoader()),
      error: (e, _) => state(
        const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Não foi possível identificar o paciente.'),
          ),
        ),
      ),
      data: (patientId) {
        _resolvedPatientId = patientId;
        if (!_tourRequested) {
          _tourRequested = true;
          WidgetsBinding.instance.addPostFrameCallback((_) => _startTour());
        }
        return AppCanopyScaffold(
          body: widget.attachmentOnly
              ? _buildAttachmentView(patientId)
              : _buildStaffTabs(patientId),
        );
      },
    );
  }

  // ── Visão do psicólogo: modo Apego (sem abas, só lista filtrada) ─────────
  Widget _buildAttachmentView(String patientId) {
    return AppHeaderScroll(
      header: PatientContextHeader(
        patientId: patientId,
        pageTitle: 'Apego',
        role: widget.role,
      ),
      body: _buildInstrumentsList(patientId, includeHeader: false),
    );
  }

  // ── Visão do psicólogo: abas Panorama · Esquemas · Histórico ──────────────
  Widget _buildStaffTabs(String patientId) {
    return DefaultTabController(
      length: 3,
      child: AppHeaderScroll(
        header: PatientContextHeader(
          patientId: patientId,
          pageTitle: 'Esquemas',
          role: widget.role,
          actions: [
            PatientHeaderActionBtn(
              icon: Icons.help_outline_rounded,
              label: 'Tour',
              onTap: () => _startTour(force: true),
            ),
          ],
        ),
        body: Column(
          children: [
            Material(
              key: _tabBarKey,
              color: Theme.of(context).colorScheme.surface,
              child: const TabBar(
                tabs: [
                  Tab(text: 'Panorama'),
                  Tab(text: 'Esquemas'),
                  Tab(text: 'Histórico'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildPanorama(patientId),
                  _buildInstrumentsList(patientId, includeHeader: false),
                  _buildHistorico(patientId),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Panorama = a antiga dashboard clínica consolidada + liberação de resultados.
  Widget _buildPanorama(String patientId) {
    final ctx =
        StaffClinicalDashboardContext(role: widget.role, patientId: patientId);
    final async = ref.watch(staffClinicalDashboardProvider(ctx));
    return async.when(
      loading: () => const BrandLoader(),
      error: (e, _) =>
          _dashError(() => ref.invalidate(staffClinicalDashboardProvider(ctx))),
      data: (data) {
        final sections = <Widget>[
          PendingResultsReleaseBanner(
            patientId: patientId,
            structuredResultCount: data.caseSummary.structuredResultCount,
          ),
          ClinicalExecutiveHeader(summary: data.caseSummary),
          ClinicalDashboardCalloutsSection(callouts: data.callouts),
          ClinicalPriorityGrid(summary: data.caseSummary),
          ClinicalRecentSignalsCard(summary: data.caseSummary),
          if (data.hasConsolidatedSchemas)
            ConsolidatedSchemaProfileCard(
              data: data,
              isStaff: true,
              onActivationChanged: () =>
                  ref.invalidate(staffClinicalDashboardProvider(ctx)),
            ),
          ResultsReleaseCard(patientId: patientId),
        ];
        return RefreshIndicator(
          onRefresh: () async =>
              ref.invalidate(staffClinicalDashboardProvider(ctx)),
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xxxl),
            itemCount: sections.length,
            itemBuilder: (context, i) => MotionReveal(
              delay: staggerDelay(i),
              child: sections[i],
            ),
          ),
        );
      },
    );
  }

  // Histórico = as últimas aplicações estruturadas concluídas.
  Widget _buildHistorico(String patientId) {
    final ctx =
        StaffClinicalDashboardContext(role: widget.role, patientId: patientId);
    final async = ref.watch(staffClinicalDashboardProvider(ctx));
    final loc = MaterialLocalizations.of(context);
    return async.when(
      loading: () => const BrandLoader(),
      error: (e, _) =>
          _dashError(() => ref.invalidate(staffClinicalDashboardProvider(ctx))),
      data: (data) => ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xxxl),
        children: [
          ClinicalDashboardHistoryCard(
            historyTiles: data.history.map((entry) {
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  entry.hasResults
                      ? Icons.check_circle_outline
                      : Icons.hourglass_empty,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(entry.questionnaireName),
                subtitle: Text([
                  entry.questionnaireCode,
                  if (entry.completedAt != null)
                    loc.formatFullDate(entry.completedAt!.toLocal()),
                  entry.hasResults ? 'Com resultados' : 'Sem resultados',
                ].join(' · ')),
                trailing: IconButton(
                  icon: const Icon(Icons.chevron_right),
                  tooltip: 'Ver resposta',
                  onPressed: () => context.push(
                    ResultRoutes.detail(
                      role: widget.role,
                      patientId: patientId,
                      responseId: entry.responseId,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _dashError(VoidCallback onRetry) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Não foi possível carregar o painel.'),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(
                  onPressed: onRetry, child: const Text('Tentar de novo')),
            ],
          ),
        ),
      );

  // ── Lista de instrumentos (esquemas) — paciente ou aba "Esquemas" ─────────
  Widget _buildInstrumentsList(String patientId,
      {required bool includeHeader}) {
    final listAsync = ref.watch(questionnairesListProvider(_listContext));
    final statusMap = ref
            .watch(questionnairePatientStatusProvider(patientId))
            .valueOrNull ??
        {};
    final isStaff = widget.role != ProfileRole.patient;
    final releasedIds = isStaff
        ? (ref.watch(patientAssignmentIdsProvider(patientId)).valueOrNull ??
            const <String>{})
        : const <String>{};
    final staffPatientHeader = widget.patientId != null
        ? ref.watch(patientDetailProvider(patientId))
        : null;

    return AsyncStateBody<List<Questionnaire>>(
      asyncValue: listAsync,
      onRetry: () => ref.invalidate(questionnairesListProvider(_listContext)),
      emptyMessage: isStaff
          ? 'Nenhum instrumento habilitado para você.'
          : 'Nenhum questionário disponível no momento.',
      emptyIcon: Icons.assignment_outlined,
      dataBuilder: (allItems) {
        // Para o psicólogo, o filtro separa a aba "Apego" da aba "Esquemas".
        // Para o paciente, não há rota com extra:'attachment' — ele acessa
        // um único ponto de entrada e deve ver TODOS os questionários liberados.
        final items = !isStaff
            ? allItems
            : widget.attachmentOnly
                ? allItems.where((q) => q.isAttachmentStyles).toList()
                : allItems.where((q) => !q.isAttachmentStyles).toList();
        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(questionnairesListProvider(_listContext));
            ref.invalidate(questionnairePatientStatusProvider(patientId));
            if (isStaff) ref.invalidate(patientAssignmentIdsProvider(patientId));
            await ref.read(questionnairesListProvider(_listContext).future);
          },
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xxxl),
            itemCount: items.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                if (!isStaff && includeHeader) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                    child: _QuestionnairesHeader(
                      role: widget.role,
                      staffPatientHeader: staffPatientHeader,
                      availableCount: items.length,
                    ),
                  );
                }
                return const Padding(
                  padding: EdgeInsets.only(bottom: AppSpacing.sm),
                  child: AppSectionHeader(
                    title: 'Esquemas do paciente',
                    subtitle:
                        'Toque em um esquema para ver o dashboard individual. Use "Liberar" para o paciente poder responder.',
                  ),
                );
              }

              final q = items[index - 1];
              final canApply = q.canStart(
                allowUnvalidated: EnvConfig.allowsUnvalidatedInstruments,
              );
              return MotionReveal(
                delay: staggerDelay(index - 1),
                child: QuestionnaireListTile(
                  questionnaire: q,
                  enabled: isStaff || canApply,
                  showStaffDetails: isStaff,
                  patientStatus: statusMap[q.id],
                  onTap: (isStaff || canApply)
                      ? () => _onQuestionnaireTap(q, patientId)
                      : null,
                  footer: isStaff
                      ? _ReleaseToggle(
                          patientId: patientId,
                          questionnaire: q,
                          released: releasedIds.contains(q.id),
                        )
                      : null,
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _onQuestionnaireTap(
      Questionnaire questionnaire, String patientId) async {
    // Psicólogo: clicar abre o dashboard individual do instrumento (de onde
    // ele também aplica). Paciente: abre a introdução para responder.
    if (widget.role != ProfileRole.patient) {
      await context.push(
        QuestionnaireRoutes.instrumentDashboard(
          role: widget.role,
          patientId: widget.patientId ?? _resolvedPatientId,
        ),
        extra: questionnaire,
      );
      if (mounted) {
        ref.invalidate(questionnairePatientStatusProvider(patientId));
        ref.invalidate(patientAssignmentIdsProvider(patientId));
      }
      return;
    }

    await context.push(
      QuestionnaireRoutes.intro(
        role: widget.role,
        patientId: widget.patientId ?? _resolvedPatientId,
      ),
      extra: QuestionnaireIntroArgs(
        questionnaire: questionnaire,
        patientId: patientId,
      ),
    );

    if (mounted) {
      ref.invalidate(questionnairePatientStatusProvider(patientId));
    }
  }
}

/// Controle de liberação por paciente (visão do psicólogo): libera/revoga a
/// atribuição do questionário, sempre com a confirmação da tela Liberações.
/// Só o que estiver "Liberado" aparece para o paciente responder.
class _ReleaseToggle extends ConsumerStatefulWidget {
  const _ReleaseToggle({
    required this.patientId,
    required this.questionnaire,
    required this.released,
  });

  final String patientId;
  final Questionnaire questionnaire;
  final bool released;

  @override
  ConsumerState<_ReleaseToggle> createState() => _ReleaseToggleState();
}

class _ReleaseToggleState extends ConsumerState<_ReleaseToggle> {
  bool _busy = false;

  /// Há uma confirmação aberta ou uma gravação em andamento.
  bool _pending = false;

  Future<void> _toggle() async {
    if (_pending) return;
    _pending = true;
    // A lista pode se refazer durante a gravação; o aviso não depende dela.
    final messenger = ScaffoldMessenger.of(context);
    final notice = await confirmAndApply(
      context,
      patientId: widget.patientId,
      kind: ReleaseKind.questionnaires,
      item: ReleaseItem(
        id: widget.questionnaire.id,
        title: widget.questionnaire.name,
        released: widget.released,
      ),
      onConfirmed: () {
        if (mounted) setState(() => _busy = true);
      },
    );
    _pending = false;
    if (notice != null && messenger.mounted) {
      messenger.showSnackBar(SnackBar(
        content: Text(notice.message),
        backgroundColor: notice.failed ? AppColors.error : null,
      ));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final spinner = const SizedBox(
      width: 16,
      height: 16,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: widget.released
          ? FilledButton.tonalIcon(
              onPressed: _busy ? null : _toggle,
              icon: _busy
                  ? spinner
                  : const Icon(Icons.check_circle, size: 18),
              label: const Text('Liberado'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.successContainer,
                foregroundColor: AppColors.onSuccessContainer,
                visualDensity: VisualDensity.compact,
              ),
            )
          : OutlinedButton.icon(
              onPressed: _busy ? null : _toggle,
              icon: _busy ? spinner : const Icon(Icons.add, size: 18),
              label: const Text('Liberar'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.blue,
                visualDensity: VisualDensity.compact,
              ),
            ),
    );
  }
}


// ---------------------------------------------------------------------------
// Header da visão do paciente (inalterado)
// ---------------------------------------------------------------------------

class _QuestionnairesHeader extends StatelessWidget {
  const _QuestionnairesHeader({
    required this.role,
    required this.staffPatientHeader,
    required this.availableCount,
  });

  final ProfileRole role;
  final AsyncValue<dynamic>? staffPatientHeader;
  final int availableCount;

  @override
  Widget build(BuildContext context) {
    if (role == ProfileRole.patient) {
      return AppPageHeader(
        titleInHeader: true,
        title: 'Questionários',
        subtitle:
            'Aqui você encontra os questionários disponibilizados pelo seu psicólogo. Suas respostas ajudam a compreender melhor suas experiências e contribuem para o acompanhamento do seu processo terapêutico.',
        icon: Icons.assignment_outlined,
        metadata: [
          Chip(label: Text('$availableCount disponíveis')),
        ],
      );
    }

    if (staffPatientHeader == null) {
      return AppPageHeader(
        title: 'Questionários do paciente',
        subtitle:
            'Acompanhe instrumentos disponíveis, status de resposta e detalhes de aplicação.',
        icon: Icons.assignment_outlined,
        metadata: [
          Chip(label: Text('$availableCount instrumentos')),
        ],
      );
    }

    return staffPatientHeader!.when(
      data: (patient) => AppPageHeader(
        title: 'Questionários do paciente',
        subtitle: patient != null
            ? 'Instrumentos disponíveis para ${patient.fullName}.'
            : 'Instrumentos disponíveis para este paciente.',
        icon: Icons.assignment_outlined,
        metadata: [
          Chip(label: Text('$availableCount instrumentos')),
        ],
      ),
      loading: () => const LinearProgressIndicator(),
      error: (_, __) => AppPageHeader(
        title: 'Questionários do paciente',
        subtitle:
            'Acompanhe instrumentos disponíveis, status de resposta e detalhes de aplicação.',
        icon: Icons.assignment_outlined,
        metadata: [
          Chip(label: Text('$availableCount instrumentos')),
        ],
      ),
    );
  }
}
