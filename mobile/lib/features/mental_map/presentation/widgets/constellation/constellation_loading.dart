import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import 'constellation_model.dart';
import 'constellation_overview.dart';
import 'constellation_painter.dart';

/// Período do laço indeterminado (ms).
const double kLoadingLoopMs = 2400;

/// Paleta do laço: só as 4 cores da marca (nunca severidade antes do dado).
const List<Color> kLoadingBrand = kConstellationBrand;

double _c01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

/// Carregamento do Mapa mental: a mesma constelação, desenhando só o que não
/// depende de dado — fundo, estrelas, anéis, as 9 posições, trilhas-fantasma e
/// o laço de pulsos que acende uma estrela por vez, na ordem horária.
///
/// As estrelas ficam onde os círculos do palco vão nascer (mesma disposição da
/// visão inicial, estimada com letra 1,0; de [cy] sai o inset do topo). Quando
/// o dado chega, o palco real nasce por baixo e este painter só sai de cena.
///
/// [clock] = ms desde o início da carga; [erro] = 0..1 (saída do laço em 350 ms
/// e constelação fraca parada). Com [reduce] não há pulso viajando nem
/// cintilar: as 9 estrelas respiram juntas, só em opacidade.
class ConstellationLoadingPainter extends CustomPainter {
  ConstellationLoadingPainter({
    required this.clock,
    required this.erro,
    required this.scale,
    required this.cy,
    required this.patient,
    required this.dark,
    required this.reduce,
  }) : super(repaint: Listenable.merge([clock, erro]));

  final ValueListenable<double> clock;
  final ValueListenable<double> erro;
  /// Zoom informado pela entrada (a disposição já sai pronta em zoom 1).
  final double scale;
  final double cy;
  final bool patient;
  final bool dark;
  final bool reduce;

  final ConstellationGeometryCache _cache = ConstellationGeometryCache();
  final Map<String, Path> _ghost = {};
  final Paint _p = Paint();

  Color get _ink => dark ? Colors.white : const Color(0xFF0D1B3D);

  static double _alpha(double a) => _c01(a);

