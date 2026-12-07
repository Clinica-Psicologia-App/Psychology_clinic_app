import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/error_mapper.dart';
import '../../../core/theme/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/mental_map_theme_preference.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../auth/providers/auth_providers.dart';
import '../../daily_monitors/providers/daily_monitors_providers.dart';
import '../../profile/domain/profile_role.dart';
import '../../psychoeducation/domain/schema_library_card.dart';
import '../../psychoeducation/providers/psychoeducation_providers.dart';
import '../domain/mental_case_map.dart';
import '../domain/mental_map_data.dart';
import '../domain/mental_map_tree.dart';
import '../domain/mental_map_tree_builder.dart';
import '../providers/mental_map_providers.dart';
import 'mental_map_clinical_summary_page.dart';
import 'mental_map_navigation_targets.dart';
import 'mental_map_node_state.dart';
import 'mental_map_routes.dart';
import 'widgets/constellation/constellation_stage.dart';
import 'widgets/glass/map_night.dart';
import 'widgets/map_entry_state.dart';
import 'widgets/mental_map_formulation_widgets.dart'
    show MentalMapFormulationTab;
import 'widgets/mental_map_side_panel.dart';
import 'widgets/mental_map_widgets.dart';
import 'widgets/presentation_mode_shell.dart';

/// Ícones da barra de status: claros sobre o mapa escuro, escuros sobre o
/// claro (carga, erro e mapa pronto).
SystemUiOverlayStyle _statusStyle({required bool darkSurface}) =>
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness:
          darkSurface ? Brightness.light : Brightness.dark,
      statusBarBrightness: darkSurface ? Brightness.dark : Brightness.light,
    );

/// Falha ao atualizar com o mapa anterior na tela (paciente e equipe).
ConstellationNotice _refreshNotice(VoidCallback retry) => ConstellationNotice(
      message: 'Não foi possível atualizar o mapa',
      actionLabel: 'Tentar de novo',
      onAction: retry,
    );

/// Aparência do mapa: a escolha da conta. Sem escolha, a equipe fica no azul
/// escuro e o paciente segue o tema do app.
MapPalette _palette(BuildContext context, WidgetRef ref,
    {required bool patientView}) {
  final choice = ref.watch(visualThemeProvider);
  final dark = choice != null
      ? choice == Brightness.dark
      : !patientView || Theme.of(context).brightness == Brightness.dark;
  return MapPalette.of(dark: dark);
}

/// Cor da página, sob a barra de gestos. Sem escolha segue o tema do app, como
/// sempre; com escolha acompanha o mapa.
Color _baseColor(BuildContext context, WidgetRef ref, MapPalette palette) =>
    ref.watch(visualThemeProvider) != null
        ? palette.base
        : MapPalette.of(dark: Theme.of(context).brightness == Brightness.dark)
            .base;

/// Botão sol/lua: mostra o tema em uso e troca para o outro.
ConstellationTopAction _themeAction(WidgetRef ref, bool dark) =>
    ConstellationTopAction(
      icon: dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
      label: 'Tema do mapa: ${dark ? 'escuro' : 'claro'}',
      onTap: () => ref
          .read(visualThemeProvider.notifier)
          .choose(dark ? Brightness.light : Brightness.dark),
    );

/// Mapa da paciente: só recebe o recorte [PatientMentalMapView].
class PatientMentalMapPage extends ConsumerWidget {
  const PatientMentalMapPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void retry() {
      ref.invalidate(myPatientIdProvider);
      refreshPatientMentalMap(ref);
    }

    final async = ref.watch(patientMentalMapViewProvider);
    // Acesso negado numa atualização: o mapa anterior sai da tela.
    if (async.error case final MapAccessDenied denied) {
      return MentalMapRefusedPage(
        title: 'Mapa mental',
        loading: denied.retrying,
        message: userMessageForCode(denied.code),
        onRetry: retry,
      );
    }

