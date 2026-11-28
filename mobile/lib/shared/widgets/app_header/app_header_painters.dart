import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Pontos da rede da marca, numa caixa de 412 × 210 no canto superior direito.
const _nodes = <Offset>[
  Offset(236, 44),
  Offset(292, 84),
  Offset(350, 50),
  Offset(392, 104),
  Offset(326, 138),
  Offset(266, 126),
  Offset(214, 92),
  Offset(186, 140),
  Offset(378, 172),
];

const _links = <(int, int)>[
  (0, 1),
  (1, 2),
  (2, 3),
  (1, 4),
  (4, 5),
  (5, 6),
  (6, 0),
  (5, 7),
  (4, 8),
  (3, 8),
];

/// Duração da entrada (o último traço começa em 540 ms e leva 700 ms).
const appHeaderEntrance = Duration(milliseconds: 1300);

/// Ciclo do movimento ambiente: múltiplo de 4 s (piscar), 28 s e 36 s (deriva).
const appHeaderAmbientCycle = Duration(seconds: 252);

/// Largura da caixa da rede de pontos.
const _boxWidth = 412.0;

/// `Paint`, `Path` e `Shader` do cenário, reaproveitados entre quadros e entre
/// instâncias do painter (fica no estado do cabeçalho). Só o brilho depende do
/// tamanho: o shader dele é refeito quando o tamanho muda. [builds] conta cada
/// objeto criado (o teste prova que, parado o tamanho, não sobe).
class AppHeaderSceneryCache {
  int builds = 0;

  T _made<T>(T value) {
    builds++;
    return value;
  }

  static final _glossGradient = LinearGradient(
    begin: const Alignment(-1, -0.6),
    end: const Alignment(1, 0.6),
    colors: [
      Colors.white.withValues(alpha: 0.22),
      Colors.white.withValues(alpha: 0),
    ],
    stops: const [0.0, 0.36],
  );

  /// Esmaece a rede à esquerda, para não disputar com o texto. Em coordenadas
  /// da caixa; a intensidade de cada traço vem do alfa do `Paint`.
  static const _maskGradient = LinearGradient(
    colors: [Color(0x00FFFFFF), Color(0xFFFFFFFF)],
  );

  late final Shader _mask = _made(
    _maskGradient.createShader(
      const Rect.fromLTRB(_boxWidth * 0.52, 0, _boxWidth * 0.80, 1),
    ),
  );

  /// Forma orgânica, numa caixa de 200 centrada na origem.
  late final Path blob = _made(
    Path()
      ..moveTo(44, -58)
      ..cubicTo(58, -47, 71, -34, 76, -17)
      ..cubicTo(81, 0, 78, 21, 68, 38)
      ..cubicTo(58, 55, 41, 68, 22, 74)
      ..cubicTo(3, 80, -18, 79, -36, 71)
      ..cubicTo(-54, 63, -69, 48, -75, 30)
      ..cubicTo(-81, 12, -78, -9, -69, -27)
      ..cubicTo(-60, -45, -45, -60, -28, -68)
      ..cubicTo(-11, -76, 30, -69, 44, -58)
      ..close(),
  );
  late final Paint blobFill = _made(Paint());
  late final Paint link = _made(
    Paint()
      ..strokeWidth = 1
      ..shader = _mask,
  );
  late final Paint dot = _made(Paint()..shader = _mask);
  late final Paint edge = _made(
    Paint()..color = Colors.white.withValues(alpha: 0.16),
  );
  late final Paint _gloss = _made(Paint());

  Size? _size;
  Rect _area = Rect.zero;
  Rect _bottomLine = Rect.zero;

  Rect get area => _area;

  /// Fio claro de 1 px na base do painel.
  Rect get bottomLine => _bottomLine;

  /// Brilho de vidro para um painel deste tamanho.
  Paint gloss(Size size) {
    if (_size != size) {
      _size = size;
      _area = Offset.zero & size;
      _bottomLine = Rect.fromLTWH(0, size.height - 1, size.width, 1);
      _gloss.shader = _made(_glossGradient.createShader(_area));
    }
    return _gloss;
  }
}

/// Cenário do painel: duas formas orgânicas, a rede de pontos, o brilho de
/// vidro e o fio claro de baixo. Tudo pintado (sem `BackdropFilter`).
class AppHeaderSceneryPainter extends CustomPainter {
  AppHeaderSceneryPainter({
    required this.cache,
    required this.accent,
    required this.collapse,
    required this.entrance,
    required this.ambient,
  }) : super(repaint: Listenable.merge([entrance, ambient]));

