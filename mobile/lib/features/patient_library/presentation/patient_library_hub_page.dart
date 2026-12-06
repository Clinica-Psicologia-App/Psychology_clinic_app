import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/clay_card.dart';
import '../../../shared/widgets/responsive_content.dart';
import '../../profile/domain/profile_role.dart';
import '../../psychoeducation/presentation/psychoeducation_routes.dart';
import '../../psychoeducation/providers/psychoeducation_providers.dart';
import '../../therapy_resources/presentation/therapy_resource_routes.dart';
import '../domain/library_content.dart';
import '../providers/patient_library_providers.dart';
import 'patient_library_routes.dart';
import 'widgets/library_cover.dart';

/// "Biblioteca" do paciente: um início único com Psicoeducação, Filmes e
/// séries, Meus recursos e, se houver, o filme em andamento. Cada entrada leva
/// à tela de sempre. Contagens vêm dos dados reais; sem progresso por módulo
/// (o banco não guarda).
class PatientLibraryHubPage extends ConsumerWidget {
  const PatientLibraryHubPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = ref.watch(myLibraryContentProvider).valueOrNull;
    final modules = ref.watch(psychoeducationJourneyProvider).valueOrNull;

    // Todas as obras indicadas, sem repetir, e as em andamento (a prateleira
    // paisagem é o "Continue assistindo").
    final all = <LibraryItem>[];
    final inProgress = <LibraryItem>[];
    for (final row in content?.rows ?? const <LibraryRow>[]) {
      if (row.layout == LibraryRowLayout.landscape) {
        inProgress.addAll(row.items);
      }
      for (final it in row.items) {
        if (!all.any((x) => x.id == it.id)) all.add(it);
      }
    }
    final modulesCount = modules?.length ?? 0;
    final stagesCount = modules == null
        ? 0
        : modules.map((m) => m.stage).toSet().length;

    final entries = <Widget>[
      if (inProgress.isNotEmpty)
        _Resume(
          item: inProgress.first,
          onTap: () => context
              .push(PatientLibraryRoutes.patientWork(inProgress.first.id)),
        ),
      _Entry(
        icon: Icons.lightbulb_outline_rounded,
        accent: AppColors.purple,
        title: 'Psicoeducação',
        subtitle: 'Sua Jornada de Autoconhecimento',
        detail: modulesCount == 0
            ? null
            : '$modulesCount ${modulesCount == 1 ? 'módulo' : 'módulos'}'
                ' · $stagesCount ${stagesCount == 1 ? 'etapa' : 'etapas'}',
        onTap: () => context.push(PsychoeducationRoutes.patient),
      ),
      _Entry(
        icon: Icons.movie_filter_outlined,
        accent: AppColors.purple,
        title: 'Filmes e séries',
        subtitle: all.isEmpty
            ? 'Nenhuma indicação ainda'
            : '${all.length} ${all.length == 1 ? 'indicação' : 'indicações'}'
                ' do seu psicólogo',
        trailing: all.isEmpty ? null : _MiniCovers(items: all.take(3).toList()),
        onTap: () => context.push(PatientLibraryRoutes.patient),
      ),
      _Entry(
        icon: Icons.folder_outlined,
        accent: const Color(0xFF1D9E75),
        title: 'Meus recursos',
        subtitle: 'Materiais e exercícios',
        onTap: () => context.push(TherapyResourceRoutes.patientList),
      ),
      if (inProgress.isNotEmpty) _ContinueShelf(items: inProgress),
    ];

    return AppCanopyScaffold(
      body: CustomScrollView(
        slivers: [
          const SliverAppHeader(
            header: AppHeader(
              level: AppHeaderLevel.section,
              role: ProfileRole.patient,
              title: 'Biblioteca',
            ),
          ),
          SliverToBoxAdapter(
            child: ResponsiveContent(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < entries.length; i++)
                      MotionReveal(
                        delay: Duration(milliseconds: 55 * i),
                        child: entries[i],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Continuar de onde parou": o filme em andamento (sem barra de progresso:
/// o app só sabe que está "Em andamento").
class _Resume extends StatelessWidget {
  const _Resume({required this.item, required this.onTap});

  final LibraryItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = theme.textTheme.labelSmall?.copyWith(
      color: Colors.white.withValues(alpha: 0.85),
      fontWeight: FontWeight.w800,
      letterSpacing: 1,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          borderRadius: AppRadius.xlAll,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF5B52D6), Color(0xFF7C5CF3)],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('CONTINUAR DE ONDE PAROU', style: label),
            const SizedBox(height: 6),
            Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${item.badge ?? 'Filme'} · Em andamento',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Colors.white.withValues(alpha: 0.9),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.play_arrow_outlined),
              label: const Text('Continuar'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF3730A3),
                minimumSize: const Size(0, 48),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.icon,
    required this.accent,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.detail,
    this.trailing,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String? subtitle;
  final String? detail;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClayCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.xlAll),
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        if (detail != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              detail!,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: AppSpacing.sm),
                    trailing!,
                  ],
                  Icon(
                    Icons.chevron_right_rounded,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Mini-capas sobrepostas (até 3) no cartão de Filmes e séries.
class _MiniCovers extends StatelessWidget {
  const _MiniCovers({required this.items});

  final List<LibraryItem> items;

  @override
  Widget build(BuildContext context) {
    const w = 30.0;
    const step = 20.0;
    return ExcludeSemantics(
      child: SizedBox(
        width: w + step * (items.length - 1),
        height: 44,
        child: Stack(
          children: [
            for (var i = 0; i < items.length; i++)
              Positioned(
                left: i * step,
                child: Container(
                  width: w,
                  height: 44,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.surface,
                      width: 2,
                    ),
                  ),
                  child: LibraryCover(
                    gradient: items[i].coverGradient,
                    url: items[i].coverUrl,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Faixa "Continue assistindo" (filmes em andamento) abaixo das entradas.
class _ContinueShelf extends StatelessWidget {
  const _ContinueShelf({required this.items});

  final List<LibraryItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, AppSpacing.sm, 0, AppSpacing.sm),
          child: Text(
            'Continue assistindo',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        SizedBox(
          height: 176,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.md),
            itemBuilder: (context, i) {
              final it = items[i];
              return SizedBox(
                width: 156,
                child: Semantics(
                  button: true,
                  label: it.title,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => context
                        .push(PatientLibraryRoutes.patientWork(it.id)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: SizedBox.expand(
                              child: LibraryCover(
                                gradient: it.coverGradient,
                                url: it.coverUrl,
                                art: true,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          it.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          it.badge ?? 'Filme',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
