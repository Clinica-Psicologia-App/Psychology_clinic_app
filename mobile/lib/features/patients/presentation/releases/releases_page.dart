import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../../shared/widgets/app_motion.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../../shared/widgets/clay_card.dart';
import '../../../../shared/widgets/responsive_content.dart';
import '../../../patient_library/presentation/patient_library_routes.dart';
import '../../providers/patients_providers.dart';
import '../widgets/patient_context_header.dart';
import 'releases_actions.dart';
import 'releases_sheets.dart';
import 'releases_summary.dart';
import 'releases_widgets.dart';

/// O primeiro nome, para falar do paciente na tela.
String releaseName(String? fullName) {
  final name = (fullName ?? '').trim();
  return name.isEmpty ? 'o paciente' : name.split(RegExp(r'\s+')).first;
}

/// "Liberações" de um paciente: o que ele vê no app, num lugar só.
class ReleasesPage extends ConsumerStatefulWidget {
  const ReleasesPage({
    super.key,
    required this.patientId,
    this.openQuestionnaires = false,
  });

  final String patientId;

  /// Abre a folha "Questionários" assim que ela puder ser mostrada (atalho
  /// "Liberar para paciente").
  final bool openQuestionnaires;

  @override
  ConsumerState<ReleasesPage> createState() => _ReleasesPageState();
}

class _ReleasesPageState extends ConsumerState<ReleasesPage> {
  /// Assunto de item único gravando agora.
  ReleaseKind? _busy;

  /// Há uma confirmação aberta ou uma gravação em andamento.
  bool _pending = false;

  ProviderSubscription<ReleasesSummary>? _opening;

  @override
  void initState() {
    super.initState();
    if (!widget.openQuestionnaires) return;
    // Espera o plano e a lista: fora do plano não há o que abrir (a tela
    // mostra o bloqueio).
    _opening = ref.listenManual(
      patientReleasesProvider(widget.patientId),
      (_, summary) {
        final category = summary.of(ReleaseKind.questionnaires);
        if (!category.blocked && category.list == null) return;
        _opening?.close();
        _opening = null;
        if (category.blocked) return;
        WidgetsBinding.instance
          ..addPostFrameCallback((_) {
            if (!mounted) return;
            showReleaseItems(
              context,
              patientId: widget.patientId,
              kind: ReleaseKind.questionnaires,
            );
          })
          ..ensureVisualUpdate();
      },
      fireImmediately: true,
    );
  }

  Future<void> _toggle(ReleaseKind kind, ReleaseItem item) async {
    if (_pending) return;
    _pending = true;
    final messenger = ScaffoldMessenger.of(context);
    final notice = await confirmAndApply(
      context,
      patientId: widget.patientId,
      kind: kind,
      item: item,
      onConfirmed: () {
        if (mounted) setState(() => _busy = kind);
      },
    );
    _pending = false;
    if (notice != null && messenger.mounted) {
      messenger.showSnackBar(SnackBar(
        content: Text(notice.message),
        backgroundColor: notice.failed ? AppColors.error : null,
      ));
    }
    if (mounted) setState(() => _busy = null);
  }

