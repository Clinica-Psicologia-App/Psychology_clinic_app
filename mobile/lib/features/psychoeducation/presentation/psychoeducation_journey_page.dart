import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../shared/widgets/responsive_content.dart';
import '../../profile/domain/profile_role.dart';
import '../domain/psychoeducation_module.dart';
import '../providers/psychoeducation_providers.dart';
import '../../../shared/widgets/brand_loading.dart';
import 'practice_library_links.dart';

class PsychoeducationJourneyPage extends ConsumerWidget {
  const PsychoeducationJourneyPage({
    super.key,
    required this.moduleRouteBuilder,
    this.staffView = false,
  });

  final String Function(String moduleId) moduleRouteBuilder;
  final bool staffView;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(psychoeducationJourneyProvider);
    final theme = Theme.of(context);

    final body = async.when(
      loading: () => const BrandLoader(),
      error: (e, _) => _Error(
        message: _message(e),
        onRetry: () => ref.invalidate(psychoeducationJourneyProvider),
      ),
      data: (modules) => modules.isEmpty && staffView
          ? _Empty(staffView: staffView)
          : _Journey(
              modules: modules,
              moduleRouteBuilder: moduleRouteBuilder,
              staffView: staffView,
            ),
    );

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      // Telas largas: o cabeçalho fica fixo no topo e só a lista rola. No
      // celular ele encolhe com a rolagem.
      body: AppBreakpoints.isWide(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [_header(), Expanded(child: body)],
            )
          : AppHeaderScroll(header: _header(), body: body),
    );
  }

  AppHeader _header() => AppHeader(
        level: AppHeaderLevel.section,
        role: staffView ? ProfileRole.psychologist : ProfileRole.patient,
        title: 'Biblioteca',
        subtitle: 'Psicoeducação',
      );
}

// ── Jornada ──────────────────────────────────────────────────────────────────

/// Cores e ícones das etapas (identidade de cada uma na jornada).
const _stageIcons = {
  'Conhecer': Icons.search_outlined,
  'Compreender': Icons.psychology_outlined,
  'Transformar': Icons.auto_fix_high,
  'Praticar': Icons.emoji_events_outlined,
};

const _stageColors = {
  'Conhecer': Color(0xFF14B8A6),
  'Compreender': Color(0xFF6366F1),
  'Transformar': Color(0xFF059669),
  'Praticar': Color(0xFFD97706),
};

class _Journey extends StatelessWidget {
  const _Journey({
    required this.modules,
    required this.moduleRouteBuilder,
    required this.staffView,
  });
  final List<PsychoeducationModule> modules;
  final String Function(String moduleId) moduleRouteBuilder;
  final bool staffView;

  @override
  Widget build(BuildContext context) {
    // Contagens calculadas dos módulos reais (nada fixo no código).
    final sections = <Widget>[
      for (final stage in PsychoeducationStage.values)
        _StageSection(
          stage: stage,
          showPracticeLinks:
              !staffView && stage == PsychoeducationStage.praticar,
          moduleRouteBuilder: moduleRouteBuilder,
          modules: modules.where((m) => m.stage == stage.label).toList()
            ..sort((a, b) => a.number.compareTo(b.number)),
        ),
    ].where((w) => (w as _StageSection).visible).toList();
    final stages = modules.map((m) => m.stage).toSet().length;
    final summary = modules.isEmpty
        ? const SizedBox.shrink()
        : _Summary(
            staffView: staffView,
            modules: modules.length,
            stages: stages,
          );

    if (AppBreakpoints.isWide(context)) {
      // Web: as etapas lado a lado e o resumo numa coluna à direita.
      return SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: [
                  for (var i = 0; i < sections.length; i += 2)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: sections[i]),
                        const SizedBox(width: AppSpacing.lg),
                        Expanded(
                          child: i + 1 < sections.length
                              ? sections[i + 1]
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.lg),
            SizedBox(width: 300, child: summary),
          ],
        ),
      );
    }
    return ResponsiveContent(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xxl),
        children: [summary, const SizedBox(height: AppSpacing.lg), ...sections],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.staffView,
    required this.modules,
    required this.stages,
  });
  final bool staffView;
  final int modules;
  final int stages;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            staffView
                ? 'Biblioteca de Psicoeducação'
                : 'Sua Jornada de Autoconhecimento',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            staffView
                ? 'Módulos publicados para os pacientes'
                : '$modules ${modules == 1 ? 'módulo organizado' : 'módulos organizados'} para guiar sua transformação',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _Chip('$modules ${modules == 1 ? 'módulo' : 'módulos'}'),
            _Chip('$stages ${stages == 1 ? 'etapa' : 'etapas'}'),
          ]),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label);
  final String label;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Text(label,
          style: theme.textTheme.labelMedium
              ?.copyWith(fontWeight: FontWeight.w700)),
    );
  }
}

