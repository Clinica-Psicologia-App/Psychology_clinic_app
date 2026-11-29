import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/theme/app_animations.dart';
import '../../../core/theme/app_colors.dart';

/// Desenho em constelação de um destino: pontos em volta do centro, ligações
/// e a estrela principal (de onde sai e onde pousa a estrela cadente).
enum AppConstellation {
  home(
    points: [
      Offset(0, -15), Offset(-16, -2), Offset(16, -2), Offset(-10, 13), //
      Offset(10, 13), Offset(-10, -2), Offset(10, -2), Offset(0, 6),
    ],
    edges: [
      (1, 0), (0, 2), (1, 5), (5, 6), (6, 2), (5, 3), (3, 4), (4, 6), //
    ],
    keyStar: 0,
  ),
  mail(
    points: [
      Offset(-15, -10), Offset(15, -10), Offset(15, 10), Offset(-15, 10), //
      Offset(0, 2),
    ],
    edges: [(3, 0), (0, 4), (4, 1), (1, 2), (2, 3), (0, 1)],
    keyStar: 4,
  );

  const AppConstellation({
    required this.points,
    required this.edges,
    required this.keyStar,
  });

  final List<Offset> points;
  final List<(int, int)> edges;
  final int keyStar;
}

/// Um destino do menu inferior.
class AppBottomMenuItem {
  const AppBottomMenuItem({
    required this.label,
    required this.constellation,
    this.badge = 0,
    this.semanticsLabel,
  });

  final String label;
  final AppConstellation constellation;

  /// Contador do selo amarelo; zero esconde.
  final int badge;

  /// Frase do leitor de tela; sem ela, o rótulo.
  final String? semanticsLabel;
}

// Medidas do protótipo (altura 56).
const double _height = 56;
const double _iconScale = 0.82;
const double _iconCenterY = 20;
const double _labelBottom = 5;
const double _labelSize = 12;
const double _labelLine = 15;
const double _maxTextScale = 1.3;
const double _radius = 14;
const double _badgeTop = 3;
const double _badgeLeft = 9;

// Estrela cadente, azul → turquesa.
const _starTail = Color(0xFF3B82F6);
const _starMid = Color(0xFF1A9BD0);
const _starHead = AppColors.turquoise;
const _starEdge = Color(0xFF0E7490);
const _spark = Color(0xFF5EEAD4);
const _sparkEdge = AppColors.cyan;

/// Cores do menu. O tema claro é a paleta "Branca" aprovada.
class _Palette {
  const _Palette({
    required this.surface,
    required this.outline,
    required this.activeIcon,
    required this.activeLabel,
    required this.inactive,
  });

  final Color surface;
  final Color outline;
  final Color activeIcon;
  final Color activeLabel;
  final Color inactive;

  static _Palette of(ThemeData theme) => theme.brightness == Brightness.dark
      ? _Palette(
          surface: theme.colorScheme.surface,
          outline: theme.colorScheme.outlineVariant,
          activeIcon: AppColors.blue,
          // Azul claro: o escuro não lê sobre a superfície escura.
          activeLabel: const Color(0xFF60A5FA),
          inactive: theme.colorScheme.onSurfaceVariant,
        )
      : _Palette(
          surface: theme.colorScheme.surface,
          outline: AppColors.borderStrong,
          activeIcon: AppColors.blue,
          activeLabel: const Color(0xFF326DD1),
          inactive: const Color(0xFF5E6C8A),
        );
}

double _seg(double p, double from, double to) =>
    ((p - from) / (to - from)).clamp(0.0, 1.0);
double _inOut(double t) => t * t * (3 - 2 * t);
double _out(double t) => 1 - math.pow(1 - t, 3).toDouble();
double _back(double t) =>
    1 +
    2.70158 * math.pow(t - 1, 3).toDouble() +
    1.70158 * math.pow(t - 1, 2).toDouble();

/// Um quadro da troca: de qual destino se sai, para qual se vai e em que
/// ponto (0 a 1) ela está.
@immutable
class _Scene {
  const _Scene(this.from, this.to, this.p);

  final int from;
  final int to;
  final double p;

  bool get moving => from != to && p < 1;

