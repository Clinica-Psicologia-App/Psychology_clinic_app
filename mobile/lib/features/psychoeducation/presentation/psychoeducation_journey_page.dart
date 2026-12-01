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
      backgroundColor: theme.colorScheme.surface,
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
        content: AppHeaderSummary(
          long: true,
          highlight: staffView
              ? 'Biblioteca de Psicoeducação'
              : 'Sua Jornada de Autoconhecimento',
          text: staffView
              ? '\nMódulos publicados para os pacientes'
              : '\n19 módulos organizados para guiar sua transformação',
          chips: const [
            AppHeaderChip('19 módulos'),
            AppHeaderChip('4 etapas'),
          ],
        ),
      );
}

// ── Jornada ──────────────────────────────────────────────────────────────────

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
    return ResponsiveContent(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xxl),
        children: [
          for (final stage in PsychoeducationStage.values)
            _StageSection(
              stage: stage,
              showPracticeLinks:
                  !staffView && stage == PsychoeducationStage.praticar,
              moduleRouteBuilder: moduleRouteBuilder,
              modules: modules.where((m) => m.stage == stage.label).toList()
                ..sort((a, b) => a.number.compareTo(b.number)),
            ),
        ],
      ),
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

  static const _stageIcons = {
    'Conhecer': Icons.search_outlined,
    'Compreender': Icons.psychology_outlined,
    'Transformar': Icons.auto_fix_high,
    'Praticar': Icons.emoji_events_outlined,
  };

  static const _stageColors = {
    'Conhecer': Color(0xFF14B8A6),
    'Compreender': Color(0xFF6366F1),
    'Transformar': Color(0xFF059669),
    'Praticar': Color(0xFFD97706),
  };

  @override
  Widget build(BuildContext context) {
    if (modules.isEmpty && !showPracticeLinks) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final color = _stageColors[stage.label] ?? AppColors.purple;
    final icon = _stageIcons[stage.label] ?? Icons.book_outlined;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Cabeçalho da seção — estilo prateleira de biblioteca
        Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stage.label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                  Text(
                    stage.subtitle,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '${modules.length}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        // Linha decorativa de prateleira
        Container(
          height: 2,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [color.withValues(alpha: 0.5), color.withValues(alpha: 0.0)],
            ),
            borderRadius: BorderRadius.circular(1),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (showPracticeLinks) ...[
          const PracticeLibraryLinks(),
          const SizedBox(height: AppSpacing.md),
        ],
        // Grade de livros
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: AppSpacing.sm,
          mainAxisSpacing: AppSpacing.sm,
          childAspectRatio: 0.70,
          children: modules
              .map((m) => _BookCard(
                    module: m,
                    moduleRouteBuilder: moduleRouteBuilder,
                  ))
              .toList(),
        ),
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }
}

// ── Card no formato capa de livro ─────────────────────────────────────────────

class _BookCard extends StatelessWidget {
  const _BookCard({required this.module, required this.moduleRouteBuilder});
  final PsychoeducationModule module;
  final String Function(String moduleId) moduleRouteBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = module.color;
    final light = color.withValues(alpha: 0.75);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push(moduleRouteBuilder(module.id)),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: theme.shadowColor.withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Capa colorida (parte superior) ──────────────────────────
              Expanded(
                flex: 5,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [color, light],
                    ),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(16),
                      topRight: Radius.circular(16),
                    ),
                  ),
                  child: Stack(
                    children: [
                      // Padrão decorativo (linhas de livro)
                      Positioned(
                        right: -10,
                        top: -10,
                        child: Container(
                          width: 70,
                          height: 70,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 8,
                        top: 8,
                        child: Container(
                          width: 26,
                          height: 26,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${module.number}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                      // Ícone central
                      Center(
                        child: Icon(
                          Icons.menu_book_outlined,
                          size: 36,
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // ── Informações (parte inferior) ─────────────────────────────
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        module.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                      const Spacer(),
                      if (module.cards.isNotEmpty)
                        Row(
                          children: [
                            Icon(Icons.layers_outlined,
                                size: 10, color: color),
                            const SizedBox(width: 3),
                            Text(
                              '${module.cards.length} cards',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: color,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                    ],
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
