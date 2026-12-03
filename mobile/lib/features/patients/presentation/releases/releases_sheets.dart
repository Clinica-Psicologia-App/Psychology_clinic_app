import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_animations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/app_header/app_header_theme.dart';
import '../../../initial_assessment/presentation/widgets/timeline_event_editor.dart';
import '../../../initial_assessment/providers/initial_assessment_providers.dart';
import '../../../patient_journey/domain/journey_step_availability.dart';
import '../../../patient_journey/domain/journey_step_id.dart';
import '../../../profile/domain/profile_role.dart';
import 'releases_actions.dart';
import 'releases_summary.dart';
import 'releases_widgets.dart';

/// Folha com os itens de um assunto.
Future<void> showReleaseItems(
  BuildContext context, {
  required String patientId,
  required ReleaseKind kind,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => ReleaseItemsSheet(patientId: patientId, kind: kind),
  );
}

class ReleaseItemsSheet extends ConsumerStatefulWidget {
  const ReleaseItemsSheet({
    super.key,
    required this.patientId,
    required this.kind,
  });

  final String patientId;
  final ReleaseKind kind;

  @override
  ConsumerState<ReleaseItemsSheet> createState() => _ReleaseItemsSheetState();
}

class _ReleaseItemsSheetState extends ConsumerState<ReleaseItemsSheet> {
  String? _busy;

  /// Há uma confirmação aberta ou uma gravação em andamento.
  bool _pending = false;

  /// O aviso aparece dentro da folha: o do rodapé da tela ficaria atrás dela.
  ReleaseNotice? _notice;
  Timer? _noticeTimer;

  @override
  void dispose() {
    _noticeTimer?.cancel();
    super.dispose();
  }

  Future<void> _toggle(ReleaseItem item) async {
    if (_pending) return;
    _pending = true;
    setState(() => _notice = null);
    final notice = await confirmAndApply(
      context,
      patientId: widget.patientId,
      kind: widget.kind,
      item: item,
      onConfirmed: () {
        if (mounted) setState(() => _busy = item.id);
      },
    );
    _pending = false;
    if (!mounted) return;
    setState(() {
      _busy = null;
      _notice = notice;
    });
    _noticeTimer?.cancel();
    if (notice != null && !notice.failed) {
      _noticeTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _notice = null);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category =
        ref.watch(patientReleasesProvider(widget.patientId)).of(widget.kind);
    final list = category.list;
    final failed = category.items?.hasError ?? false;
    final timeline = widget.kind == ReleaseKind.timeline;
    final notice = _notice;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
              children: [
                Row(
                  children: [
                    ReleaseRing(category: category),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              widget.kind.title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (list != null && !failed)
                            ReleaseStateChip(
                              state: category.state,
                              label: '${category.state.label} · '
                                  '${category.released} de ${category.total}',
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Fechar',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                ReleaseWhere('O paciente vê em: ${widget.kind.where}'),
                if (timeline) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Para mostrar ou esconder, abra o acontecimento e use a '
                    'chave "Mostrar ao paciente".',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                if (failed)
                  _SheetMessage(
                    'Não foi possível carregar.',
                    action: TextButton(
                      onPressed: () =>
                          refreshReleases(ref, widget.patientId, widget.kind),
                      child: const Text('Tentar de novo'),
                    ),
                  )
                else if (list == null)
                  const Padding(
                    padding: EdgeInsets.all(AppSpacing.xl),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (list.isEmpty)
                  _SheetMessage(widget.kind.emptyText)
                else
                  for (final (index, item) in list.indexed) ...[
                    if (item.group != null &&
                        (index == 0 || list[index - 1].group != item.group))
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.md),
                        child: Semantics(
                          header: true,
                          child: Text(
                            item.group!,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    const Divider(height: 1),
                    _ItemRow(
                      key: ValueKey(item.id),
                      item: item,
                      action: timeline
                          ? OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 48),
                              ),
                              onPressed: () => showTimelineEventEditor(
                                context: context,
                                ctx: InitialAssessmentContext(
                                  role: releasesRole,
                                  patientId: widget.patientId,
                                ),
                                entry: item.entry,
                              ),
                              child: Text('Abrir',
                                  semanticsLabel: 'Abrir ${item.title}'),
                            )
                          : ReleaseButton(
                              released: item.released,
                              target: item.title,
                              busy: _busy == item.id,
                              onPressed:
                                  _busy == null ? () => _toggle(item) : null,
                            ),
                    ),
                  ],
              ],
            ),
          ),
          if (notice != null) ReleaseNoticeBar(notice),
        ],
      ),
    );
  }
}

