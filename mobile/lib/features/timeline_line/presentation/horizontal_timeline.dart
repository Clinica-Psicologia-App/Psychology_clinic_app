// A linha do tempo deitada, a mesma para psicóloga e paciente: períodos como
// marcos, um ponto por acontecimento, arraste para os lados e botões ‹ ›.
// Só desenha o que recebe: quem monta os marcos e os textos é cada tela.
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../core/theme/app_animations.dart';
import '../../../core/theme/app_breakpoints.dart';
import 'timeline_look.dart';

/// Um período da linha.
class TimelineMark {
  const TimelineMark({
    required this.id,
    required this.label,
    this.addable = true,
    this.caption,
    this.entries = const [],
  });

  final String id;
  final String label;

  /// `false`: começo, fim ou período que só mostra o que já existe.
  final bool addable;

  /// Texto sob o ponto de começo ou fim (o ano).
  final String? caption;

  /// Em ordem cronológica.
  final List<TimelineEntry> entries;
}

/// Um acontecimento na linha.
class TimelineEntry {
  const TimelineEntry({
    required this.id,
    required this.when,
    required this.title,
    this.sensitive = false,
  });

  final String id;
  final String when;
  final String title;
  final bool sensitive;

  String get semanticsLabel => [
        title,
        if (when.isNotEmpty) when,
        if (sensitive) 'conteúdo sensível',
      ].join(', ');
}

/// A ordem dentro do marco "Nascimento", igual nas duas telas: o que não tem
/// idade (ou tem 0) é o próprio nascer e vem antes. Cada grupo guarda a ordem
/// em que chegou.
List<T> birthMomentFirst<T>(Iterable<T> events, int? Function(T) ageOf) {
  bool atBirth(T e) => (ageOf(e) ?? 0) == 0;
  return [...events.where(atBirth), ...events.where((e) => !atBirth(e))];
}

const _hint = 'Arraste para os lados. Toque num marco para registrar.';

class HorizontalTimeline extends StatefulWidget {
  const HorizontalTimeline({
    super.key,
    required this.marks,
    required this.onMark,
    required this.onEntry,
    this.highlightId,
    this.compact = false,
  });

  /// Sem acontecimentos: colunas baixas, para o que vem depois caber na tela.
  final bool compact;

  final List<TimelineMark> marks;
  final ValueChanged<TimelineMark> onMark;
  final ValueChanged<TimelineEntry> onEntry;

  /// Acontecimento recém-salvo: a linha rola até ele e o destaca.
  final String? highlightId;

  @override
  State<HorizontalTimeline> createState() => _HorizontalTimelineState();
}

class _HorizontalTimelineState extends State<HorizontalTimeline> {
  final _scroll = ScrollController();
  final _highlightKey = GlobalKey();
  String? _shown;

  @override
  void initState() {
    super.initState();
    _revealHighlight();
  }

  @override
  void didUpdateWidget(HorizontalTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    _revealHighlight();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Leva a linha (só ela, não a página) até o ponto salvo, uma vez.
  void _revealHighlight() {
    final id = widget.highlightId;
    if (id == null || id == _shown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final box = _highlightKey.currentContext?.findRenderObject();
      if (box == null) return;
      _shown = id;
      final target = RenderAbstractViewport.of(box)
          .getOffsetToReveal(box, .5)
          .offset
          .clamp(0.0, _scroll.position.maxScrollExtent);
      _go(target);
    });
  }

  void _go(double offset) {
    final duration = AppAnimations.resolve(context, AppAnimations.page);
    if (duration == Duration.zero) {
      _scroll.jumpTo(offset);
    } else {
      _scroll.animateTo(
        offset,
        duration: duration,
        curve: AppAnimations.standardCurve,
      );
    }
  }

