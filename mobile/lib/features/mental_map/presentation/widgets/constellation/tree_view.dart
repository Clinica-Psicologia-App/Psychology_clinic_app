// Um nível da árvore radial: pai, foco, ramos, linhas de luz e a troca de
// nível (só transform + opacidade), como no protótipo aprovado. Só apresenta:
// rótulos, ramos e ações vêm da árvore de dados já pronta.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OrdinalSortKey;

import 'constellation_model.dart';
import 'constellation_painter.dart' show constellationDashedPath;
import 'tree_layout.dart';

/// Duração da troca de nível (todas as etapas cabem aqui).
const Duration kTreeTransition = Duration(milliseconds: 680);

const _navy = Color(0xFF0D1B3D);
const _brand = [Color(0xFF00B2A9), Color(0xFF3B82F6), Color(0xFF7B5CF6)];

class TreeColors {
  const TreeColors(this.dark);
  final bool dark;

  Color get ink => dark ? Colors.white : _navy;
  Color get ink2 =>
      dark ? Colors.white.withValues(alpha: .76) : const Color(0xFF4A5568);
  Color get glass => dark ? Colors.white.withValues(alpha: .10) : Colors.white;
  Color get border => dark
      ? Colors.white.withValues(alpha: .18)
      : const Color(0xFFCBD7EC);
  Color get labelBg =>
      dark ? _navy.withValues(alpha: .78) : Colors.white.withValues(alpha: .88);
}

/// Uma bolinha do nível (pai, foco ou ramo).
class TreeBubble {
  const TreeBubble({
    required this.key,
    required this.title,
    required this.color,
    required this.semanticsLabel,
    this.sub,
    this.icon,
    this.count,
    this.isAction = false,
    this.isPending = false,
    this.initials,
    this.onTap,
  });

  /// Identidade entre níveis (id do nó na árvore): a bolinha "voa" de onde
  /// estava para o lugar novo.
  final String key;

  /// Nome completo (o rótulo pode cortar; o leitor de tela lê inteiro).
  final String title;
  final String? sub;
  final Color color;
  final IconData? icon;

  /// Quantidade de ramos, mostrada dentro da bolinha.
  final int? count;
  final bool isAction;
  final bool isPending;

  /// Pai = centro do mapa: iniciais no lugar do ícone.
  final String? initials;
  final String semanticsLabel;
  final VoidCallback? onTap;
}

/// Rótulo já medido: o desenho usa exatamente estes tamanhos.
class TreeLabel {
  const TreeLabel({
    required this.title,
    required this.sub,
    required this.titleStyle,
    required this.subStyle,
    required this.size,
  });

  final String title;
  final String? sub;
  final TextStyle titleStyle;
  final TextStyle subStyle;
  final Size size;
}

const _labelPad = EdgeInsets.symmetric(horizontal: 5, vertical: 2);

/// Deixa o nome quebrar depois de "/" (esquemas com dois nomes).
String treeBreakable(String s) => s.replaceAll('/', '/​');

/// Diminui a letra até a maior palavra de [text] caber em [maxWidth]: nenhum
/// rótulo quebra no meio de uma palavra.
TextStyle fitWords(
  BuildContext context,
  String text,
  TextStyle style,
  double maxWidth,
) {
  final tp = TextPainter(
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  );
  var out = style;
  for (var k = 1.0; k >= .55; k -= .03) {
    out = style.copyWith(fontSize: style.fontSize! * k);
    tp.text = TextSpan(text: text, style: out);
    tp.layout();
    if (tp.minIntrinsicWidth <= maxWidth - .5) break;
  }
  tp.dispose();
  return out;
}