class ReleaseNoticeBar extends StatelessWidget {
  const ReleaseNoticeBar(this.notice, {super.key});

  final ReleaseNotice notice;

  @override
  Widget build(BuildContext context) {
    final background =
        notice.failed ? AppColors.errorContainer : AppColors.successContainer;
    final foreground =
        notice.failed ? AppColors.error : AppColors.onSuccessContainer;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        color: background,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Icon(notice.failed ? Icons.error_outline : Icons.check_circle,
                color: foreground, size: 20),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                notice.message,
                style:
                    TextStyle(color: foreground, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetMessage extends StatelessWidget {
  const _SheetMessage(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Column(
        children: [
          Text(text, textAlign: TextAlign.center),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// Uma linha; pisca quando o estado dela muda.
class _ItemRow extends StatefulWidget {
  const _ItemRow({super.key, required this.item, required this.action});

  final ReleaseItem item;
  final Widget action;

  @override
  State<_ItemRow> createState() => _ItemRowState();
}

class _ItemRowState extends State<_ItemRow> {
  int _changes = 0;

  @override
  void didUpdateWidget(_ItemRow old) {
    super.didUpdateWidget(old);
    if (old.item.released != widget.item.released) _changes++;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (item.subtitle != null && item.subtitle!.isNotEmpty)
                  Text(
                    item.subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                if (item.released)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check,
                          size: 15, color: AppColors.success),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          item.releasedAt == null
                              ? 'Liberado'
                              : 'Liberado em '
                                  '${formatReleaseDate(item.releasedAt!)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.success,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          widget.action,
        ],
      ),
    );
    if (_changes == 0 || !AppAnimations.shouldAnimate(context)) return content;
    return TweenAnimationBuilder<double>(
      key: ValueKey(_changes),
      tween: Tween(begin: 1, end: 0),
      duration: const Duration(milliseconds: 700),
      builder: (_, value, child) => ColoredBox(
        color: AppColors.turquoise.withValues(alpha: 0.22 * value),
        child: child,
      ),
      child: content,
    );
  }
}

/// "Ver prévia": o resumo do que o paciente encontra, no lilás do ambiente
/// dele. É um desenho com os mesmos dados, não a tela do paciente.
Future<void> showReleasePreview(
  BuildContext context, {
  required String patientId,
  required String name,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    builder: (_) => ReleasePreviewSheet(patientId: patientId, name: name),
  );
}

const _blockedForPatient = 'Módulo bloqueado pelo plano da clínica.';

class ReleasePreviewSheet extends ConsumerWidget {
  const ReleasePreviewSheet({
    super.key,
    required this.patientId,
    required this.name,
  });

  final String patientId;
  final String name;

  /// Resultados e mapa mental são duas portas no app do paciente, com regras
  /// diferentes: valem as da própria trilha dele.
  _PreviewLine _trailLine(
    ReleasesSummary summary,
    JourneyStepId id, {
    required String title,
    required String available,
    IconData? icon,
  }) {
    final step = summary.patientStep(id);
    final visible =
        step != null && step.availability != JourneyStepAvailability.blocked;
    return _PreviewLine(
      kind: ReleaseKind.results,
      icon: icon,
      title: title,
      text: step == null
          ? 'Carregando…'
          : visible
              ? available
              : step.progressHint ?? _blockedForPatient,
      visible: visible,
    );
  }

  List<_PreviewLine> _lines(
    ReleasesSummary summary,
    ReleaseCategory category,
  ) {
    final kind = category.kind;
    if (kind == ReleaseKind.results) {
      return [
        _trailLine(
          summary,
          JourneyStepId.results,
          title: 'Resultados dos questionários',
          available: 'Resultados dos questionários disponíveis.',
        ),
        _trailLine(
          summary,
          JourneyStepId.mentalMap,
          title: 'Mapa mental',
          available: 'Mapa mental disponível.',
          icon: Icons.hub_outlined,
        ),
      ];
    }
    final n = category.released;
    final title = switch (kind) {
      ReleaseKind.questionnaires => 'Questionários',
      ReleaseKind.resources => 'Biblioteca · Meus recursos',
      ReleaseKind.films => 'Biblioteca terapêutica',
      ReleaseKind.timeline => 'Infográfico',
      ReleaseKind.personality => 'Personalidade',
      ReleaseKind.results => '',
    };
    _PreviewLine line(String text, {required bool visible}) => _PreviewLine(
          kind: kind,
          title: title,
          text: text,
          visible: visible,
        );
    if (category.blocked) {
      return [line(_blockedForPatient, visible: false)];
    }
    if (kind == ReleaseKind.films) {
      return [line('Esta prévia não mostra filmes.', visible: false)];
    }
    final done = summary.completedQuestionnaires;
    final text = switch (kind) {
      ReleaseKind.questionnaires => n == 0
          ? 'Nenhum instrumento foi liberado para você.'
          : done == null
              ? '$n instrumento(s) liberado(s).'
              : done >= n
                  ? 'Todos os instrumentos disponíveis foram concluídos.'
                  : '$done de $n instrumento(s) concluído(s).',
      ReleaseKind.resources => n == 0
          ? 'Nenhum recurso liberado para você ainda.'
          : '$n recurso(s) liberado(s).',
      ReleaseKind.timeline => n == 0
          ? 'Seu psicólogo ainda não liberou acontecimentos para este '
              'infográfico.'
          : '$n acontecimento(s) no infográfico.',
      ReleaseKind.personality => n == 0
          ? 'O cartão não aparece no início.'
          : 'O cartão aparece no início (só as faixas).',
      ReleaseKind.results || ReleaseKind.films => '',
    };
    return [line(text, visible: n > 0)];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final summary = ref.watch(patientReleasesProvider(patientId));
    final ambient = AppHeaderTheme.of(context, ProfileRole.patient);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [ambient.start, ambient.end],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md, AppSpacing.md, AppSpacing.xs, AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Prévia · ambiente do paciente',
                          style: theme.textTheme.labelMedium
                              ?.copyWith(color: Colors.white),
                        ),
                        Semantics(
                          header: true,
                          child: Text(
                            'Como $name vê',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar',
                    color: Colors.white,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              children: [
                for (final category in summary.categories)
                  for (final line in _lines(summary, category))
                    MergeSemantics(
                      child: Opacity(
                        opacity: line.visible ? 1 : 0.65,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.sm),
                          child: Row(
                            children: [
                              ReleaseIconTile(kind: line.kind, icon: line.icon),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      line.title,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                              fontWeight: FontWeight.w700),
                                    ),
                                    Text(line.text,
                                        style: theme.textTheme.bodySmall),
                                  ],
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              // Filmes: não se sabe se o paciente vê algo.
                              if (line.kind != ReleaseKind.films)
                                Icon(
                                  line.visible
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 20,
                                  semanticLabel: line.visible
                                      ? 'Visível ao paciente'
                                      : 'Não visível ao paciente',
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewLine {
  const _PreviewLine({
    required this.kind,
    required this.title,
    required this.text,
    required this.visible,
    this.icon,
  });

  final ReleaseKind kind;
  final IconData? icon;
  final String title;
  final String text;
  final bool visible;
}
