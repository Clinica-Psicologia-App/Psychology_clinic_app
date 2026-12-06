import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_animations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/app_motion.dart';
import '../../../../shared/widgets/async_state_body.dart';
import '../../../../shared/widgets/clay_card.dart';
import '../../../../shared/widgets/loading_skeleton.dart';
import '../../../profile/domain/profile_role.dart';
import '../../domain/patient_data_completion.dart';
import '../../providers/patients_providers.dart';
import '../patient_highlights.dart';
import '../patient_routes.dart';
import 'home_patient_card.dart';

/// "Meus pacientes" no início da psicóloga (celular): todos os ativos, quem
/// precisa de atenção primeiro, com o seletor Todos/Atenção preso ao rolar.
/// É um sliver.
class HomePatientsSection extends ConsumerStatefulWidget {
  const HomePatientsSection({
    super.key,
    required this.summary,
    this.headerKey,
    this.sidePadding = AppSpacing.md,
  });

  /// Ex.: "5 pacientes · 1 convite".
  final String summary;

  /// Alvo do tutorial.
  final Key? headerKey;
  final double sidePadding;

  @override
  ConsumerState<HomePatientsSection> createState() =>
      _HomePatientsSectionState();
}

class _HomePatientsSectionState extends ConsumerState<HomePatientsSection>
    with SingleTickerProviderStateMixin {
  static const _role = ProfileRole.psychologist;

  bool _onlyAttention = false;

  /// A lista reaparece em 220 ms quando o seletor troca.
  late final AnimationController _fade;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(
      vsync: this,
      duration: AppAnimations.section,
      value: 1,
    );
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  void _select(bool onlyAttention) {
    if (onlyAttention == _onlyAttention) return;
    setState(() => _onlyAttention = onlyAttention);
    if (AppAnimations.shouldAnimate(context)) _fade.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final patients = ref.watch(patientsListProvider);
    final alerts =
        ref.watch(psychologistAlertsProvider).valueOrNull ?? const [];
    final completion = ref.watch(patientsDataCompletionProvider).valueOrNull ??
        const <String, PatientDataCompletion>{};
    final pendingRelease =
        ref.watch(patientsPendingResultsReleaseProvider).valueOrNull ??
            const <String>{};
    // A mesma regra de atenção e de ordem do app, sem o limite de três.
    final all = patients.whenOrNull(
      data: (list) => highlightedPatients(
        patients: list,
        checkinMissingDays: checkinMissingDaysFrom(alerts),
        checkinHours: checkinHoursFrom(alerts),
        pendingReleaseIds: pendingRelease,
        completion: completion,
        limit: list.length,
      ),
    );
    final attention = [
      for (final highlight in all ?? const <PatientHighlight>[])
        if (highlight.attention != null) highlight,
    ];
    final side = widget.sidePadding;

    return SliverMainAxisGroup(
      slivers: [
        PinnedHeaderSliver(
          child: _SectionHeader(
            key: widget.headerKey,
            summary: widget.summary,
            sidePadding: side,
            selector: all == null || all.isEmpty
                ? null
                : _Segmented(
                    total: all.length,
                    attention: attention.length,
                    onlyAttention: _onlyAttention,
                    onChanged: _select,
                  ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 6, side, 10),
          sliver: patients.when(
            loading: () => const SliverToBoxAdapter(
              child: Column(
                children: [
                  LoadingSkeleton.card(),
                  SizedBox(height: AppSpacing.sm),
                  LoadingSkeleton.card(),
                  SizedBox(height: AppSpacing.sm),
                  LoadingSkeleton.card(),
                ],
              ),
            ),
            error: (_, __) => SliverToBoxAdapter(
              child: ErrorStatePanel(
                message: 'Não conseguimos carregar. Pode tentar de novo?',
                onRetry: () => ref.read(patientsListProvider.notifier).refresh(),
              ),
            ),
            data: (_) {
              if (all == null || all.isEmpty) {
                return const SliverToBoxAdapter(child: _Empty());
              }
              final shown = _onlyAttention ? attention : all;
              if (shown.isEmpty) {
                return const SliverToBoxAdapter(child: _EmptyAttention());
              }
              return SliverFadeTransition(
                opacity: _fade,
                sliver: SliverList.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, index) {
                    final highlight = shown[index];
                    final id = highlight.patient.id;
                    return MotionReveal(
                      key: ValueKey('destaque-$id'),
                      delay: staggerDelay(index, maxStaggered: 8),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: HomePatientCard(
                          highlight: highlight,
                          completion: completion[id],
                          onTap: () => context.push(
                            PatientRoutes.detail(_role, id),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Título, "Ver todos", contagem e seletor: ficam presos ao rolar.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    super.key,
    required this.summary,
    required this.sidePadding,
    required this.selector,
  });

  final String summary;
  final double sidePadding;
  final Widget? selector;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: EdgeInsets.fromLTRB(sidePadding, 8, sidePadding - 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Meus pacientes',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: 17,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    foregroundColor: dark
                        ? AppColors.infoContainer
                        : AppColors.onInfoContainer,
                  ),
                  onPressed: () => context
                      .go(PatientRoutes.list(ProfileRole.psychologist)),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Ver todos', style: TextStyle(fontSize: 12.5)),
                      Icon(Icons.chevron_right_rounded, size: 16),
                    ],
                  ),
                ),
              ],
            ),
            Text(
              summary,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (selector != null)
              Padding(
                padding: const EdgeInsets.only(top: 2, right: 8),
                child: selector,
              ),
          ],
        ),
      ),
    );
  }
}

/// Seletor "Todos N / Atenção M", com a pastilha que desliza.
class _Segmented extends StatelessWidget {
  const _Segmented({
    required this.total,
    required this.attention,
    required this.onlyAttention,
    required this.onChanged,
  });

  final int total;
  final int attention;
  final bool onlyAttention;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    Widget option(String label, int count, bool value) {
      final selected = onlyAttention == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: '$label $count',
          excludeSemantics: true,
          onTap: () => onChanged(value),
          child: InkWell(
            key: ValueKey('home-filter-${value ? 'attention' : 'all'}'),
            borderRadius: BorderRadius.circular(11),
            onTap: () => onChanged(value),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$label  $count',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color:
                        selected ? scheme.onSurface : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      // Toque com 48; a trilha pintada, com 40.
      child: SizedBox(
        height: 48,
        child: Stack(
          children: [
            Positioned.fill(
              top: 4,
              bottom: 4,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            Positioned.fill(
              top: 4,
              bottom: 4,
              child: AnimatedAlign(
                alignment: onlyAttention
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                duration: AppAnimations.resolve(context, AppAnimations.section),
                curve: AppAnimations.standardCurve,
                child: FractionallySizedBox(
                  widthFactor: 0.5,
                  heightFactor: 1,
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(11),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x240D1B3D),
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    option('Todos', total, false),
                    option('Atenção', attention, true),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Filtro "Atenção" sem ninguém: mesmo cartão do estado vazio, com o texto
/// aprovado.
class _EmptyAttention extends StatelessWidget {
  const _EmptyAttention();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClayCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Center(
          child: Text(
            'Nenhum paciente em atenção.',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

/// Estado vazio: o da lista de pacientes, apontando o botão do início.
class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClayCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Text(
              'Nenhum paciente',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Nenhum paciente encontrado.\n'
              'Toque em Novo paciente para cadastrar o primeiro.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