  /// Brilho `f` (0..1) e posição do pulso `k` (-1 = sem pulso) de um nó.
  /// Reduzir movimento: respiração única de opacidade, sem pulso.
  static ({double k, double f}) loop(int order, double tl, bool reduce) {
    if (reduce) {
      return (
        k: -1,
        f: .3 + .4 * (.5 - .5 * math.cos(tl / 1000 * math.pi)),
      );
    }
    final ph = tl / kLoadingLoopMs - order / 9;
    if (ph < 0) return (k: -1, f: 0);
    final u = ph % 1;
    if (u < .35) {
      // pulso viajando pela MESMA curva da trilha real (+ resto do brilho do
      // ciclo anterior)
      return (
        k: Curves.easeOutCubic.transform(u / .35),
        f: ph >= 1 ? math.exp(-4.2 * (u + .65)) : 0,
      );
    }
    return (k: -1, f: math.exp(-4.2 * (u - .35)));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final tl = clock.value;
    final w = size.width;
    final eErr = erro.value;
    final fade = _c01(1 - eErr); // 4/5: o laço sai em 350 ms no erro
    final ent = reduce ? 1.0 : _c01(tl / 300);
    final lt = !dark;

    // estrelas do fundo (as mesmas do palco)
    final starBase = dark ? Colors.white : const Color(0xFF00B2A9);
    for (final s in kConstellationStars) {
      final x = (s.x % 460 + 460) % 460;
      final tw = reduce ? .8 : .6 + .4 * math.sin(tl / 1000 * s.f + s.p);
      _p
        ..style = PaintingStyle.fill
        ..shader = null
        ..color = starBase.withValues(
            alpha: _alpha((dark ? 1.0 : .25) * s.a * ent * tw));
      canvas.drawCircle(Offset(x, s.y), s.r * (dark ? 1 : 1.6), _p);
    }

    final layout = _layoutFor(size);
    canvas.save();
    canvas.translate(w / 2, layout.cy);

    // anéis das camadas: arco 0→360° em 500 ms; tracejado anda 4 px/s
    final re = reduce ? 1.0 : _c01(tl / 500);
    _p
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.butt
      ..color = _ink.withValues(alpha: .16 * (dark ? 1 : .8));
    for (final r in const [
      [104.0, 0.0, 360.0],
      [185.0, -160.0, -20.0],
      [185.0, 20.0, 160.0],
    ]) {
      final a0 = r[1] * math.pi / 180;
      final sweep = (r[2] - r[1]) * math.pi / 180;
      canvas.drawPath(
          constellationDashedPath(r[0], a0, sweep * re, 3, 7).transform(
              Matrix4.diagonal3Values(layout.sx, layout.sy, 1).storage),
          _p);
    }

    final slots = kConstellationSlots;
    for (final slot in slots) {
      final o = kConstellationOrder[slot.id] ?? 0;
      final off = layout.offsets[slot.id]!;
      final cL = kLoadingBrand[o % 4];
      final lp = loop(o, tl, reduce);
      final f = lp.f * fade;
      final k = eErr > 0 ? -1.0 : lp.k;
      final geo = _cache.link(slot.id, off);

      // trilha-fantasma (pontilhada) e trilha acesa pelo laço
      _p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _ink.withValues(alpha: (lt ? .2 : .14) * ent);
      canvas.drawPath(
          _ghost.putIfAbsent(slot.id, () => _dots(geo.metric)), _p);
      if (f > .02) {
        _p
          ..strokeWidth = 1.3
          ..color = cL.withValues(alpha: _alpha(f * .6));
        canvas.drawPath(geo.path, _p);
      }

      // pulso viajando (cometa)
      if (k >= 0) {
        _p.style = PaintingStyle.fill;
        for (var j = 0; j <= 10; j++) {
          final q = constellationCurvePoint(off, math.max(0, k - .3 * (1 - j / 10)));
          _p.color = cL.withValues(alpha: _alpha(fade * (j / 10) * .85));
          canvas.drawCircle(q, .8 + 1.4 * j / 10, _p);
        }
        final h = constellationCurvePoint(off, k);
        _p.color = cL.withValues(alpha: _alpha(.25 * fade));
        canvas.drawCircle(h, 6, _p);
        _p.color = (lt ? cL : Colors.white)
            .withValues(alpha: _alpha(.95 * fade));
        canvas.drawCircle(h, 2.2, _p);
      }

      // estrela: ponto-fantasma, halo, núcleo e faísca em cruz
      _p
        ..style = PaintingStyle.fill
        ..shader = null
        ..color = _ink.withValues(alpha: _alpha((lt ? .34 : .4) * ent));
      canvas.drawCircle(off, 2, _p);
      if (f > .02) {
        final hr = 6 + 14 * f;
        _p.shader = ui.Gradient.radial(off, hr, [
          cL.withValues(alpha: _alpha((lt ? .7 : .55) * f)),
          cL.withValues(alpha: 0),
        ]);
        canvas.drawCircle(off, hr, _p);
        _p
          ..shader = null
          ..color = (lt ? cL : Colors.white)
              .withValues(alpha: _alpha(.4 + .6 * f));
        canvas.drawCircle(off, 2 + 1.6 * f, _p);
        if (!reduce) {
          final z = 4 + 9 * f;
          _p
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = (lt ? cL : Colors.white)
                .withValues(alpha: _alpha(f * .8));
          canvas.drawLine(off - Offset(z, 0), off + Offset(z, 0), _p);
          canvas.drawLine(off - Offset(0, z), off + Offset(0, z), _p);
        }
      }

      // coroa do centro: o "girador" próprio do mapa
      final a = math.atan2(off.dy, off.dx);
      final rect = Rect.fromCircle(center: Offset.zero, radius: 46);
      _p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = _ink.withValues(alpha: .14 * ent);
      canvas.drawArc(rect, a - .2, .4, false, _p);
      if (f > .02) {
        _p.color = cL.withValues(alpha: _alpha(f * .95));
        canvas.drawArc(rect, a - .2, .4, false, _p);
      }
      _p.strokeCap = StrokeCap.butt;
    }

    // centro: ponto que respira
    final br = reduce ? .5 : .5 + .5 * math.sin(tl / 700);
    _p
      ..style = PaintingStyle.fill
      ..color = (lt ? const Color(0xFF3B82F6) : const Color(0xFF7B5CF6))
          .withValues(alpha: _alpha((.18 + .14 * br) * ent));
    canvas.drawCircle(Offset.zero, 13 + 3 * br, _p);
    _p.color = _ink.withValues(alpha: _alpha(.75 * ent));
    canvas.drawCircle(Offset.zero, 4, _p);

    canvas.restore();
  }

  Size? _layoutSize;
  OverviewLayout? _overview;

  OverviewLayout _layoutFor(Size size) {
    if (_overview != null && _layoutSize == size) return _overview!;
    _layoutSize = size;
    final inset = cy - kConstellationCenterY;
    _ghost.clear();
    _cache.ensureLayout('${size.width}x${size.height}');
    return _overview = layoutOverview(
      width: size.width,
      screenHeight: size.height,
      headerBottom: inset + (patient ? 114 : 148),
      hudHeight: patient ? 74 : 92,
      bottomInset: 0,
      textScale: 1,
      nodes: {
        for (final slot in kConstellationSlots)
          slot.id: const OverviewNodeBox(radius: 31, label: Size(72, 26)),
      },
    );
  }

  /// Trilha-fantasma: pontinhos de 2 px a cada 8, como a fibra dos nós vazios.
  static Path _dots(ui.PathMetric m) {
    final path = Path();
    for (var d = 0.0; d < m.length; d += 8) {
      path.addPath(m.extractPath(d, math.min(d + 2, m.length)), Offset.zero);
    }
    return path;
  }

  @override
  bool shouldRepaint(ConstellationLoadingPainter old) =>
      old.patient != patient ||
      old.dark != dark ||
      old.reduce != reduce ||
      old.cy != cy;
}
