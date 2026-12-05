import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/theme/app_animations.dart';
import '../../../core/theme/app_colors.dart';

/// Desenho em constelação de um destino: pontos em volta do centro, ligações
/// e a estrela principal (a que ganha um halo quando o destino está ativo).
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

/// A ação elevada no meio do menu. Não é um destino: nunca fica marcada.
class AppBottomMenuAction {
  const AppBottomMenuAction({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;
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

// Botão elevado: círculo turquesa com um anel claro, meio encaixado na borda.
const double _actionSize = 60;
const double _actionRing = 4;
const double _actionCenterY = 7;

/// Quanto os anéis da troca podem passar da borda de cima.
const double _reach = 20;

// A troca é uma respiração ("Respiro com ondas"); os momentos são frações dela.
/// Até aqui o destino antigo apaga e o novo acende.
const double _settleEnd = .28;

/// Pico da inspiração; daqui em diante o ícone expira.
const double _inhaleEnd = .3;

/// Quanto o ícone novo cresce no pico.
const double _growth = .12;

/// Os dois anéis que saem ao expirar: começo, fim e cor.
const _ripples = [
  (.3, .8, AppColors.turquoise),
  (.4, .94, AppColors.blue),
];

// Halo claro em volta do ícone.
const _haloTurquoise = Color(0xFF5EEAD4);
const _haloBlue = Color(0xFF93C5FD);

/// Cores do menu. O tema claro é a paleta "Branca" aprovada.
class _Palette {
  const _Palette({
    required this.surface,
    required this.outline,
    required this.activeIcon,
    required this.activeLabel,
    required this.inactive,
    this.glow = 1,
  });

  final Color surface;
  final Color outline;
  final Color activeIcon;
  final Color activeLabel;
  final Color inactive;

  /// Força do halo e dos anéis (menor no escuro, onde a luz clara estoura).
  final double glow;

  static _Palette of(ThemeData theme) => theme.brightness == Brightness.dark
      ? _Palette(
          surface: theme.colorScheme.surface,
          outline: theme.colorScheme.outlineVariant,
          activeIcon: AppColors.blue,
          // Azul claro: o escuro não lê sobre a superfície escura.
          activeLabel: const Color(0xFF60A5FA),
          inactive: theme.colorScheme.onSurfaceVariant,
          glow: .45,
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

/// De 0 a 1 em meia onda de seno.
double _wave(double t) => (1 - math.cos(math.pi * t.clamp(0.0, 1.0))) / 2;

/// Inspira até o pico e expira: 0 → 1 → 0.
double _breath(double p) => p < _inhaleEnd
    ? _wave(p / _inhaleEnd)
    : 1 - _wave((p - _inhaleEnd) / (1 - _inhaleEnd));

/// Quanto do estado de partida já ficou para trás.
double _settled(double p) => _wave(_seg(p, 0, _settleEnd));

/// Como um destino aparece num instante: quanto está aceso e o tamanho.
@immutable
class _Look {
  const _Look(this.lit, [this.scale = 1]);

  final double lit;
  final double scale;
}

/// A luz de uma respiração interrompida, parada no ponto [p] e sumindo.
@immutable
class _Echo {
  const _Echo(this.index, this.p, this.strength);

  final int index;
  final double p;
  final double strength;
}

/// Uma troca: para qual destino se vai e como o menu estava quando ela
/// começou. Assim um toque no meio de outra troca continua de onde estava.
@immutable
class _Change {
  const _Change.rest(this.to)
      : start = null,
        echoes = const [];

  const _Change._(this.to, List<_Look> this.start, this.echoes);

  final int to;

  /// Cada destino no começo da troca; nulo no menu parado desde o início.
  final List<_Look>? start;

  final List<_Echo> echoes;

  /// O destino [i] no ponto [p] (0 a 1) da troca.
  _Look look(int i, double p) {
    final end = i == to ? 1.0 : 0.0;
    final from = start?[i];
    if (from == null) return _Look(end);
    final settled = _settled(p);
    var scale = ui.lerpDouble(from.scale, 1, settled)!;
    if (i == to) scale = math.max(scale, 1 + _growth * _breath(p));
    return _Look(ui.lerpDouble(from.lit, end, settled)!, scale);
  }

  /// A troca para [next] a partir do que está na tela no ponto [p] desta.
  _Change toward(int next, double p, int count) {
    final left = 1 - _settled(p);
    return _Change._(
      next,
      [for (var i = 0; i < count; i++) look(i, p)],
      [
        if (p < 1) ...[
          for (final echo in echoes)
            if (echo.strength * left > .01)
              _Echo(echo.index, echo.p, echo.strength * left),
          if (start != null) _Echo(to, p, 1),
        ],
      ],
    );
  }
}

/// Centro da constelação do destino [i] numa barra de largura [width]. [gap] é
/// a posição reservada para a ação do meio, quando há uma.
Offset _center(int i, int count, double width, int? gap) {
  final slot = gap != null && i >= gap ? i + 1 : i;
  final slots = gap == null ? count : count + 1;
  return Offset(width * (slot + .5) / slots, _iconCenterY);
}

/// Menu inferior: fundo claro, um ícone em constelação por destino e, na
/// troca, o ícone novo respira uma vez com um halo e dois anéis suaves. O
/// rótulo e o destino marcado mudam no próprio toque. Os anéis passam um pouco
/// da borda de cima, sem pegar o toque do que está ali. Com "reduzir movimento"
/// a troca é direta.
class AppBottomMenu extends StatefulWidget {
  const AppBottomMenu({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    this.onMiddleTap,
  });

  final List<AppBottomMenuItem> items;
  final int selected;
  final ValueChanged<int> onSelected;

  /// Reserva um lugar no meio, entre os destinos, para a ação elevada
  /// ([AppBottomActionMenu]); tocar nele chama isto.
  final VoidCallback? onMiddleTap;

  /// Duração da respiração.
  static const duration = Duration(milliseconds: 950);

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
  late _Change _change = _Change.rest(widget.selected);

  @override
  void didUpdateWidget(AppBottomMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    final resized = oldWidget.items.length != widget.items.length;
    if (!resized && oldWidget.selected == widget.selected) return;
    if (!resized && AppAnimations.shouldAnimate(context)) {
      _change = _change.toward(
        widget.selected,
        _controller.value,
        widget.items.length,
      );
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
    _change = _Change.rest(widget.selected);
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
    final middle = widget.onMiddleTap;
    final gap = middle == null ? null : widget.items.length ~/ 2;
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
                child: Stack(
                  fit: StackFit.passthrough,
                  clipBehavior: Clip.none,
                  children: [
                    // Ícones e luz numa camada só deles, que sobe além da
                    // barra: a animação repinta apenas isto, sem remontar
                    // nada, e o toque passa direto.
                    Positioned(
                      left: 0,
                      right: 0,
                      top: -_reach,
                      bottom: 0,
                      child: IgnorePointer(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _ConstellationPainter(
                              progress: _controller,
                              change: _change,
                              shapes: [
                                for (final item in widget.items)
                                  item.constellation,
                              ],
                              palette: palette,
                              gap: gap,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SafeArea(
                      top: false,
                      child: SizedBox(
                        height: height,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, item) in widget.items.indexed) ...[
                              if (i == gap)
                                Expanded(
                                  // O leitor de tela fica com o botão elevado.
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    excludeFromSemantics: true,
                                    onTap: middle,
                                  ),
                                ),
                              Expanded(
                                child: _Destination(
                                  item: item,
                                  selected: i == widget.selected,
                                  palette: palette,
                                  onTap: () => widget.onSelected(i),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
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
    required this.palette,
    required this.onTap,
  });

  final AppBottomMenuItem item;
  final bool selected;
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
    final on = widget.selected;
    final style = _labelStyle(context, palette, on: on);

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

/// O rótulo de um item do menu, marcado ou não.
TextStyle _labelStyle(
  BuildContext context,
  _Palette palette, {
  required bool on,
}) =>
    Theme.of(context).textTheme.labelSmall!.copyWith(
          fontSize: _labelSize,
          height: _labelLine / _labelSize,
          letterSpacing: .2,
          fontWeight: on ? FontWeight.w700 : FontWeight.w600,
          color: on ? palette.activeLabel : palette.inactive,
        );

/// O menu com uma ação elevada no meio. É mais alto que a barra em [overhang]:
/// o pedaço do círculo que passa da borda (o resto dessa faixa deixa o toque
/// passar para a tela).
class AppBottomActionMenu extends StatelessWidget {
  const AppBottomActionMenu({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    required this.action,
  });

  final List<AppBottomMenuItem> items;
  final int selected;
  final ValueChanged<int> onSelected;
  final AppBottomMenuAction action;

  static const double overhang = _actionSize / 2 - _actionCenterY;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: overhang),
          child: AppBottomMenu(
            items: items,
            selected: selected,
            onSelected: onSelected,
            onMiddleTap: action.onTap,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: inset,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: _maxTextScale,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i <= items.length; i++)
                  Expanded(
                    child: i == items.length ~/ 2
                        ? _RaisedAction(action: action)
                        : const SizedBox(),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RaisedAction extends StatefulWidget {
  const _RaisedAction({required this.action});

  final AppBottomMenuAction action;

  @override
  State<_RaisedAction> createState() => _RaisedActionState();
}

class _RaisedActionState extends State<_RaisedAction> {
  bool _pressed = false;

  void _press(bool value) => setState(() => _pressed = value);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = _Palette.of(theme);
    final action = widget.action;
    // Com "reduzir movimento", o botão fica parado.
    final animate = AppAnimations.shouldAnimate(context);

    return Semantics(
      key: const ValueKey('app-bottom-menu-action'),
      container: true,
      button: true,
      label: action.label,
      onTap: action.onTap,
      excludeSemantics: true,
      // Só o círculo e o nome pegam o toque aqui; o resto passa.
      child: GestureDetector(
        behavior: HitTestBehavior.deferToChild,
        excludeFromSemantics: true,
        onTap: action.onTap,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Center(
                child: AnimatedScale(
                  scale: _pressed && animate ? .94 : 1,
                  duration: AppAnimations.resolve(context, AppAnimations.micro),
                  curve: AppAnimations.standardCurve,
                  child: Container(
                    key: const ValueKey('app-bottom-menu-action-circle'),
                    width: _actionSize,
                    height: _actionSize,
                    padding: const EdgeInsets.all(_actionRing),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.navy.withValues(alpha: .22),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.turquoise,
                        shape: BoxShape.circle,
                      ),
                      // Escuro sobre turquesa: contraste AA.
                      child: CustomPaint(painter: _AddPersonPainter()),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 2,
              right: 2,
              bottom: _labelBottom,
              child: Center(
                // Sem largura, o nome encolhe em vez de cortar.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    action.label,
                    maxLines: 1,
                    style: _labelStyle(context, palette, on: false),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Uma pessoa e um "+", em traço (grade de 24).
class _AddPersonPainter extends CustomPainter {
  const _AddPersonPainter();

  static const double _icon = 30;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate((size.width - _icon) / 2, (size.height - _icon) / 2)
      ..scale(_icon / 24);
    final path = Path()
      ..addOval(Rect.fromCircle(center: const Offset(10, 7.5), radius: 4))
      ..moveTo(2.5, 20)
      ..arcToPoint(const Offset(15.7, 15.1), radius: const Radius.circular(7.5))
      ..moveTo(19, 13.5)
      ..lineTo(19, 19.5)
      ..moveTo(16, 16.5)
      ..lineTo(22, 16.5);
    canvas
      ..drawPath(
        path,
        Paint()
          ..color = AppColors.navy
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_AddPersonPainter old) => false;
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

/// Os ícones e, durante a troca, a luz da respiração atrás deles.
class _ConstellationPainter extends CustomPainter {
  _ConstellationPainter({
    required this.progress,
    required this.change,
    required this.shapes,
    required this.palette,
    required this.gap,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final _Change change;
  final List<AppConstellation> shapes;
  final _Palette palette;
  final int? gap;

  @override
  void paint(Canvas canvas, Size size) {
    // A área começa [_reach] acima da barra e acaba na borda de baixo dela.
    canvas
      ..clipRect(Offset.zero & size)
      ..translate(0, _reach);
    final p = progress.value;
    if (p < 1) {
      final left = 1 - _settled(p);
      for (final echo in change.echoes) {
        final center = _center(echo.index, shapes.length, size.width, gap);
        _light(canvas, center, echo.p, echo.strength * left);
      }
      if (change.start != null) {
        _light(
            canvas, _center(change.to, shapes.length, size.width, gap), p, 1);
      }
    }
    for (final (i, shape) in shapes.indexed) {
      final center = _center(i, shapes.length, size.width, gap);
      _icon(canvas, center, shape, change.look(i, p));
    }
  }

  /// Halo que acompanha a respiração e os anéis que saem ao expirar.
  void _light(Canvas canvas, Offset center, double p, double strength) {
    final breath = _breath(p);
    final halo = .9 * breath * strength * palette.glow;
    if (halo > .004) {
      final radius = 14 + 10 * breath;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = ui.Gradient.radial(
            center,
            radius,
            [
              _haloTurquoise.withValues(alpha: .8 * halo),
              _haloTurquoise.withValues(alpha: .55 * halo),
              _haloBlue.withValues(alpha: .34 * halo),
              _haloBlue.withValues(alpha: 0),
            ],
            const [0, .62, .86, 1],
          ),
      );
    }
    for (final (from, to, color) in _ripples) {
      final u = _seg(p, from, to);
      if (u <= 0 || u >= 1) continue;
      final opacity =
          .75 * _wave(u * 5) * (1 - _wave(u)) * strength * palette.glow;
      canvas.drawCircle(
        center,
        15 + 24 * math.sin(u * math.pi / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ui.lerpDouble(2, .7, u)!
          ..color = color.withValues(alpha: opacity),
      );
    }
  }

  /// A constelação de um destino, no tamanho e no tom do momento.
  void _icon(
    Canvas canvas,
    Offset center,
    AppConstellation shape,
    _Look look,
  ) {
    final points = [for (final p in shape.points) p * _iconScale];
    final color = Color.lerp(palette.inactive, palette.activeIcon, look.lit)!;
    final fill = Paint()..color = color;
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(look.scale);
    if (look.lit > 0) {
      canvas.drawCircle(
        points[shape.keyStar],
        6.5 * look.lit,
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
        ..strokeWidth = ui.lerpDouble(1.25, 1.6, look.lit)!
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    for (final (j, point) in points.indexed) {
      canvas.drawCircle(
        point,
        j == shape.keyStar
            ? ui.lerpDouble(1.7, 3.2, look.lit)!
            : ui.lerpDouble(1.35, 1.7, look.lit)!,
        fill,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ConstellationPainter old) =>
      old.change != change ||
      old.palette.surface != palette.surface ||
      old.shapes.length != shapes.length ||
      old.gap != gap;
}