TreeLabel measureTreeLabel(
  BuildContext context, {
  required String title,
  required String? sub,
  required double maxWidth,
  required double titleSize,
  required double subSize,
}) {
  final base = DefaultTextStyle.of(context).style;
  final scaler = MediaQuery.textScalerOf(context);
  final text = treeBreakable(title);
  final inner = maxWidth - _labelPad.horizontal;
  final titleStyle = fitWords(
      context,
      text,
      base.merge(TextStyle(
          fontSize: titleSize, height: 1.22, fontWeight: FontWeight.w700)),
      inner);
  var subStyle = base.merge(TextStyle(
      fontSize: subSize, height: 1.35, fontWeight: FontWeight.w400));
  if (sub != null && sub.isNotEmpty) {
    subStyle = fitWords(context, sub, subStyle, inner);
  }

  TextPainter paint(String s, TextStyle style) => TextPainter(
        text: TextSpan(text: s, style: style),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 3,
        ellipsis: '…',
      )..layout(maxWidth: inner);

  final tp = paint(text, titleStyle);
  double widest(TextPainter p) => p
      .computeLineMetrics()
      .fold(0.0, (a, l) => l.width > a ? l.width : a);
  var w = widest(tp);
  var h = tp.height;
  tp.dispose();
  if (sub != null && sub.isNotEmpty) {
    final sp = paint(sub, subStyle);
    final sw = widest(sp);
    if (sw > w) w = sw;
    h += sp.height;
    sp.dispose();
  }
  final width = w.ceilToDouble() + 2 + _labelPad.horizontal;
  return TreeLabel(
    title: text,
    sub: sub == null || sub.isEmpty ? null : sub,
    titleStyle: titleStyle,
    subStyle: subStyle,
    size: Size(width > maxWidth ? maxWidth : width,
        h.ceilToDouble() + _labelPad.vertical),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.label, this.colors);
  final TreeLabel label;
  final TreeColors colors;

  @override
  Widget build(BuildContext context) => Container(
        width: label.size.width,
        height: label.size.height,
        padding: _labelPad,
        decoration: BoxDecoration(
          color: colors.labelBg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: OverflowBox(
          alignment: Alignment.topCenter,
          maxHeight: double.infinity,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(label.title,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: label.titleStyle.copyWith(color: colors.ink)),
              if (label.sub != null)
                Text(label.sub!,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: label.subStyle.copyWith(color: colors.ink2)),
            ],
          ),
        ),
      );
}

/// Nível pronto para desenhar.
class TreeFrame {
  const TreeFrame({
    required this.key,
    required this.layout,
    required this.up,
    required this.upLabel,
    required this.focus,
    required this.focusLabel,
    required this.kids,
    required this.kidLabels,
    required this.kidWidth,
  });

  final String key;
  final TreeLayout layout;
  final TreeBubble up;
  final TreeLabel? upLabel;
  final TreeBubble focus;
  final TreeLabel focusLabel;
  final List<TreeBubble> kids;
  final List<TreeLabel> kidLabels;
  final double kidWidth;

  /// Onde cada bolinha está (centro e raio), para a troca de nível.
  Map<String, TreeSpot> get spots => {
        up.key: TreeSpot(layout.up, kTreeUpRadius),
        focus.key: TreeSpot(layout.focus, layout.focusRadius),
        for (var i = 0; i < kids.length; i++)
          kids[i].key: TreeSpot(layout.kids[i], kTreeKidRadius),
      };
}

class TreeSpot {
  const TreeSpot(this.center, this.radius);
  final Offset center;
  final double radius;
}

double _step(double ms, double delay, double duration,
        [Curve curve = Curves.easeOutCubic]) =>
    curve.transform(((ms - delay) / duration).clamp(0.0, 1.0));

/// O nível atual (e, durante a troca, o anterior se desfazendo).
class TreeLevels extends StatelessWidget {
  const TreeLevels({
    super.key,
    required this.frame,
    required this.ghost,
    required this.from,
    required this.animation,
    required this.reduce,
    required this.dark,
    required this.focusNode,
  });

