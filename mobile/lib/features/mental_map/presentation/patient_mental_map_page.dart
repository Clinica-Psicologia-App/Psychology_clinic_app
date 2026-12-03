import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_severity.dart';
import '../../../core/theme/app_spacing.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../daily_monitors/providers/daily_monitors_providers.dart';
import '../../profile/domain/profile_role.dart';

import '../domain/mental_map_check_in_summary.dart';
import '../domain/mental_map_data.dart';
import '../domain/mental_map_hub_builder.dart';
import '../../personality_assessment/presentation/personality_assessment_routes.dart';
import '../../psychoeducation/presentation/schema_card_link.dart';
import '../../psychoeducation/presentation/transformar_library_link.dart';
import '../providers/mental_map_providers.dart';
import 'mental_map_navigation_targets.dart';
import 'mental_map_node_state.dart';
import 'widgets/constellation/constellation_stage.dart';
import 'widgets/glass/map_night.dart';
import 'widgets/map_entry_state.dart';
import 'widgets/mental_map_formulation_widgets.dart';
import 'widgets/mental_map_widgets.dart';

/// Cor da base do mapa (a mesma do fundo da página): o mapa vai até a borda
/// inferior, sob a barra de gestos, sem faixa do fundo padrão das telas.
Color _mapBaseColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? kMapNavy
        : const Color(0xFFEFF6FF);

/// Ícones da barra de status: claros sobre o mapa escuro, escuros sobre o
/// claro (carga, erro e mapa pronto).
SystemUiOverlayStyle _statusStyle({required bool darkSurface}) =>
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness:
          darkSurface ? Brightness.light : Brightness.dark,
      statusBarBrightness: darkSurface ? Brightness.dark : Brightness.light,
    );

bool _mapIsDark(BuildContext context, {required bool patientView}) =>
    !patientView || Theme.of(context).brightness == Brightness.dark;

class PatientMentalMapPage extends ConsumerWidget {
  const PatientMentalMapPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mapAsync = ref.watch(myMentalMapProvider);
    final patientIdAsync = ref.watch(myPatientIdProvider);

    // Falha ao identificar a paciente: o mesmo visual de entrada, com erro.
    final AsyncValue<MentalMapData> async = patientIdAsync.hasError &&
            !patientIdAsync.isLoading
        ? AsyncValue<MentalMapData>.error(
            patientIdAsync.error!, StackTrace.empty)
        : mapAsync;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _statusStyle(
          darkSurface: _mapIsDark(context, patientView: true)),
      child: AppCanopyScaffold(
        safeAreaBottom: false,
        backgroundColor: _mapBaseColor(context),
        body: MapEntryGate(
          async: async,
          patientView: true,
          onRetry: () {
            ref.invalidate(myPatientIdProvider);
            ref.read(myMentalMapProvider.notifier).refresh();
          },
          builder: (context, data) => RefreshIndicator(
            onRefresh: () async {
              await ref.read(myMentalMapProvider.notifier).refresh();
            },
            child: _MentalMapBody(
              data: data,
              role: ProfileRole.patient,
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
    final ctx = StaffMentalMapContext(role: role, patientId: patientId);
    final mapAsync = ref.watch(staffMentalMapProvider(ctx));

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _statusStyle(
          darkSurface:
              _mapIsDark(context, patientView: role == ProfileRole.patient)),
      child: AppCanopyScaffold(
        safeAreaBottom: false,
        backgroundColor: _mapBaseColor(context),
        body: MapEntryGate(
          async: mapAsync,
          patientView: role == ProfileRole.patient,
          onRetry: () => ref.invalidate(staffMentalMapProvider(ctx)),
          builder: (context, data) => RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(staffMentalMapProvider(ctx));
              await ref.read(staffMentalMapProvider(ctx).future);
            },
            child: _MentalMapBody(
              data: data,
              role: role,
              patientId: patientId,
            ),
          ),
        ),
      ),
    );
  }
}

class _MentalMapBody extends StatefulWidget {
  const _MentalMapBody({
    required this.data,
    required this.role,
    this.patientId,
  });

  final MentalMapData data;
  final ProfileRole role;
  final String? patientId;

  @override
  State<_MentalMapBody> createState() => _MentalMapBodyState();
}