  /// Quanto o destino [i] está aceso: o antigo apaga, o novo acende no pouso.
  double lit(int i) {
    if (!moving) return i == to ? 1 : 0;
    if (i == from) return 1 - _inOut(_seg(p, 0, .24));
    if (i == to) return _inOut(_seg(p, .72, .9));
    return 0;
  }

  /// Tamanho do halo (passa um pouco de 1 ao acender).
  double halo(int i) =>
      moving && i == to ? math.max(0, _back(_seg(p, .72, .94))) : lit(i);

  @override
  bool operator ==(Object other) =>
      other is _Scene && other.from == from && other.to == to && other.p == p;

  @override
  int get hashCode => Object.hash(from, to, p);
}

/// Centro da constelação do destino [i] numa barra de largura [width].
Offset _center(int i, int count, double width) =>
    Offset(width * (i + .5) / count, _iconCenterY);

/// Menu inferior: fundo claro, um ícone em constelação por destino e, na
/// troca, uma estrela cadente que salta por cima do menu até o novo destino.
/// Com "reduzir movimento" a troca é direta.
class AppBottomMenu extends StatefulWidget {
  const AppBottomMenu({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  final List<AppBottomMenuItem> items;
  final int selected;
  final ValueChanged<int> onSelected;

  /// Duração da troca.
  static const duration = Duration(milliseconds: 500);

  /// Altura que o menu ocupa, já com a área segura de baixo.
  static double heightOf(BuildContext context) =>
      _barHeight(context) + MediaQuery.paddingOf(context).bottom;

  /// O rótulo cresce até 1,3 e a barra cresce junto.
  static double _barHeight(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context)
            .clamp(maxScaleFactor: _maxTextScale)
            .scale(_labelSize) /
        _labelSize;
    return _height + math.max(0.0, _labelLine * (scale - 1));
  }

  @override
  State<AppBottomMenu> createState() => _AppBottomMenuState();
}

class _AppBottomMenuState extends State<AppBottomMenu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppBottomMenu.duration,
    value: 1,
  );
  late int _from = widget.selected;

  @override
  void didUpdateWidget(AppBottomMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected == widget.selected) return;
    _from = oldWidget.selected;
    if (AppAnimations.shouldAnimate(context)) {
      _controller.forward(from: 0);
    } else {
      _finish();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // "Reduzir movimento" ligado no meio da troca: vai direto ao fim.
    if (!AppAnimations.shouldAnimate(context) && _controller.isAnimating) {
      _finish();
    }
  }

  void _finish() {
    _from = widget.selected;
    _controller.value = 1;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = _Palette.of(Theme.of(context));
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _maxTextScale,
      child: Builder(
        builder: (context) {
          final height = AppBottomMenu._barHeight(context);
          return RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(_radius),
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: .09),
                    blurRadius: 18,
                    offset: const Offset(0, -6),
                  ),
                  // Borda fina em volta (some nas beiradas da tela).
                  BoxShadow(color: palette.outline, spreadRadius: 1),
                ],
              ),
              child: Material(
                type: MaterialType.transparency,
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    height: height,
                    child: AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) {
                        final scene = _Scene(
                          _from,
                          widget.selected,
                          _controller.value,
                        );
                        // Nada é recortado: a estrela passa por cima do que
                        // está acima da barra (inclusive o botão flutuante),
                        // porque a barra é pintada depois da tela.
                        return CustomPaint(
                          painter: _ConstellationPainter(
                            scene: scene,
                            shapes: [
                              for (final item in widget.items)
                                item.constellation,
                            ],
                            palette: palette,
                          ),
                          foregroundPainter: _ShootingStarPainter(
                            scene: scene,
                            shapes: [
                              for (final item in widget.items)
                                item.constellation,
                            ],
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final (i, item) in widget.items.indexed)
                                Expanded(
                                  child: _Destination(
                                    item: item,
                                    selected: i == widget.selected,
                                    lit: scene.lit(i),
                                    palette: palette,
                                    onTap: () => widget.onSelected(i),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Área de toque de um destino: rótulo e selo (o ícone é pintado pela barra).
class _Destination extends StatefulWidget {
  const _Destination({
    required this.item,
    required this.selected,
    required this.lit,
    required this.palette,
    required this.onTap,
  });

  final AppBottomMenuItem item;
  final bool selected;
  final double lit;
  final _Palette palette;
  final VoidCallback onTap;

  @override
  State<_Destination> createState() => _DestinationState();
}

class _DestinationState extends State<_Destination> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final palette = widget.palette;
    final on = widget.lit > .5;
    final style = Theme.of(context).textTheme.labelSmall!.copyWith(
          fontSize: _labelSize,
          height: _labelLine / _labelSize,
          letterSpacing: .2,
          fontWeight: on ? FontWeight.w700 : FontWeight.w600,
          color: Color.lerp(palette.inactive, palette.activeLabel, widget.lit),
        );

    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      label: item.semanticsLabel ?? item.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: item.label,
        preferBelow: false,
        child: InkWell(
          onTap: widget.onTap,
          onHighlightChanged: (value) => setState(() => _pressed = value),
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          focusColor: AppColors.blue.withValues(alpha: .12),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: _labelBottom,
                child: Transform.scale(
                  scale: _pressed ? .94 : 1,
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: style,
                  ),
                ),
              ),
              if (item.badge > 0)
                // A partir de 9 px à direita do meio, sobre o ícone.
                Positioned(
                  top: _badgeTop,
                  left: 0,
                  right: 0,
                  child: Row(
                    children: [
                      const Expanded(child: SizedBox()),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: _badgeLeft),
                            child: _Badge(
                              count: item.badge,
                              ring: palette.surface,
                            ),
                          ),
                        ),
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

class _Badge extends StatelessWidget {
  const _Badge({required this.count, required this.ring});

  final int count;
  final Color ring;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('app-bottom-menu-badge'),
      height: 17,
      constraints: const BoxConstraints(minWidth: 17),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF59E0B),
        borderRadius: BorderRadius.circular(9),
        boxShadow: [BoxShadow(color: ring, spreadRadius: 2)],
      ),
      child: Center(
        widthFactor: 1,
        child: Text(
          count > 9 ? '9+' : '$count',
          textScaler: TextScaler.noScaling,
          style: Theme.of(context).textTheme.labelSmall!.copyWith(
                fontSize: 11,
                height: 1,
                letterSpacing: 0,
                fontWeight: FontWeight.w700,
                color: AppColors.navy,
              ),
        ),
      ),
    );
  }
}