  Future<void> _refresh() async {
    refreshReleases(ref, widget.patientId);
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(patientReleasesProvider(widget.patientId));
    final name = releaseName(ref
        .watch(patientDetailProvider(widget.patientId))
        .valueOrNull
        ?.fullName);

    return AppCanopyScaffold(
      body: AppHeaderScroll(
        header: PatientContextHeader(
          patientId: widget.patientId,
          pageTitle: 'Liberações',
          role: releasesRole,
        ),
        body: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(
                top: AppSpacing.md, bottom: AppSpacing.xxxl),
            children: [
              if (AppBreakpoints.isWide(context))
                _wide(summary, name)
              else
                ResponsiveContent(
                  child: MotionStaggered(
                    children: [
                      _summaryCard(summary, name),
                      ..._nothingYet(summary, name),
                      for (final category in summary.categories)
                        _categoryCard(category),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryCard(ReleasesSummary summary, String name) => _Summary(
        summary: summary,
        name: name,
        onPreview: () => showReleasePreview(
          context,
          patientId: widget.patientId,
          name: name,
        ),
      );

  // Com resultado liberado fora do plano, não se afirma que o paciente não
  // vê nada.
  List<Widget> _nothingYet(ReleasesSummary summary, String name) => [
        if (summary.complete &&
            summary.released == 0 &&
            summary.of(ReleaseKind.results).revocable == null)
          _NothingYet(name: name),
      ];

  Widget _categoryCard(ReleaseCategory category) => _CategoryCard(
        key: ValueKey(category.kind),
        category: category,
        busy: _busy == category.kind,
        onOpen: () => showReleaseItems(
          context,
          patientId: widget.patientId,
          kind: category.kind,
        ),
        onToggle: (item) => _toggle(category.kind, item),
        onFilms: () => context.push(
          PatientLibraryRoutes.staffCatalog(
            role: releasesRole,
            patientId: widget.patientId,
          ),
        ),
        onRetry: () => refreshReleases(ref, widget.patientId, category.kind),
      );

  /// >= 1024 px: o resumo fica à esquerda, sempre à vista, e os assuntos em
  /// duas colunas à direita (mesmos cartões, mesmos botões).
  Widget _wide(ReleasesSummary summary, String name) {
    const gap = AppSpacing.md;
    return Center(
      child: ConstrainedBox(
        key: const Key('liberacoes_wide_layout'),
        constraints: const BoxConstraints(maxWidth: 1160),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 320,
                key: const Key('liberacoes_resumo'),
                child: _summaryCard(summary, name),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ..._nothingYet(summary, name),
                    LayoutBuilder(
                      builder: (context, c) {
                        final w = (c.maxWidth - gap) / 2;
                        return Wrap(
                          key: const Key('liberacoes_grade'),
                          spacing: gap,
                          children: [
                            for (final category in summary.categories)
                              SizedBox(
                                  width: w, child: _categoryCard(category)),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.summary,
    required this.name,
    required this.onPreview,
  });

  final ReleasesSummary summary;
  final String name;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count =
        summary.complete ? '${summary.released} de ${summary.total}' : '—';

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        borderRadius: AppRadius.xlAll,
        color: Color.alphaBlend(
          AppColors.purple.withValues(alpha: 0.10),
          theme.colorScheme.surface,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'O que $name vê no app',
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          MergeSemantics(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.xs,
              children: [
                Text(
                  count,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  'itens liberados, sem contar filmes',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          ReleaseMiniRings(summary: summary, size: 34),
          const SizedBox(height: AppSpacing.sm),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              backgroundColor: AppColors.purple.withValues(alpha: 0.18),
              foregroundColor: theme.colorScheme.onSurface,
            ),
            onPressed: summary.complete ? onPreview : null,
            icon: const Icon(Icons.visibility_outlined, size: 18),
            label: const Text('Ver prévia'),
          ),
        ],
      ),
    );
  }
}

class _NothingYet extends StatelessWidget {
  const _NothingYet({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.purple.withValues(alpha: 0.14),
            ),
            child: const Icon(Icons.visibility_off_outlined,
                size: 32, color: AppColors.purple),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nada liberado ainda',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${_capitalized(name)} ainda não vê nenhum destes itens no '
                  'app (sem contar filmes). O que você liberar aparece aqui.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _capitalized(String text) =>
      text.substring(0, 1).toUpperCase() + text.substring(1);
}

/// Um assunto: estado em cima (abre os itens), onde o paciente vê e a ação.
class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    super.key,
    required this.category,
    required this.busy,
    required this.onOpen,
    required this.onToggle,
    required this.onFilms,
    required this.onRetry,
  });

  final ReleaseCategory category;
  final bool busy;
  final VoidCallback onOpen;
  final ValueChanged<ReleaseItem> onToggle;
  final VoidCallback onFilms;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kind = category.kind;
    final films = kind == ReleaseKind.films;
    final failed = category.items?.hasError ?? false;
    final list = films || failed ? null : category.list;
    final loading = !category.blocked && !films && !failed && list == null;

    // Item único (resultados; um só perfil) resolve no próprio cartão.
    final single = list != null &&
            list.length == 1 &&
            (kind == ReleaseKind.results || kind == ReleaseKind.personality)
        ? list.single
        : null;
    final tap = category.blocked || failed || loading
        ? null
        : films
            ? onFilms
            : onOpen;

    final subtitle = category.blocked
        ? 'Bloqueado pelo plano da clínica.'
        : failed
            ? 'Não foi possível carregar.'
            : loading
                ? 'Carregando…'
                : list == null
                    ? null
                    : list.isEmpty
                        ? (kind == ReleaseKind.results ? null : kind.emptyText)
                        : single == null
                            ? 'O paciente vê ${category.released} de '
                                '${category.total}'
                            : single.released && single.releasedAt != null
                                ? 'Liberado em '
                                    '${formatReleaseDate(single.releasedAt!)}'
                                : null;

    final revocable = category.revocable;
    Widget? action;
    if (revocable != null) {
      // Bloqueado pelo plano, mas liberado: só dá para revogar.
      action = ReleaseButton(
        released: true,
        target: kind.title,
        busy: busy,
        onPressed: () => onToggle(revocable),
      );
    } else if (failed) {
      action = TextButton(
        onPressed: onRetry,
        child: const Text('Tentar de novo'),
      );
    } else if (films && !category.blocked) {
      action = FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
        onPressed: onFilms,
        child: const Text('Indicar ao paciente'),
      );
    } else if (single != null) {
      action = ReleaseButton(
        released: single.released,
        target: kind.title,
        busy: busy,
        onPressed: () => onToggle(single),
      );
    } else if (list != null && list.isNotEmpty) {
      action = OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
        onPressed: onOpen,
        child: Text('Ver itens', semanticsLabel: 'Ver itens: ${kind.title}'),
      );
    }

    return ClayCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.xlAll),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: tap,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  ReleaseRing(category: category),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          kind.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        if (list != null) ...[
                          const SizedBox(height: 4),
                          ReleaseStateChip(state: category.state),
                        ],
                        if (subtitle != null && subtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (tap != null)
                    Icon(Icons.chevron_right_rounded,
                        color: theme.colorScheme.onSurfaceVariant),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.md, AppSpacing.xs, AppSpacing.md, AppSpacing.xs),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              // O botão dos filmes é longo: vai embaixo do texto.
              child: films && action != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const SizedBox(height: AppSpacing.xs),
                        ReleaseWhere(kind.where),
                        const SizedBox(height: AppSpacing.xs),
                        action,
                      ],
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) => Row(
                        children: [
                          Expanded(child: ReleaseWhere(kind.where)),
                          if (action != null) ...[
                            const SizedBox(width: AppSpacing.sm),
                            // Texto grande quebra dentro do botão.
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                  maxWidth: constraints.maxWidth * 0.62),
                              child: action,
                            ),
                          ],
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