class _StageSection extends StatelessWidget {
  const _StageSection({
    required this.stage,
    required this.modules,
    required this.moduleRouteBuilder,
    this.showPracticeLinks = false,
  });
  final PsychoeducationStage stage;
  final bool showPracticeLinks;
  final List<PsychoeducationModule> modules;
  final String Function(String moduleId) moduleRouteBuilder;

  bool get visible => modules.isNotEmpty || showPracticeLinks;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final color = _stageColors[stage.label] ?? AppColors.purple;
    final icon = _stageIcons[stage.label] ?? Icons.book_outlined;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stage.label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                    Text(
                      stage.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (modules.isNotEmpty) ...[
                const SizedBox(width: 8),
                _Chip(
                    '${modules.length} ${modules.length == 1 ? 'módulo' : 'módulos'}'),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (showPracticeLinks) ...[
            const PracticeLibraryLinks(),
            const SizedBox(height: AppSpacing.sm),
          ],
          for (final m in modules)
            _ModuleRow(module: m, moduleRouteBuilder: moduleRouteBuilder),
        ],
      ),
    );
  }
}

// ── Linha compacta de módulo ──────────────────────────────────────────────────

class _ModuleRow extends StatelessWidget {
  const _ModuleRow({required this.module, required this.moduleRouteBuilder});
  final PsychoeducationModule module;
  final String Function(String moduleId) moduleRouteBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = module.color;
    final cards = module.cards.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: theme.shadowColor.withValues(alpha: 0.06),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push(moduleRouteBuilder(module.id)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [color, color.withValues(alpha: 0.75)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        '${module.number}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            module.title,
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          if (cards > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Row(children: [
                                Icon(Icons.layers_outlined,
                                    size: 14,
                                    color: theme.colorScheme.onSurfaceVariant),
                                const SizedBox(width: 4),
                                Text(
                                  '$cards ${cards == 1 ? 'card' : 'cards'}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ]),
                            ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded,
                        color: theme.colorScheme.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Estados vazios / erro ─────────────────────────────────────────────────────

class _Empty extends StatelessWidget {
  const _Empty({required this.staffView});
  final bool staffView;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.local_library_outlined,
              size: 56, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: AppSpacing.md),
          Text(
              staffView
                  ? 'Nenhum módulo publicado ainda'
                  : 'Sua Biblioteca está a caminho',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: AppSpacing.xs),
          Text(
            staffView
                ? 'Os módulos aparecem aqui assim que o admin publicá-los.'
                : 'Os módulos de psicoeducação aparecem aqui assim que forem liberados.',
            textAlign: TextAlign.center,
          ),
        ]),
      ),
    );
  }
}

class _Error extends StatelessWidget {
  const _Error({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_outlined, size: 44),
            const SizedBox(height: AppSpacing.md),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
                onPressed: onRetry, child: const Text('Tentar novamente')),
          ]),
        ),
      );
}

String _message(Object error) =>
    error.toString().replaceFirst(RegExp(r'^AppException\([^)]*\):\s*'), '');