  final TreeFrame? frame;
  final TreeFrame? ghost;
  final Map<String, TreeSpot> from;
  final Animation<double> animation;
  final bool reduce;
  final bool dark;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final ms = reduce
            ? kTreeTransition.inMilliseconds.toDouble()
            : animation.value * kTreeTransition.inMilliseconds;
        final old = ghost;
        final fade = _step(ms, 0, 240);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            if (old != null && !reduce && fade < 1)
              Positioned.fill(
                key: const ValueKey('tree-ghost'),
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: ExcludeFocus(
                      child: Opacity(
                        opacity: 1 - fade,
                        child: Transform.scale(
                          scale: 1 - .14 * fade,
                          alignment: Alignment.topLeft,
                          origin: old.layout.focus,
                          child: _Level(
                            frame: old,
                            from: const {},
                            ms: kTreeTransition.inMilliseconds.toDouble(),
                            dark: dark,
                            reduce: true,
                            hidden: frame?.spots.keys.toSet() ?? const {},
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (frame != null)
              Positioned.fill(
                key: ValueKey('tree-level-${frame!.key}'),
                child: _Level(
                  frame: frame!,
                  from: from,
                  ms: ms,
                  dark: dark,
                  reduce: reduce,
                  focusNode: focusNode,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Level extends StatelessWidget {
  const _Level({
    required this.frame,
    required this.from,
    required this.ms,
    required this.dark,
    required this.reduce,
    this.focusNode,
    this.hidden = const {},
  });

  final TreeFrame frame;
  final Map<String, TreeSpot> from;
  final double ms;
  final bool dark;
  final bool reduce;
  final FocusNode? focusNode;
  final Set<String> hidden;

  /// Entrada de uma bolinha: vem de onde estava no nível anterior; sem posição
  /// anterior, de [fallback].
  Widget _fly({
    required String key,
    required TreeSpot to,
    required TreeSpot fallback,
    required double delay,
    required double duration,
    Curve curve = Curves.easeOutCubic,
    required Widget child,
  }) {
    final old = from[key];
    final start = old ?? fallback;
    final p = _step(ms, old == null ? delay : 0, duration, curve);
    final move = (start.center - to.center) * (1 - p);
    final scale0 = start.radius / to.radius;
    final scale = scale0 + (1 - scale0) * p;
    return Transform.translate(
      offset: move,
      child: Transform.scale(
        scale: scale < 0 ? 0 : scale,
        alignment: Alignment.topCenter,
        origin: Offset(0, to.radius),
        child: Opacity(
          opacity: old != null ? 1 : p.clamp(0.0, 1.0),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = frame.layout;
    final colors = TreeColors(dark);
    final r = l.focusRadius;
    final textIn = _step(ms, 200, 200);
    final children = <Widget>[
      Positioned.fill(
        child: ExcludeSemantics(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _LinesPainter(frame, ms, dark, reduce, hidden),
            ),
          ),
        ),
      ),
    ];

    // pai (com rótulo)
    if (!hidden.contains(frame.up.key)) {
      final label = frame.upLabel;
      final bubble = Rect.fromCircle(center: l.up, radius: kTreeUpRadius);
      final area = label == null ? bubble : bubble.expandToInclude(l.upLabel);
      final orbAt = bubble.topLeft - area.topLeft;
      children.add(Positioned.fromRect(
        rect: area,
        child: Semantics(
          sortKey: const OrdinalSortKey(1),
          child: _TreeButton(
            key: ValueKey('tree-up-${frame.up.key}'),
            bubble: frame.up,
            reduce: reduce,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: orbAt.dx,
                  top: orbAt.dy,
                  width: 48,
                  height: 48,
                  child: _fly(
                    key: frame.up.key,
                    to: TreeSpot(l.up, kTreeUpRadius),
                    fallback:
                        TreeSpot(l.up + const Offset(0, 12), kTreeUpRadius * .6),
                    delay: 80,
                    duration: 420,
                    child: _UpOrb(frame.up, colors),
                  ),
                ),
                if (label != null)
                  Positioned(
                    left: l.upLabel.left - area.left,
                    top: l.upLabel.top - area.top,
                    child: Opacity(opacity: textIn, child: _Label(label, colors)),
                  ),
              ],
            ),
          ),
        ),
      ));
    }

    // foco
    if (!hidden.contains(frame.focus.key)) {
      final w = frame.focusLabel.size.width < r * 2
          ? r * 2
          : frame.focusLabel.size.width;
      children.add(Positioned(
        left: l.focus.dx - w / 2,
        top: l.focus.dy - r,
        width: w,
        child: Semantics(
          key: ValueKey('tree-focus-${frame.focus.key}'),
          container: true,
          header: true,
          liveRegion: focusNode != null,
          sortKey: const OrdinalSortKey(2),
          label: frame.focus.semanticsLabel,
          excludeSemantics: true,
          child: Focus(
            focusNode: focusNode,
            skipTraversal: true,
            child: _fly(
              key: frame.focus.key,
              to: TreeSpot(l.focus, r),
              fallback: TreeSpot(l.focus, r * .4),
              delay: 0,
              duration: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _FocusOrb(frame.focus, r, colors),
                  const SizedBox(height: kTreeFocusGap),
                  Opacity(
                      opacity: textIn,
                      child: _Label(frame.focusLabel, colors)),
                ],
              ),
            ),
          ),
        ),
      ));
    }

    // ramos
    for (var i = 0; i < frame.kids.length; i++) {
      final k = frame.kids[i];
      if (hidden.contains(k.key)) continue;
      final at = l.kids[i];
      children.add(Positioned(
        left: at.dx - frame.kidWidth / 2,
        top: at.dy - kTreeKidRadius,
        width: frame.kidWidth,
        child: Semantics(
          sortKey: OrdinalSortKey(3.0 + i),
          child: _fly(
            key: k.key,
            to: TreeSpot(at, kTreeKidRadius),
            fallback: TreeSpot(l.focus, kTreeKidRadius * .2),
            delay: 140 + 30.0 * i,
            duration: 340,
            curve: Curves.easeOutBack,
            child: Center(
              child: _TreeButton(
                key: ValueKey('tree-node-${k.key}'),
                bubble: k,
                reduce: reduce,
                child: SizedBox(
                  width: frame.kidLabels[i].size.width < 52
                      ? 52
                      : frame.kidLabels[i].size.width,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _KidOrb(k, colors),
                      const SizedBox(height: kTreeKidGap),
                      _Label(frame.kidLabels[i], colors),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ));
    }

    return Semantics(
      explicitChildNodes: true,
      child: FocusTraversalGroup(
        child: Stack(clipBehavior: Clip.none, children: children),
      ),
    );
  }
}

/// Bolinha tocável: semântica de botão, foco de teclado e pulso ao tocar
/// (pendente e ação respondem ao toque mesmo sem abrir nível).
class _TreeButton extends StatefulWidget {
  const _TreeButton({
    super.key,
    required this.bubble,
    required this.reduce,
    required this.child,
  });

  final TreeBubble bubble;
  final bool reduce;
  final Widget child;

  @override
  State<_TreeButton> createState() => _TreeButtonState();
}

class _TreeButtonState extends State<_TreeButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 450));
  bool _focused = false;

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _tap() {
    final b = widget.bubble;
    if ((b.isPending || b.isAction) && !widget.reduce) _pulse.forward(from: 0);
    if (!b.isPending) b.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.bubble;
    return Semantics(
      button: true,
      enabled: !b.isPending,
      focusable: true,
      focused: _focused,
      label: b.semanticsLabel,
      onTap: b.isPending ? null : _tap,
      excludeSemantics: true,
      child: FocusableActionDetector(
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _tap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _tap,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: _focused
                  ? Border.all(color: const Color(0xFF0EA5A0), width: 2)
                  : null,
            ),
            child: ScaleTransition(
              scale: TweenSequence<double>([
                TweenSequenceItem(tween: Tween(begin: 1, end: 1.15), weight: 4),
                TweenSequenceItem(tween: Tween(begin: 1.15, end: 1), weight: 6),
              ]).animate(_pulse),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

BoxDecoration _orbDecoration(Color c, bool dark, {double glow = 14}) =>
    BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(
        center: const Alignment(-.3, -.4),
        radius: .95,
        colors: [
          Color.lerp(c, Colors.white, .45)!,
          c,
          Color.lerp(c, _navy, dark ? .62 : .25)!,
        ],
        stops: const [0, .6, 1],
      ),
      border: Border.all(color: Colors.white.withValues(alpha: .45), width: 1.5),
      boxShadow: [
        BoxShadow(
          color: c.withValues(alpha: dark ? .65 : .32),
          blurRadius: glow,
          offset: dark ? Offset.zero : const Offset(3, 5),
        ),
      ],
    );

class _KidOrb extends StatelessWidget {
  const _KidOrb(this.bubble, this.colors);
  final TreeBubble bubble;
  final TreeColors colors;

  @override
  Widget build(BuildContext context) {
    final c = bubble.color;
    final BoxDecoration deco;
    final Color ink;
    if (bubble.isAction) {
      ink = colors.ink;
      deco = BoxDecoration(
        shape: BoxShape.circle,
        color: colors.labelBg,
        border: Border.all(color: c, width: 2),
        boxShadow: [BoxShadow(color: c.withValues(alpha: .45), blurRadius: 10)],
      );
    } else if (bubble.isPending) {
      ink = colors.ink2;
      deco = BoxDecoration(
        shape: BoxShape.circle,
        color: colors.glass,
        border: Border.all(color: colors.border, width: 1.5),
      );
    } else {
      ink = Colors.white;
      deco = _orbDecoration(c, colors.dark);
    }
    final Widget inner;
    if (bubble.isAction) {
      inner = Icon(Icons.north_east_rounded, size: 24, color: ink);
    } else if (bubble.icon != null) {
      inner = Icon(bubble.icon, size: 24, color: ink);
    } else if (bubble.count != null) {
      inner = Text(
        '${bubble.count}',
        textScaler: TextScaler.noScaling,
        style:
            TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ink),
      );
    } else {
      inner = CustomPaint(size: const Size(24, 24), painter: _StarPainter(ink));
    }
    return Container(
      width: kTreeKidRadius * 2,
      height: kTreeKidRadius * 2,
      alignment: Alignment.center,
      decoration: deco,
      child: inner,
    );
  }
}

class _FocusOrb extends StatelessWidget {
  const _FocusOrb(this.bubble, this.radius, this.colors);
  final TreeBubble bubble;
  final double radius;
  final TreeColors colors;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: -7,
              top: -7,
              right: -7,
              bottom: -7,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: bubble.color.withValues(alpha: .7), width: 1.5),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: _orbDecoration(bubble.color, colors.dark, glow: 28),
                child: Icon(bubble.icon, size: radius * .92, color: Colors.white),
              ),
            ),
          ],
        ),
      );
}

class _UpOrb extends StatelessWidget {
  const _UpOrb(this.bubble, this.colors);
  final TreeBubble bubble;
  final TreeColors colors;

  @override
  Widget build(BuildContext context) {
    final root = bubble.initials != null;
    return CustomPaint(
      painter: _DashedRingPainter(bubble.color.withValues(alpha: .6)),
      child: Container(
        alignment: Alignment.center,
        decoration: root
            ? const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: _brand,
                ),
              )
            : _orbDecoration(bubble.color, colors.dark),
        child: root
            ? Text(
                bubble.initials!,
                textScaler: TextScaler.noScaling,
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white),
              )
            : Icon(bubble.icon, size: 22, color: Colors.white),
      ),
    );
  }
}