  void _step(int direction) {
    if (!_scroll.hasClients) return;
    _go((_scroll.offset + direction * 300)
        .clamp(0.0, _scroll.position.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    // O desenho cresce com a letra; acima de 1,6 a letra da linha para.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.6,
      child: Builder(builder: (context) {
        final k = math.max(1.0, MediaQuery.textScalerOf(context).scale(14) / 14);
        final metrics = _Metrics(k,
            compact: widget.compact &&
                widget.marks.every((m) => m.entries.isEmpty),
            // >= 1024 px: períodos mais enxutos, para a linha toda caber.
            slim: AppBreakpoints.isWide(context));
        // [widthScale] > 1 (só >= 1024 px): os períodos se alargam e a linha
        // vai de uma ponta à outra da tela, em vez de parar no meio.
        Widget scroller(double widthScale) => ScrollConfiguration(
              // No computador, arrastar com o mouse também vale.
              behavior: ScrollConfiguration.of(context).copyWith(
                scrollbars: false,
                dragDevices: PointerDeviceKind.values.toSet(),
              ),
              child: SingleChildScrollView(
                key: const ValueKey('timeline-scroll'),
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    for (var i = 0; i < widget.marks.length; i++) ...[
                      if (i > 0) _Joint(metrics),
                      Semantics(
                        sortKey: OrdinalSortKey(i.toDouble()),
                        explicitChildNodes: true,
                        child: _Segment(
                          mark: widget.marks[i],
                          metrics: metrics,
                          widthOverride: widthScale == 1
                              ? null
                              : metrics.width(widget.marks[i]) * widthScale,
                          first: i == 0,
                          last: i == widget.marks.length - 1,
                          // Alterna acima e abaixo ao longo da linha toda.
                          startAbove: widget.marks
                              .take(i)
                              .fold(0, (n, m) => n + m.entries.length)
                              .isEven,
                          highlightId: widget.highlightId,
                          highlightKey: _highlightKey,
                          onMark: widget.onMark,
                          onEntry: widget.onEntry,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );

        Widget hintRow({required bool withArrows}) {
          final hintText = withArrows
              ? _hint
              : 'Toque num marco para registrar.';
          final inner = Text(
            hintText,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, height: 1.35, color: p.ink2),
          );
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: withArrows
                ? Row(
                    children: [
                      TimelineSquareButton(
                        icon: Icons.chevron_left_rounded,
                        label: 'Anterior',
                        onPressed: () => _step(-1),
                      ),
                      Expanded(
                        child: Padding(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 8),
                          child: inner,
                        ),
                      ),
                      TimelineSquareButton(
                        icon: Icons.chevron_right_rounded,
                        label: 'Próximo',
                        onPressed: () => _step(1),
                      ),
                    ],
                  )
                : inner,
          );
        }

        if (AppBreakpoints.isWide(context)) {
          return LayoutBuilder(builder: (context, box) {
            final n = widget.marks.length;
            final base = [for (final m in widget.marks) metrics.width(m)];
            final sum = base.fold<double>(0, (a, b) => a + b);
            final free = box.maxWidth - 28 - (n > 1 ? (n - 1) * 8.0 : 0);
            final fits = sum > 0 && free >= sum - 0.5;
            return Column(
              children: [
                scroller(fits ? free / sum : 1),
                const SizedBox(height: 10),
                hintRow(withArrows: !fits),
              ],
            );
          });
        }
        return Column(
          children: [
            scroller(1),
            const SizedBox(height: 10),
            hintRow(withArrows: true),
          ],
        );
      }),
    );
  }
}

/// Medidas que dependem do tamanho da letra.
class _Metrics {
  _Metrics(this.k, {this.compact = false, this.slim = false});

  final double k;
  final bool compact;
  final bool slim;

  double get chip => 56 * k;
  double get card => compact ? 0 : 104 * k;
  static const stem = 36.0;
  static const touch = 48.0;

  /// Centro vertical da linha.
  double get line => 6 + chip + 8 + card + (compact ? 0 : stem) + touch / 2;

  /// Compacta, sob a linha fica só o ano do começo e do fim.
  double get height =>
      line + (compact ? 28 + 22 * k : touch / 2 + stem + card) + 8;

  double get eventWidth => 156 * math.min(k, 1.3);

  /// Distância entre pontos vizinhos (um acima, outro abaixo).
  double get gap => eventWidth / 2 + 24;

  double width(TimelineMark mark) {
    final base = !mark.addable && mark.entries.isEmpty
        ? (slim ? 140.0 : 150.0)
        : mark.label.length > 18
            ? (slim ? 250.0 : 270.0)
            : (slim ? (mark.label.length >= 12 ? 188.0 : 166.0) : 190.0);
    if (mark.entries.isEmpty) return base * math.min(k, 1.3);
    final used = eventWidth + 16 + (mark.entries.length - 1) * gap;
    return math.max(base * math.min(k, 1.3), used);
  }
}

/// Vão entre dois períodos, com a linha passando.
class _Joint extends StatelessWidget {
  const _Joint(this.metrics);

  final _Metrics metrics;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 8,
        height: metrics.height,
        child: Stack(children: [
          Positioned(
            left: 0,
            right: 0,
            top: metrics.line - 2,
            height: 4,
            child: ColoredBox(color: TimelinePalette.of(context).accent),
          ),
        ]),
      );
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.mark,
    required this.metrics,
    this.widthOverride,
    required this.first,
    required this.last,
    required this.startAbove,
    required this.highlightId,
    required this.highlightKey,
    required this.onMark,
    required this.onEntry,
  });

  final TimelineMark mark;
  final _Metrics metrics;
  final double? widthOverride;
  final bool first;
  final bool last;
  final bool startAbove;
  final String? highlightId;
  final GlobalKey highlightKey;
  final ValueChanged<TimelineMark> onMark;
  final ValueChanged<TimelineEntry> onEntry;

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    final width = widthOverride ?? metrics.width(mark);
    final line = metrics.line;
    // Começo e fim: ponto neutro (e o ano), com ou sem o "+".
    final empty = mark.entries.isEmpty;
    final anchor = empty && (!mark.addable || mark.caption != null);
    final used = metrics.eventWidth + (mark.entries.length - 1) * metrics.gap;
    final firstCenter = (width - used) / 2 + metrics.eventWidth / 2;
    return SizedBox(
      width: width,
      height: metrics.height,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: p.panel,
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
          Positioned(
            // Nas pontas, a linha começa e termina no primeiro e no último
            // ponto (sem acontecimento, no meio do período).
            left: first ? (empty ? width / 2 : firstCenter) : 0,
            right: last ? (empty ? width / 2 : firstCenter) : 0,
            top: line - 2,
            height: 4,
            child: ColoredBox(
                key: ValueKey('timeline-line-${mark.id}'), color: p.accent),
          ),
          Positioned(
            left: 6,
            right: 6,
            top: 6,
            height: metrics.chip,
            child: _MarkChip(mark: mark, onTap: () => onMark(mark)),
          ),
          if (anchor) ...[
            Positioned(
              left: width / 2 - 11,
              top: line - 11,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: p.neutral,
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: p.panel,
                      width: 4,
                      strokeAlign: BorderSide.strokeAlignOutside),
                ),
              ),
            ),
            if (mark.caption != null)
              Positioned(
                left: 0,
                right: 0,
                top: line + 28,
                child: Text(
                  mark.caption!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: p.ink2),
                ),
              ),
          ],
          for (var i = 0; i < mark.entries.length; i++)
            Positioned(
              left: firstCenter + i * metrics.gap - metrics.eventWidth / 2,
              width: metrics.eventWidth,
              top: (i.isEven == startAbove)
                  ? line + 24 - (metrics.card + _Metrics.stem + _Metrics.touch)
                  : line - 24,
              height: metrics.card + _Metrics.stem + _Metrics.touch,
              child: Semantics(
                sortKey: OrdinalSortKey(i + 1.0),
                child: _EventNode(
                  key: mark.entries[i].id == highlightId ? highlightKey : null,
                  entry: mark.entries[i],
                  above: i.isEven == startAbove,
                  fresh: mark.entries[i].id == highlightId,
                  metrics: metrics,
                  onTap: () => onEntry(mark.entries[i]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MarkChip extends StatelessWidget {
  const _MarkChip({required this.mark, required this.onTap});

  final TimelineMark mark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: mark.addable ? p.strongBorder : p.border),
    );
    final body = Padding(
      padding: const EdgeInsets.only(left: 12, right: 4),
      child: Row(
        children: [
          Flexible(
            child: Text(
              mark.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: mark.label.length > 18 ? 12.5 : 14,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: p.ink),
            ),
          ),
          if (mark.addable)
            SizedBox(
              width: 48,
              height: 48,
              child: Center(
                child: Container(
                  width: 30,
                  height: 30,
                  decoration:
                      BoxDecoration(color: p.accent, shape: BoxShape.circle),
                  child: Icon(Icons.add, size: 20, color: p.onAccent),
                ),
              ),
            ),
        ],
      ),
    );
    return Semantics(
      sortKey: const OrdinalSortKey(0),
      container: true,
      button: mark.addable,
      // Com "+", o leitor de tela diz o que o toque faz; o ano é lido no
      // texto sob o ponto.
      label: mark.addable
          ? 'Adicionar acontecimento em ${mark.label}'
          : mark.caption == null
              ? mark.label
              : '${mark.label}, ${mark.caption}',
      excludeSemantics: true,
      onTap: mark.addable ? onTap : null,
      child: Material(
        key: ValueKey('timeline-mark-${mark.id}'),
        color: p.card,
        shape: shape,
        child: mark.addable
            ? InkWell(onTap: onTap, customBorder: shape, child: body)
            : body,
      ),
    );
  }
}