  final AppHeaderSceneryCache cache;
  final Color accent;

  /// 0 = aberto, 1 = encolhido.
  final double collapse;

  /// 0 → 1 uma vez, na entrada.
  final Animation<double> entrance;

  /// Ciclo contínuo; parado em 0 fora do início e com movimento reduzido.
  final Animation<double> ambient;

  double _interval(double startMs, double durationMs) {
    final ms = entrance.value * appHeaderEntrance.inMilliseconds;
    return Curves.easeOutCubic.transform(
      ((ms - startMs) / durationMs).clamp(0.0, 1.0),
    );
  }

  /// 0 → 1 → 0 suave, com ida e volta de [oneWaySeconds] cada.
  double _swing(double seconds, double oneWaySeconds) =>
      0.5 - 0.5 * math.cos(math.pi * seconds / oneWaySeconds);

  @override
  void paint(Canvas canvas, Size size) {
    final seconds = ambient.value * appHeaderAmbientCycle.inSeconds;

    _blob(
      canvas,
      topLeft: Offset(size.width + 90 - 310, -120 - 30 * collapse),
      width: 310,
      color: accent.withValues(alpha: 0.42),
      drift: _swing(seconds, 14),
      offset: const Offset(14, 10),
      degrees: 8,
      grow: _interval(0, 600),
    );
    _blob(
      canvas,
      topLeft: Offset(-120, size.height + 190 - 330),
      width: 330,
      color: Colors.white.withValues(alpha: 0.09),
      drift: _swing(seconds, 18),
      offset: const Offset(-12, 10),
      degrees: -10,
      grow: _interval(100, 700),
    );
    _constellation(canvas, size, seconds);

    // `gloss` primeiro: é ele que acerta as áreas para este tamanho.
    final gloss = cache.gloss(size);
    canvas.drawRect(cache.area, gloss);
    canvas.drawRect(cache.bottomLine, cache.edge);
  }

  void _blob(
    Canvas canvas, {
    required Offset topLeft,
    required double width,
    required Color color,
    required double drift,
    required Offset offset,
    required double degrees,
    required double grow,
  }) {
    if (grow <= 0) return;
    final scale = width / 200;
    final center = topLeft + Offset(100 * scale, 100 * scale) + offset * drift;
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(degrees * drift * math.pi / 180)
      ..scale(scale * (0.8 + 0.2 * grow));
    cache.blobFill.color = color.withValues(alpha: color.a * grow);
    canvas
      ..drawPath(cache.blob, cache.blobFill)
      ..restore();
  }

  void _constellation(Canvas canvas, Size size, double seconds) {
    final fade = 1 - collapse * 0.5;
    canvas
      ..save()
      ..translate(size.width - _boxWidth + 12 * collapse, -56 * collapse);

    cache.link.color = Color.fromRGBO(0, 0, 0, 0.42 * fade);
    for (var i = 0; i < _links.length; i++) {
      final progress = _interval(i * 60, 700);
      if (progress <= 0) continue;
      final from = _nodes[_links[i].$1];
      final to = _nodes[_links[i].$2];
      canvas.drawLine(from, Offset.lerp(from, to, progress)!, cache.link);
    }

    for (var i = 0; i < _nodes.length; i++) {
      final grow = _interval(i * 60 + 200, 300);
      if (grow <= 0) continue;
      final big = i % 3 == 0;
      final scale = 0.8 + 0.2 * grow;
      cache.dot.color = Color.fromRGBO(0, 0, 0, 0.16 * grow * fade);
      canvas.drawCircle(_nodes[i], (big ? 11 : 7) * scale, cache.dot);
      var alpha = grow;
      final delay = i * 0.5;
      if (i.isOdd && seconds > delay) {
        alpha *= 1 - 0.65 * _swing(seconds - delay, 2);
      }
      cache.dot.color = Color.fromRGBO(0, 0, 0, alpha * fade);
      canvas.drawCircle(_nodes[i], (big ? 3.6 : 2.4) * scale, cache.dot);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(AppHeaderSceneryPainter old) =>
      old.cache != cache ||
      old.accent != accent ||
      old.collapse != collapse ||
      old.entrance != entrance ||
      old.ambient != ambient;
}

/// Anel em volta do avatar; [progress] nulo = só o trilho.
class AppHeaderRingPainter extends CustomPainter {
  const AppHeaderRingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double? progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide / 40;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: 18 * unit,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6 * unit
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint);
    final value = progress;
    if (value == null || value <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * value.clamp(0.0, 1.0),
      false,
      paint
        ..color = color
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(AppHeaderRingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}