class _DashedRingPainter extends CustomPainter {
  const _DashedRingPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.drawPath(
      constellationDashedPath(size.width / 2 + 5, 0, 6.2831853, 4, 3),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = color,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DashedRingPainter old) => old.color != color;
}

/// Estrela de quatro pontas das folhas (a mesma do protótipo).
class _StarPainter extends CustomPainter {
  const _StarPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    const pts = [
      Offset(12, 3),
      Offset(14.2, 9.8),
      Offset(21, 12),
      Offset(14.2, 14.2),
      Offset(12, 21),
      Offset(9.8, 14.2),
      Offset(3, 12),
      Offset(9.8, 9.8),
    ];
    canvas.drawPath(
      Path()..addPolygon([for (final p in pts) p * k], true),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.color != color;
}

/// Linhas de luz do foco até o pai e os ramos, e a onda da abertura.
class _LinesPainter extends CustomPainter {
  _LinesPainter(this.frame, this.ms, this.dark, this.reduce, this.hidden);

  final TreeFrame frame;
  final double ms;
  final bool dark;
  final bool reduce;
  final Set<String> hidden;

  @override
  void paint(Canvas canvas, Size size) {
    final l = frame.layout;
    final r = l.focusRadius;
    void line(Offset to, double toRadius, Color c, double delay,
        {bool parent = false}) {
      final d = to - l.focus;
      final len = d.distance;
      final cut = r + 9 + toRadius + 7;
      if (len <= cut) return;
      final u = d / len;
      final a = l.focus + u * (r + 9);
      final p = reduce ? 1.0 : _step(ms, delay, 300);
      if (p <= 0) return;
      final b = a + u * ((len - cut) * p);
      final soft = c.withValues(alpha: .4);
      final colors = parent ? [soft, c] : [c, soft];
      final paint = Paint()
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(colors: colors)
            .createShader(Rect.fromPoints(a, b).inflate(1));
      canvas.drawLine(
          a,
          b,
          Paint()
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 7
            ..color = c.withValues(alpha: .16 * p));
      canvas.drawLine(a, b, paint..strokeWidth = 2);
      final mid = Offset.lerp(a, b, .5)!;
      canvas.drawCircle(
          mid, 4.5, Paint()..color = c.withValues(alpha: .35 * p));
      canvas.drawCircle(mid, 2.5,
          Paint()..color = (dark ? Colors.white : c).withValues(alpha: p));
    }

    if (!hidden.contains(frame.up.key)) {
      line(l.up, kTreeUpRadius, frame.up.color, 60, parent: true);
    }
    for (var i = 0; i < frame.kids.length; i++) {
      if (hidden.contains(frame.kids[i].key)) continue;
      line(l.kids[i], kTreeKidRadius, frame.kids[i].color, 120 + 30.0 * i);
    }
    if (!reduce && ms > 100 && ms < 620) {
      final k = _step(ms, 100, 520, Curves.easeOut);
      final alpha = k < .25 ? k / .25 * .8 : .8 * (1 - (k - .25) / .75);
      canvas.drawCircle(
        l.focus,
        r * (.6 + 2.6 * k),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = frame.focus.color.withValues(alpha: alpha.clamp(0.0, 1.0)),
      );
    }
  }