class _EventNode extends StatelessWidget {
  const _EventNode({
    super.key,
    required this.entry,
    required this.above,
    required this.fresh,
    required this.metrics,
    required this.onTap,
  });

  final TimelineEntry entry;
  final bool above;
  final bool fresh;
  final _Metrics metrics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    Widget dot = Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: p.accent,
            shape: BoxShape.circle,
            boxShadow: [
              if (fresh) BoxShadow(color: p.accent, spreadRadius: 7),
              BoxShadow(color: p.panel, spreadRadius: 4),
            ],
          ),
          child: entry.sensitive
              ? Icon(Icons.lock, size: 12, color: p.onAccent)
              : null,
    );
    if (fresh) {
      // Entrada do ponto salvo.
      dot = TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: AppAnimations.resolve(context, AppAnimations.emphasis),
        curve: Curves.easeOutBack,
        builder: (_, value, child) =>
            Transform.scale(scale: value, child: child),
        child: dot,
      );
    }
    // Os 48 px inteiros respondem ao toque.
    final point = MetaData(
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: _Metrics.touch,
        height: _Metrics.touch,
        child: Center(child: dot),
      ),
    );
    final card = SizedBox(
      height: metrics.card,
      width: metrics.eventWidth,
      child: Align(
        alignment: above ? Alignment.bottomCenter : Alignment.topCenter,
        child: Container(
          width: metrics.eventWidth,
          padding: EdgeInsets.symmetric(
              horizontal: fresh ? 9 : 10, vertical: fresh ? 6 : 7),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(14),
            // Salvo agora: borda grossa e anel no ponto (não só cor).
            border: Border.all(
                color: fresh ? p.strongBorder : p.border, width: fresh ? 2 : 1),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(entry.when,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: p.accent)),
              Text(entry.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 14,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: p.ink)),
              if (entry.sensitive)
                Text('Conteúdo sensível',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, height: 1.3, color: p.ink2)),
            ],
          ),
        ),
      ),
    );
    final stem = SizedBox(
      height: _Metrics.stem,
      // A haste entra no quadro do ponto até encostar nele.
      child: OverflowBox(
        maxHeight: _Metrics.stem + 13,
        alignment: above ? Alignment.topCenter : Alignment.bottomCenter,
        child: Container(
            width: 2, height: _Metrics.stem + 13, color: p.accent),
      ),
    );
    return Semantics(
      button: true,
      label: entry.semanticsLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        key: ValueKey('timeline-event-${entry.id}'),
        behavior: HitTestBehavior.deferToChild,
        onTap: onTap,
        child: Column(
          // O ponto é pintado depois da haste.
          verticalDirection:
              above ? VerticalDirection.down : VerticalDirection.up,
          children: [card, stem, point],
        ),
      ),
    );
  }
}