class _ConstellationPainter extends CustomPainter {
  const _ConstellationPainter({
    required this.scene,
    required this.shapes,
    required this.palette,
  });

  final _Scene scene;
  final List<AppConstellation> shapes;
  final _Palette palette;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, shape) in shapes.indexed) {
      final center = _center(i, shapes.length, size.width);
      final points = [for (final p in shape.points) center + p * _iconScale];
      final lit = scene.lit(i);
      final halo = scene.halo(i);
      final color = Color.lerp(palette.inactive, palette.activeIcon, lit)!;
      final fill = Paint()..color = color;

      if (halo > 0) {
        canvas.drawCircle(
          points[shape.keyStar],
          6.5 * halo,
          Paint()..color = palette.activeIcon.withValues(alpha: .22),
        );
      }
      final lines = Path();
      for (final (a, b) in shape.edges) {
        lines
          ..moveTo(points[a].dx, points[a].dy)
          ..lineTo(points[b].dx, points[b].dy);
      }
      canvas.drawPath(
        lines,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = ui.lerpDouble(1.25, 1.6, lit)!
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      for (final (j, point) in points.indexed) {
        canvas.drawCircle(
          point,
          j == shape.keyStar
              ? ui.lerpDouble(1.7, 3.2, halo)!
              : ui.lerpDouble(1.35, 1.7, lit)!,
          fill,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ConstellationPainter old) =>
      old.scene != scene ||
      old.palette.surface != palette.surface ||
      old.shapes.length != shapes.length;
}

/// Estrela de quatro pontas; [waist] é o quanto ela afina no meio.
Path _sparkle(Offset c, double r, double waist) {
  final w = r * waist;
  return Path()
    ..moveTo(c.dx, c.dy - r)
    ..lineTo(c.dx + w, c.dy - w)
    ..lineTo(c.dx + r, c.dy)
    ..lineTo(c.dx + w, c.dy + w)
    ..lineTo(c.dx, c.dy + r)
    ..lineTo(c.dx - w, c.dy + w)
    ..lineTo(c.dx - r, c.dy)
    ..lineTo(c.dx - w, c.dy - w)
    ..close();
}

class _ShootingStarPainter extends CustomPainter {
  const _ShootingStarPainter({required this.scene, required this.shapes});

  final _Scene scene;
  final List<AppConstellation> shapes;

  Offset _keyStar(int i, Size size) =>
      _center(i, shapes.length, size.width) +
      shapes[i].points[shapes[i].keyStar] * _iconScale;

  @override
  void paint(Canvas canvas, Size size) {
    if (!scene.moving) return;
    final p = scene.p;
    final start = _keyStar(scene.from, size);
    final end = _keyStar(scene.to, size);
    if (p > .02 && p < .97) _flight(canvas, start, end, p);
    if (p > .74) _landing(canvas, end, p);
  }

  /// A estrela salta em arco; a cauda corre atrás, afina e some.
  void _flight(Canvas canvas, Offset a, Offset b, double p) {
    // Ponto mais alto acima do menu, conforme a distância.
    final top = math.min(26.0, 14 + (b.dx - a.dx).abs() * .045);
    final control = Offset((a.dx + b.dx) / 2, (-4 * top - a.dy - b.dy) / 2);
    Offset at(double t) =>
        a * ((1 - t) * (1 - t)) + control * (2 * (1 - t) * t) + b * (t * t);
    Offset slope(double t) =>
        (control - a) * (2 * (1 - t)) + (b - control) * (2 * t);

    final head = _inOut(_seg(p, .03, .76));
    final tail = _inOut(_seg(p, .2, .96));
    final from = at(tail);
    final to = at(head);

    if (head - tail > .004 && (to - from).distance > .5) {
      Path trail(double width) {
        const steps = 18;
        final left = <Offset>[];
        final right = <Offset>[];
        for (var j = 0; j <= steps; j++) {
          final t = ui.lerpDouble(tail, head, j / steps)!;
          final point = at(t);
          final d = slope(t);
          final length = d.distance == 0 ? 1.0 : d.distance;
          final w = width * math.pow(j / steps, 1.3).toDouble();
          final normal = Offset(-d.dy / length, d.dx / length) * w;
          left.add(point + normal);
          right.add(point - normal);
        }
        return Path()..addPolygon([...left, ...right.reversed], true);
      }

      Paint gradient(double opacity) => Paint()
        ..shader = ui.Gradient.linear(
          from,
          to,
          [
            _starTail.withValues(alpha: 0),
            _starMid.withValues(alpha: .92 * opacity),
            _starHead.withValues(alpha: opacity),
          ],
          const [0, .5, 1],
        );

      canvas
        ..drawPath(trail(6.2), gradient(.45))
        ..drawPath(trail(2.8), gradient(1));
    }

    final scale = (1 - _seg(p, .74, .84)) * _seg(p, .02, .12);
    if (scale <= 0) return;
    final star = _sparkle(Offset.zero, 8.5, .2);
    canvas
      ..save()
      ..translate(to.dx, to.dy)
      ..scale(scale)
      ..drawCircle(
        Offset.zero,
        8,
        Paint()..color = _starHead.withValues(alpha: .28),
      )
      ..drawPath(star, Paint()..color = _starHead)
      ..drawPath(
        star,
        Paint()
          ..color = _starEdge
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawCircle(Offset.zero, 2, Paint()..color = Colors.white)
      ..restore();
  }

  /// Duas faíscas rápidas no pouso.
  void _landing(Canvas canvas, Offset at, double p) {
    final open = _out(_seg(p, .74, .9));
    final opacity = 1 - _seg(p, .86, 1);
    if (open <= 0 || opacity <= 0) return;
    for (final (offset, radius) in const [
      (Offset(13, -4), 5.0),
      (Offset(-14, 3), 3.4),
    ]) {
      final spark =
          _sparkle(at + offset * (.55 + .45 * open), radius * open, .24);
      canvas
        ..drawPath(spark, Paint()..color = _spark.withValues(alpha: opacity))
        ..drawPath(
          spark,
          Paint()
            ..color = _sparkEdge.withValues(alpha: opacity)
            ..style = PaintingStyle.stroke
            ..strokeWidth = .5,
        );
    }
  }

  @override
  bool shouldRepaint(_ShootingStarPainter old) => old.scene != scene;
}