  @override
  bool shouldRepaint(_LinesPainter old) =>
      old.ms != ms || old.frame != frame || old.dark != dark;
}

/// Trilha no cabeçalho: círculo de origem, "…" e o nível atual.
class TreeTrail extends StatelessWidget {
  const TreeTrail({
    super.key,
    required this.labels,
    required this.rootIcon,
    required this.dark,
    required this.onDepth,
  });

  /// Rótulos do caminho (o primeiro é o círculo).
  final List<String> labels;
  final IconData rootIcon;
  final bool dark;

  /// Voltar até ficar com [depth] níveis abertos.
  final ValueChanged<int> onDepth;

  static const _textSize = 12.0;

  /// Largura do texto da pílula do nível atual.
  static double _room(double width, int depth) {
    var room = width - 28 - 24;
    if (depth > 1) room -= 48 + 22;
    if (depth > 2) room -= 48 + 22;
    return room < 48 ? 48 : room;
  }

  static TextStyle _style(
          BuildContext context, double width, List<String> labels) =>
      fitWords(
          context,
          treeBreakable(labels.last),
          DefaultTextStyle.of(context).style.merge(const TextStyle(
              fontSize: _textSize, height: 1.2, fontWeight: FontWeight.w700)),
          _room(width, labels.length));

  /// Altura da trilha, para o layout do nível começar abaixo dela.
  static double heightFor(
      BuildContext context, double width, List<String> labels) {
    final tp = TextPainter(
      text: TextSpan(
          text: treeBreakable(labels.last),
          style: _style(context, width, labels)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: _room(width, labels.length));
    final h = tp.height.ceilToDouble() + 10;
    tp.dispose();
    return h < 48 ? 48 : h;
  }

  @override
  Widget build(BuildContext context) {
    final colors = TreeColors(dark);
    final depth = labels.length;
    Widget button(String label, VoidCallback? onTap, Widget child,
            {Key? key}) =>
        Semantics(
          key: key,
          container: true,
          button: true,
          label: label,
          onTap: onTap,
          excludeSemantics: true,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: onTap,
              child: Ink(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors.glass,
                  border: Border.all(color: colors.border),
                ),
                child: Center(child: child),
              ),
            ),
          ),
        );
    final arrow = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ExcludeSemantics(
        child: Icon(Icons.chevron_right_rounded,
            size: 14, color: colors.ink.withValues(alpha: .6)),
      ),
    );
    final style = _style(context, MediaQuery.sizeOf(context).width, labels);
    return Row(
      children: [
        if (depth > 1) ...[
          button(
            'Voltar para ${labels.first}',
            () => onDepth(1),
            Icon(rootIcon, size: 20, color: colors.ink),
            key: const ValueKey('tree-trail-root'),
          ),
          arrow,
        ],
        if (depth > 2) ...[
          button(
            'Voltar para ${labels[depth - 2]}',
            () => onDepth(depth - 1),
            Text('…',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: colors.ink)),
            key: const ValueKey('tree-trail-previous'),
          ),
          arrow,
        ],
        Flexible(
          child: Semantics(
            key: const ValueKey('tree-trail-current'),
            container: true,
            selected: true,
            label: labels.last,
            excludeSemantics: true,
            child: Container(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: const LinearGradient(
                    colors: [Color(0xFF00766F), Color(0xFF2563EB)]),
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  treeBreakable(labels.last),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: style.copyWith(color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Cor da paciente: tons mais escuros da marca (texto branco legível).
Color treePatientColor(String circleId) {
  const tones = [
    Color(0xFF00897F),
    Color(0xFF0077AD),
    Color(0xFF2563EB),
    Color(0xFF6D4AE0),
  ];
  final i = kConstellationSlots.indexWhere((s) => s.id == circleId);
  return tones[(i < 0 ? 0 : i) % tones.length];
}

/// Cores dos domínios de esquema (cada ramo com a sua).
Color treeDomainColor(int index, {required bool patient}) {
  final colors = patient
      ? const [
          Color(0xFF00897F),
          Color(0xFF0077AD),
          Color(0xFF2563EB),
          Color(0xFF6D4AE0),
        ]
      : kConstellationBrand;
  return colors[index % colors.length];
}