class _MentalMapBodyState extends State<_MentalMapBody> {
  /// Camada em foco no mapa (null = visão geral) e aba aberta embaixo: os dois
  /// controles andam juntos.
  MentalMapFormulationTab? _layer;
  MentalMapFormulationTab _tab = MentalMapFormulationTab.nucleus;

  MentalMapData get data => widget.data;
  ProfileRole get role => widget.role;
  String? get patientId => widget.patientId;

  void _setLayer(MentalMapFormulationTab? l) {
    setState(() {
      _layer = l;
      if (l != null) _tab = l;
    });
  }

  void _setTab(MentalMapFormulationTab t) {
    setState(() {
      _tab = t;
      _layer = t;
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = MaterialLocalizations.of(context);
    final patientView = role == ProfileRole.patient;
    // Fundo estelar só no palco da constelação; abaixo dele a folha clara
    // (psicóloga e paciente), seguindo o tema escuro do app quando ativo.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? kMapNavy : const Color(0xFFEFF6FF);

    // Builder: o contexto precisa estar DENTRO do tema noturno.
    final content = Builder(
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MapReveal(
              child: MapSectionHeader(
                icon: Icons.hub_outlined,
                title: 'Mapa mental clínico',
                subtitle: patientView
                    ? 'Visualize como seus registros começam a formar um panorama da jornada terapêutica.'
                    : 'Integre questionários, história, metas e sinais recentes em uma visão de formulação do caso.',
                accent: kMapTeal,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const MapReveal(child: MentalMapDisclaimerBanner()),
            const SizedBox(height: AppSpacing.md),
            MapReveal(
              child: MentalMapValidationBanner(summary: data.validationSummary),
            ),
            const SizedBox(height: AppSpacing.md),
            MentalMapFormulationTabs(
              clinicalCore: data.clinicalCore,
              historyLinks: data.historyLinks,
              therapyPlan: data.therapyPlan,
              role: role,
              patientId: patientId,
              selected: _tab,
              onSelected: _setTab,
            ),
            ..._moduleSections(context, loc),
          ],
        ),
      ),
    );

    // Fundo contínuo atrás de toda a página abaixo da constelação; o tema
    // noturno faz os textos e botões existentes ficarem legíveis.
    final below = MapNight(
      dark: dark,
      child: dark
          ? Theme(
              data: mapNightTheme(Theme.of(context)),
              child: Material(
                type: MaterialType.transparency,
                child: Stack(
                  children: [MapNightBackdrop(dark: dark), content],
                ),
              ),
            )
          : Material(
              type: MaterialType.transparency,
              child: Stack(
                children: [MapNightBackdrop(dark: dark), content],
              ),
            ),
    );

    return ColoredBox(
      color: ink,
      child: ListView(
        // O fundo chega à borda; o fim do conteúdo sobe acima da barra do sistema.
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        children: [
          MentalMapConstellationStage(
            center: data.caseMap.center,
            nodes: _buildHubNodes(context),
            patientView: patientView,
            title: patientView
                ? 'Mapa mental clínico'
                : data.caseMap.center.patientName,
            badges: [
              ConstellationBadge(
                data.hasRelevantData ? 'Em construção' : 'Inicial',
              ),
              ConstellationBadge(
                  '${data.questionnaires.length} questionário(s)'),
              ConstellationBadge(
                  '${data.therapyPlan.activeGoals.length} meta(s)'),
            ],
            layer: _layer,
            onLayerChanged: _setLayer,
            fillViewport: !patientView,
          ),
          // Ao rolar até a seção do tema, os ícones da barra seguem legíveis.
          AnnotatedRegion<SystemUiOverlayStyle>(
            value: _statusStyle(darkSurface: dark),
            child: below,
          ),
        ],
      ),
    );
  }

  Color _intensityToneFor(BuildContext c, num v) => role == ProfileRole.patient
      ? Theme.of(c).colorScheme.primary
      : _intensityTone(v);

  List<Widget> _moduleSections(
      BuildContext context, MaterialLocalizations loc) {
    return [
      MentalMapCaseSummaryCard(summary: data.caseSummary),
      if (!data.hasRelevantData) ...[
        const SizedBox(height: 8),
        const MapReveal(
          child: GlassPanel(
            accent: kMapTeal,
            child: MapEmptyPanel(
              icon: Icons.hub_outlined,
              title: 'Mapa ainda em formação',
              message:
                  'Ainda há poucos dados clínicos registrados para este caso.',
              hint:
                  'Os módulos abaixo vão ganhando densidade conforme a jornada é preenchida.',
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
      const MapReveal(
        child: Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: MapSectionHeader(
            icon: Icons.dashboard_outlined,
            title: 'Resumo por módulo',
            subtitle: 'Destaques dos dados já registrados na jornada',
            accent: kMapBlue,
            connector: true,
          ),
        ),
      ),
      MentalMapSectionCard(
        accent: kMapBlue,
        title: 'Resultados dos questionários',
        icon: Icons.assignment_outlined,
        isEmpty: data.questionnaires.isEmpty,
        emptyMessage: 'Nenhum resultado clínico concluído disponível.',
        emptyHint: 'Conclua os instrumentos na trilha.',
        onViewDetails: _route(
          MentalMapNavigationTargets.questionnaireResults(
            role: role,
            patientId: patientId,
          ),
          context,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final block in data.questionnaires) ...[
              Text(
                block.questionnaireName,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (block.completedAt != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Concluído em ${loc.formatFullDate(block.completedAt!.toLocal())}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (block.requiresTherapistReview)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: _ReviewSeal(),
                ),
              if (block.highlights.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Sem scores estruturados nesta resposta.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                )
              else
                ...block.highlights.map(
                  (h) => MentalMapScoreHighlightTile(
                    name: h.name,
                    code: h.code,
                    kind: h.kind,
                    displayScore: h.displayScore,
                    severityColorKey:
                        role == ProfileRole.patient ? null : h.severityColorKey,
                    neutral: role == ProfileRole.patient
                        ? Theme.of(context).colorScheme.primary
                        : null,
                    score: h.score,
                    maxScore: h.maxPossibleScore,
                  ),
                ),
              const Divider(height: 24),
            ],
          ],
        ),
      ),
      MentalMapSectionCard(
        accent: kMapViolet,
        title: 'Demandas terapêuticas',
        icon: Icons.assignment_late_outlined,
        isEmpty: data.activeProblems.isEmpty,
        emptyMessage: 'Nenhuma demanda terapêutica em acompanhamento.',
        emptyHint: 'Registre demandas terapêuticas na trilha.',
        onViewDetails: _route(
          MentalMapNavigationTargets.problems(
            role: role,
            patientId: patientId,
          ),
          context,
        ),
        child: Column(
          children: data.activeProblems
              .map(
                (p) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(p.title),
                      subtitle: Text(
                        [
                          p.statusLabel,
                          if (p.intensity != null)
                            'Intensidade ${p.intensity}/10',
                        ].join(' · '),
                      ),
                      trailing: p.intensity == null
                          ? null
                          : ScoreBadge(
                              text: '${p.intensity}/10',
                              color: _intensityToneFor(context, p.intensity!),
                            ),
                    ),
                    if (p.intensity != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: LightTrailBar(
                          fraction: p.intensity! / 10,
                          color: _intensityToneFor(context, p.intensity!),
                          glow: p.intensity! / 10,
                          compact: true,
                        ),
                      ),
                  ],
                ),
              )
              .toList(),
        ),
      ),
      MentalMapSectionCard(
        accent: kMapTeal,
        title: 'Objetivos ativos',
        icon: Icons.flag_outlined,
        isEmpty: data.activeGoals.isEmpty,
        emptyMessage: 'Nenhum objetivo ativo.',
        emptyHint: 'Defina objetivos com seu psicólogo.',
        onViewDetails: _route(
          MentalMapNavigationTargets.therapyGoals(
            role: role,
            patientId: patientId,
          ),
          context,
        ),
        child: Column(
          children: data.activeGoals
              .map(
                (g) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(g.title),
                  subtitle: Text(
                    [
                      g.statusLabel,
                      if (g.targetDateLabel != null)
                        'Meta: ${g.targetDateLabel}',
                    ].join(' · '),
                  ),
                ),
              )
              .toList(),
        ),
      ),
      MentalMapSectionCard(
        accent: const Color(0xFF0096D6),
        title: 'Check-in recente',
        icon: Icons.fact_check_outlined,
        isEmpty: data.recentCheckIn == null,
        emptyMessage: 'Nenhum check-in registrado.',
        emptyHint: 'Faça seu check-in na trilha.',
        onViewDetails: _route(
          MentalMapNavigationTargets.checkIns(
            role: role,
            patientId: patientId,
          ),
          context,
        ),
        child: data.recentCheckIn == null
            ? const SizedBox.shrink()
            : _CheckInScores(checkIn: data.recentCheckIn!),
      ),
      MentalMapSectionCard(
        accent: const Color(0xFFC2410C),
        title: 'Monitor diário recente',
        icon: Icons.monitor_heart_outlined,
        isEmpty: data.recentMonitors.isEmpty,
        emptyMessage: 'Nenhum registro no monitor diário.',
        emptyHint: 'Use o monitor diário na trilha.',
        onViewDetails: _route(
          MentalMapNavigationTargets.dailyMonitors(
            role: role,
            patientId: patientId,
          ),
          context,
        ),
        child: Column(
          children: data.recentMonitors
              .map(
                (m) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(m.summaryLine),
                  subtitle: Text(
                    loc.formatFullDate(m.createdAt.toLocal()),
                  ),
                ),
              )
              .toList(),
        ),
      ),
      MentalMapSectionCard(
        accent: const Color(0xFF0096D6),
        title: 'Linha do tempo',
        icon: Icons.timeline_outlined,
        isEmpty: data.recentTimelineEvents.isEmpty,
        emptyMessage: 'Nenhum evento na linha do tempo.',
        emptyHint: 'Adicione eventos importantes na trilha.',
        onViewDetails: _route(
          MentalMapNavigationTargets.timeline(
            role: role,
            patientId: patientId,
          ),
          context,
        ),
        child: Column(
          children: data.recentTimelineEvents
              .map(
                // Material próprio: o painel de vidro tem fundo e esconderia
                // a cor/splash do ListTile.
                (e) => Material(
                  color: e.isSensitive
                      ? Theme.of(context)
                          .colorScheme
                          .errorContainer
                          .withValues(alpha: 0.2)
                      : Colors.transparent,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: e.isSensitive
                        ? Icon(
                            Icons.lock_outline,
                            color: Theme.of(context).colorScheme.error,
                          )
                        : null,
                    title: Text(e.title),
                    subtitle: Text(e.dateLabel),
                  ),
                ),
              )
              .toList(),
        ),
      ),
      MentalMapSectionCard(
        accent: kMapViolet,
        title: 'Genograma',
        icon: Icons.family_restroom_outlined,
        isEmpty: !data.genogram.hasContent,
        emptyMessage: 'Genograma ainda não preenchido.',
        emptyHint: 'Cadastre pessoas e relações no genograma.',
        onViewDetails: _route(
          MentalMapNavigationTargets.genogram(
            role: role,
            patientId: patientId,
          ),
          context,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${data.genogram.peopleCount} pessoa(s)'),
            Text('${data.genogram.relationshipCount} relação(ões)'),
            if (data.genogram.hasSensitiveItems)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.lock_outline,
                      size: 18,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(width: 6),
                    // Expanded: em 360 px com texto 1.3 a frase estourava
                    // a linha em 77 px.
                    Expanded(
                      child: Text(
                        '${data.genogram.totalSensitiveCount} item(ns) sensível(is) no genograma',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ];
  }

  VoidCallback? _route(String? path, BuildContext context) {
    if (path == null) return null;
    return () => context.push(path);
  }

  /// Resolve a cor clínica de severidade a partir da colorKey do backend.
  /// Retorna [fallback] quando não há dado (nó vazio ou sem questionário).
  Color _severityColor(String? key, Color fallback) {
    final severity = mapSeverityOf(key);
    return severity.hasSeverity ? severity.color : fallback;
  }

  List<MentalMapHubNodeData> _buildHubNodes(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return data.caseMap.allNodes.map((node) {
      final detail = buildMentalMapNodeDetail(
        node: node,
        role: role,
        patientId: patientId,
      );

      final icon = switch (node.id) {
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

      final accentColor = switch (node.id) {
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

      // Severity color: only meaningful when the node has data.
      final severityColor =
          node.isFilled && node.id != 'problems' && node.id != 'personality'
              ? _severityColor(node.aggregateSeverityColorKey, accentColor)
              : null;

      return MentalMapHubNodeData(
        id: node.id,
        title: node.title,
        subtitle: node.shortLabel,
        items: node.items,
        emptyLabel: node.emptyLabel,
        icon: icon,
        accentColor: accentColor,
        severityColor: severityColor,
        isFilled: node.isFilled,
        visualState: resolveMentalMapNodeVisualState(node),
        openDetail: () {
          final primaryRoute = resolvePrimaryRoute(
            detail: detail,
            role: role,
            patientId: patientId,
          );
          final secondaryRoute = resolveSecondaryRoute(
            detail: detail,
            role: role,
            patientId: patientId,
          );

          return showMentalMapNodeDetailSheet(
            context: context,
            detail: detail,
            icon: icon,
            accent: severityColor ?? accentColor,
            showSeverity: role != ProfileRole.patient,
            stateLabel:
                mentalMapNodeStateLabel(resolveMentalMapNodeVisualState(node)),
            onPrimaryTap: _route(primaryRoute, context),
            onSecondaryTap: _route(secondaryRoute, context),
            onItemTap: node.id == 'personality' &&
                    role == ProfileRole.psychologist &&
                    patientId != null &&
                    node.responseId != null
                ? (domainCode) => context.push(
                      PersonalityAssessmentRoutes.staffDomain(
                        role: role,
                        patientId: patientId!,
                        assessmentId: node.responseId!,
                        domainCode: domainCode,
                      ),
                    )
                : null,
            itemTrailingBuilder: node.id == 'schemas'
                ? (schemaCode) => SchemaCardButton(
                      schemaCode: schemaCode,
                      role: role,
                      closeSheet: true,
                    )
                : null,
            libraryLink: role == ProfileRole.psychologist
                ? switch (node.id) {
                    'modes' => const TransformarLibraryLink(closeSheet: true),
                    _ => null,
                  }
                : null,
          );
        },
      );
    }).toList(growable: false);
  }
}

/// Cor pela intensidade (x/10): baixa teal, média âmbar, alta vermelha.
Color _intensityTone(num v) => v >= 7
    ? const Color(0xFFDC2626)
    : v >= 4
        ? const Color(0xFFD97706)
        : kMapTeal;

class _CheckInScores extends StatelessWidget {
  const _CheckInScores({required this.checkIn});

  final MentalMapCheckInSummary checkIn;

  @override
  Widget build(BuildContext context) {
    final c = checkIn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (c.moodScore != null)
          _ScoreTrail('Humor: ${c.moodScore}/10', c.moodScore!, kMapTeal),
        if (c.anxietyScore != null)
          _ScoreTrail('Ansiedade: ${c.anxietyScore}/10', c.anxietyScore!,
              const Color(0xFFC2410C)),
        if (c.energyScore != null)
          _ScoreTrail('Energia: ${c.energyScore}/10', c.energyScore!, kMapBlue),
        if (c.problemIntensityScore != null)
          _ScoreTrail('Intensidade das demandas: ${c.problemIntensityScore}/10',
              c.problemIntensityScore!, kMapViolet),
      ],
    );
  }
}

/// Uma linha do check-in: o texto de sempre + trilha de luz (0 a 10).
class _ScoreTrail extends StatelessWidget {
  const _ScoreTrail(this.label, this.value, this.color);

  final String label;
  final num value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label),
          const SizedBox(height: 4),
          PillMeter(value: value, color: color),
        ],
      ),
    );
  }
}

/// "Aguardando revisão clínica do terapeuta." como selo âmbar discreto.
class _ReviewSeal extends StatelessWidget {
  const _ReviewSeal();

  @override
  Widget build(BuildContext context) {
    final amber = AppSeverity.moderate.color;
    final ink = mapSeverityText(amber, MapNight.isDark(context));
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: const ValueKey('review-seal'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: amber.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: amber.withValues(alpha: .45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.hourglass_top_rounded, size: 16, color: ink),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Aguardando revisão clínica do terapeuta.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: ink,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