    final palette = _palette(context, ref, patientView: true);
    return MapLook(
      palette: palette,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: _statusStyle(darkSurface: palette.dark),
        child: AppCanopyScaffold(
          safeAreaBottom: false,
          backgroundColor: _baseColor(context, ref, palette),
          body: MapEntryGate<PatientMentalMapView>(
            async: async,
            patientView: true,
            onRetry: retry,
            builder: (context, view) => RefreshIndicator(
              onRefresh: () => refreshPatientMentalMap(ref),
              child: _MentalMapBody(
                tree: view.tree,
                center: view.center,
                role: ProfileRole.patient,
                themeAction: _themeAction(ref, palette.dark),
                notice: view.refreshFailed ? _refreshNotice(retry) : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StaffPatientMentalMapPage extends ConsumerWidget {
  const StaffPatientMentalMapPage({
    super.key,
    required this.role,
    required this.patientId,
  });

  final ProfileRole role;
  final String patientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // O papel da rota não basta: é da equipe e é o mesmo de quem está logado.
    // Sem isso o dado nem é pedido.
    final auth = ref.watch(authControllerProvider);
    if (role == ProfileRole.patient || auth.valueOrNull?.role != role) {
      return MentalMapRefusedPage(title: 'Mapa mental', loading: auth.isLoading);
    }

    final ctx = StaffMentalMapContext(role: role, patientId: patientId);
    void retry() => ref.invalidate(staffMentalMapProvider(ctx));
    // Acesso negado numa atualização: o mapa anterior sai da tela.
    final denied = ref.watch(staffMapDenialProvider(ctx));
    final mapAsync = ref.watch(staffMentalMapProvider(ctx));
    if (denied != null) {
      return MentalMapRefusedPage(
        title: 'Mapa mental',
        loading: mapAsync.isLoading,
        message: userMessageForCode(denied),
        onRetry: retry,
      );
    }
    // Com mapa anterior a falha não some: a tela avisa.
    final refreshFailed =
        mapAsync.hasValue && mapAsync.hasError && !mapAsync.isLoading;

    final palette = _palette(context, ref, patientView: false);
    final showPresent = role == ProfileRole.psychologist ||
        role == ProfileRole.platformAdmin;

    final mapGate = MapEntryGate<MentalMapData>(
      async: mapAsync,
      patientView: role == ProfileRole.patient,
      onRetry: retry,
      builder: (context, data) => RefreshIndicator(
        onRefresh: () async {
          retry();
          try {
            await ref.read(staffMentalMapProvider(ctx).future);
          } catch (_) {
            // quem conta a falha é o aviso do mapa
          }
        },
        child: _MentalMapBody(
          tree: buildMentalMapTree(data, role: role),
          center: data.caseMap.center,
          caseNodes: data.caseMap.allNodes,
          badges: [
            ConstellationBadge(
                data.hasRelevantData ? 'Em construção' : 'Inicial'),
            ConstellationBadge(
                '${data.questionnaires.length} questionário(s)'),
            ConstellationBadge(
                '${data.therapyPlan.activeGoals.length} meta(s)'),
          ],
          role: role,
          patientId: patientId,
          themeAction: _themeAction(ref, palette.dark),
          notice: refreshFailed ? _refreshNotice(retry) : null,
          presentWidget: showPresent
              ? _buildPresentFab(context, ref, data, role, palette)
              : null,
        ),
      ),
    );

    return MapLook(
      palette: palette,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: _statusStyle(darkSurface: palette.dark),
        child: AppCanopyScaffold(
          safeAreaBottom: false,
          backgroundColor: _baseColor(context, ref, palette),
          body: mapGate,
        ),
      ),
    );
  }

  Widget _buildPresentFab(BuildContext context, WidgetRef ref, MentalMapData data,
      ProfileRole role, MapPalette palette) {
    final center = data.caseMap.center;
    final tree = buildMentalMapTree(data, role: role);
    final caseNodes = data.caseMap.allNodes;
    final badges = [
      ConstellationBadge(data.hasRelevantData ? 'Em construção' : 'Inicial'),
      ConstellationBadge('${data.questionnaires.length} questionário(s)'),
      ConstellationBadge('${data.therapyPlan.activeGoals.length} meta(s)'),
    ];
    final themeAct = _themeAction(ref, palette.dark);

    return FilledButton.tonal(
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (ctx) => PresentationModeShell(
            builder: (ctx2, hide) {
              final c = hide ? _maskedCenter(center) : center;
              final title = hide ? 'Paciente' : center.patientName;
              return ColoredBox(
                color: _baseColor(
                    ctx2, ref, MapLook.resolve(ctx2, patient: false)),
                child: ListView(
                  padding: EdgeInsets.zero,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    MentalMapConstellationStage(
                      center: c,
                      nodes: _buildHubNodesFrom(
                        context: ctx2,
                        tree: tree,
                        caseNodes: caseNodes,
                        role: role,
                      ),
                      tree: tree,
                      onAction: (_) {},
                      patientView: false,
                      title: title,
                      badges: badges,
                      layer: null,
                      onLayerChanged: (_) {},
                      topAction: null,
                      themeAction: themeAct,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.present_to_all_outlined, size: 18),
          SizedBox(width: 6),
          Text('Apresentar'),
        ],
      ),
    );
  }
}

MentalCaseMapCenter _maskedCenter(MentalCaseMapCenter c) =>
    MentalCaseMapCenter(
      patientName: 'Paciente',
      initials: 'P',
      activeProblemsLabel: c.activeProblemsLabel,
      activeGoalsLabel: c.activeGoalsLabel,
      lastCheckInLabel: c.lastCheckInLabel,
      avatarType: MentalCaseMapAvatarType.initials,
      avatarConfig: null,
    );

/// Builds the 9 hub node circles from tree + case data, shared between the
/// main view and the presentation view.
List<MentalMapHubNodeData> _buildHubNodesFrom({
  required BuildContext context,
  required MentalMapTreeNode tree,
  required List<MentalCaseMapNode> caseNodes,
  required ProfileRole role,
}) {
  final colors = Theme.of(context).colorScheme;
  return tree.children.map((circle) {
    final node = caseNodes.where((n) => n.id == circle.id).firstOrNull;
    final filled = !circle.isPending;
    var state = MentalMapNodeVisualState.pending;
    if (filled) {
      state = node == null
          ? MentalMapNodeVisualState.filled
          : resolveMentalMapNodeVisualState(node);
      if (state == MentalMapNodeVisualState.pending) {
        state = MentalMapNodeVisualState.filled;
      }
    }

    final icon = switch (circle.id) {
      'schemas' => Icons.psychology_outlined,
      'modes' => Icons.self_improvement_outlined,
      'problems' => Icons.assignment_late_outlined,
      'personality' => Icons.psychology_alt_outlined,
      'attachment' => Icons.favorite_border,
      'coping' => Icons.shield_outlined,
      'parental' => Icons.family_restroom_outlined,
      'goals' => Icons.flag_outlined,
      'history' => Icons.timeline_outlined,
      _ => Icons.hub_outlined,
    };

    final accentColor = switch (circle.id) {
      'schemas' => colors.primary,
      'modes' => colors.tertiary,
      'problems' => AppColors.blue,
      'personality' => AppColors.purple,
      'attachment' => colors.primary,
      'coping' => colors.secondary,
      'parental' => colors.tertiary,
      'goals' => colors.secondary,
      'history' => colors.primary,
      _ => colors.primary,
    };

    final severityColor = role != ProfileRole.patient &&
            filled &&
            node != null &&
            node.isFilled &&
            circle.id != 'problems' &&
            circle.id != 'personality'
        ? (() {
            final severity = mapSeverityOf(node.aggregateSeverityColorKey);
            return severity.hasSeverity ? severity.color : accentColor;
          })()
        : null;

    return MentalMapHubNodeData(
      id: circle.id,
      title: circle.label,
      subtitle: !filled
          ? mentalMapNodeStateLabel(state)
          : (node != null && node.isFilled
              ? node.shortLabel
              : mentalMapNodeStateLabel(state)),
      items: [for (final child in circle.children) child.label],
      emptyLabel: node?.emptyLabel ?? '',
      icon: icon,
      accentColor: accentColor,
      severityColor: severityColor,
      isFilled: filled,
      visualState: state,
    );
  }).toList(growable: false);
}

/// O mapa inteiro é o palco: nada abaixo dele (puxar para atualizar continua).
class _MentalMapBody extends ConsumerStatefulWidget {
  const _MentalMapBody({
    required this.tree,
    required this.center,
    required this.role,
    required this.themeAction,
    this.caseNodes = const [],
    this.badges = const [],
    this.patientId,
    this.notice,
    this.presentWidget,
  });

  final MentalMapTreeNode tree;
  final MentalCaseMapCenter center;

  /// Só da equipe: cor de severidade e texto curto de estado dos círculos.
  final List<MentalCaseMapNode> caseNodes;
  final List<ConstellationBadge> badges;
  final ProfileRole role;
  final String? patientId;
  final ConstellationNotice? notice;
  final Widget? presentWidget;
  final ConstellationTopAction themeAction;

  @override
  ConsumerState<_MentalMapBody> createState() => _MentalMapBodyState();
}

class _MentalMapBodyState extends ConsumerState<_MentalMapBody> {
  bool _opening = false;

  /// Camada em destaque (null = todas).
  MentalMapFormulationTab? _layer;

  ProfileRole get role => widget.role;
  String? get patientId => widget.patientId;

  @override
  Widget build(BuildContext context) {
    final patientView = role == ProfileRole.patient;
    final base = _baseColor(
        context, ref, MapLook.resolve(context, patient: patientView));
    final stageWidget = MentalMapConstellationStage(
      center: widget.center,
      nodes: _buildHubNodes(context),
      tree: widget.tree,
      onAction: _openAction,
      patientView: patientView,
      title: widget.center.patientName,
      badges: widget.badges,
      layer: _layer,
      onLayerChanged: (l) => setState(() => _layer = l),
      topAction: _topAction(context),
      themeAction: widget.themeAction,
      presentWidget: widget.presentWidget,
      notice: widget.notice,
    );
    Widget stage([Widget? below]) => ColoredBox(
          color: base,
          child: ListView(
            padding: EdgeInsets.zero,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [stageWidget, if (below != null) below],
          ),
        );
    // >= 1024 px, só a psicóloga: o painel "Visão integrada" ao lado do
    // palco (ou, se a área for estreita, em faixa embaixo dele). Fora daqui
    // (celular, paciente, modo apresentação) nada muda.
    if (role == ProfileRole.psychologist && AppBreakpoints.isWide(context)) {
      final palette = MapLook.resolve(context, patient: false);
      return LayoutBuilder(builder: (context, box) {
        final side = box.maxWidth >= 960;
        final panel = MentalMapSidePanel(
          palette: palette,
          center: widget.center,
          nodes: _buildHubNodes(context),
          compact: !side,
        );
        if (!side) {
          return KeyedSubtree(
              key: const Key('mapa_wide_faixa'), child: stage(panel));
        }
        return Row(
          key: const Key('mapa_wide_layout'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [Expanded(child: stage()), panel],
        );
      });
    }
    return stage();
  }

  /// Psicóloga: síntese clínica (com o aviso). Paciente: o mesmo aviso no "i".
  ConstellationTopAction? _topAction(BuildContext context) {
    final id = patientId;
    return switch (role) {
      ProfileRole.psychologist when id != null => ConstellationTopAction(
          icon: Icons.psychology_alt_outlined,
          label: MentalMapClinicalSummaryPage.title,
          onTap: () => context.push(
              MentalMapRoutes.staffClinicalSummary(role: role, patientId: id)),
        ),
      ProfileRole.patient => ConstellationTopAction(
          icon: Icons.info_outline_rounded,
          label: 'Visão integrada',
          onTap: () => showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            isScrollControlled: true,
            builder: (_) => const SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                    AppSpacing.md, 0, AppSpacing.md, AppSpacing.lg),
                child: MentalMapDisclaimerBanner(),
              ),
            ),
          ),
        ),
      _ => null,
    };
  }

  List<MentalMapHubNodeData> _buildHubNodes(BuildContext context) =>
      _buildHubNodesFrom(
        context: context,
        tree: widget.tree,
        caseNodes: widget.caseNodes,
        role: role,
      );

  /// Toque numa ponta da árvore: abre o destino que já existe no app.
  Future<void> _openAction(MentalMapTreeAction action) async {
    if (_opening) return;
    _opening = true;
    try {
      final router = GoRouter.of(context);
      String? path;
      final library = switch (action.type) {
        MentalMapTreeActionType.schemaCard => kSchemaLibraryNumber,
        MentalMapTreeActionType.transformLibrary => 9,
        _ => null,
      };
      if (library != null) {
        // Sem a biblioteca publicada (ou se a jornada falhar), a geral.
        String? moduleId;
        try {
          final modules = await ref.read(psychoeducationJourneyProvider.future);
          moduleId = modules.where((m) => m.number == library).firstOrNull?.id;
        } catch (_) {
          moduleId = null;
        }
        path = MentalMapNavigationTargets.library(
          role: role,
          moduleId: moduleId,
          card: schemaLibraryCardNumber(action.schemaCode),
        );
      } else {
        path = MentalMapNavigationTargets.treeAction(
          role: role,
          patientId: patientId,
          action: action,
        );
      }
      if (mounted && path != null) router.push(path);
    } finally {
      _opening = false;
    }
  }
}
