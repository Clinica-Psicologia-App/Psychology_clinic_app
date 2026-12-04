import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;

import 'package:flutter/material.dart';

import '../mental_map_formulation_widgets.dart' show MentalMapFormulationTab;
import 'constellation_model.dart';

/// Um nó como o painter o vê (posição no mundo + aparência).
class ConstellationPaintNode {
  const ConstellationPaintNode({
    required this.id,
    required this.layer,
    required this.offset,
    required this.style,
    required this.items,
    required this.index,
  });

  final String id;
  final MentalMapFormulationTab layer;
  final Offset offset;
  final ConstellationNodeStyle style;
  final int items;
  final int index;

  /// Posição horária a partir do topo: ritmo da entrada (carregamento próprio).
  int get order => kConstellationOrder[id] ?? index;
}

class ConstellationStar {
  const ConstellationStar(this.x, this.y, this.r, this.a, this.f, this.p, this.z);
  final double x, y, r, a, f, p, z;
}

final List<ConstellationStar> kConstellationStars = () {
  var sd = 7;
  double rnd() {
    sd = (sd * 16807) % 2147483647;
    return sd / 2147483647;
  }

  return [
    for (var i = 0; i < 80; i++)
      ConstellationStar(rnd() * 460, rnd() * 700, .5 + rnd() * 1.2, .25 + rnd() * .6,
          .5 + rnd() * 1.5, rnd() * 6, .3 + rnd() * .7),
  ];
}();

/// Geometria da constelação que só muda com o layout (posição dos nós):
/// caminhos das ligações (e suas métricas), traços dos anéis e dos contornos.
/// Fica no estado do palco e é reaproveitada entre quadros e entre instâncias
/// do painter; só é recalculada quando o layout muda. [builds] conta cada
/// geometria construída (o teste prova que, no regime, não sobe).
class ConstellationGeometryCache {
  int builds = 0;
  int layoutBuilds = 0;
  String? _layoutKey;
  final Map<String, ConstellationLinkGeometry> _links = {};
  final Map<String, Path> _dashed = {};
  final Map<String, Path> _scaled = {};

  /// Caminho que depende também da escala do layout (anéis em elipse).
  Path scaled(String key, Path Function() build) =>
      _scaled.putIfAbsent(key, build);

  /// Chame no começo de cada pintura com a chave do layout.
  void ensureLayout(String key) {
    if (_layoutKey == key) return;
    _layoutKey = key;
    _links.clear();
    _scaled.clear();
    layoutBuilds++;
  }

  ConstellationLinkGeometry link(String id, Offset node) => _links.putIfAbsent(id, () {
        builds++;
        final c = constellationControlPoint(node);
        final path = Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(c.dx, c.dy, node.dx, node.dy);
        return ConstellationLinkGeometry(path, path.computeMetrics().first);
      });

  /// Traço de um arco com tracejado, centrado na origem.
  Path dashed(String key, double r, double start, double sweep, double dash,
          double gap) =>
      _dashed.putIfAbsent(key, () {
        builds++;
        return constellationDashedPath(r, start, sweep, dash, gap);
      });
}

class ConstellationLinkGeometry {
  ConstellationLinkGeometry(this.path, this.metric);
  final Path path;
  final ui.PathMetric metric;
  Path? dots;
}

Path constellationDashedPath(
    double r, double start, double sweep, double dash, double gap) {
  final path = Path();
  if (sweep.abs() < 0.001) return path;
  final step = (dash + gap) / r;
  final dashSweep = dash / r;
  final n = (sweep.abs() / step).floor();
  final rect = Rect.fromCircle(center: Offset.zero, radius: r);
  for (var i = 0; i <= n; i++) {
    final a = start + i * step * sweep.sign;
    final remain = sweep.abs() - i * step;
    if (remain <= 0) break;
    path.addArc(rect, a, math.min(dashSweep, remain) * sweep.sign);
  }
  return path;
}

class _Ring {
  const _Ring(this.layer, this.radius, this.a0, this.a1);
  final MentalMapFormulationTab layer;
  final double radius;
  final double a0;
  final double a1;
}

const _rings = [
  // Os anéis não têm texto (decisão do Bruno): só o traço da camada.
  _Ring(MentalMapFormulationTab.nucleus, 104, 0, 360),
  _Ring(MentalMapFormulationTab.history, 185, -160, -20),
  _Ring(MentalMapFormulationTab.plan, 185, 20, 160),
];

double _clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

/// Desenha o fundo vivo da constelação: estrelas, anéis das camadas, ligações
/// com partículas de fluxo, coroa do centro, halos e contornos dos nós. Os
/// nós em si (orbe, ícone, rótulo) são widgets por cima, para ter toque e
/// semântica. Tudo aqui é só traço/círculo (sem MaskFilter), e só repinta
/// com o relógio, a câmera ou a entrada.
class ConstellationPainter extends CustomPainter {
  ConstellationPainter({
    required this.camera,
    required this.clock,
    required this.entrance,
    required this.ripple,
    required this.nodes,
    required this.focusId,
    required this.layer,
    required this.patient,
    required this.dark,
    required this.empty,
    required this.reduceMotion,
    required this.cache,
    this.ringScale = const Offset(1, 1),
  })  : _layoutKey = [
          'r${ringScale.dx},${ringScale.dy}',
          for (final n in nodes) '${n.id}@${n.offset.dx},${n.offset.dy}',
        ].join('|'),
        super(
          repaint: Listenable.merge([camera, clock, entrance, ripple]),
        );

  final ConstellationGeometryCache cache;
  final String _layoutKey;

  /// Escala (horizontal, vertical) dos anéis das camadas.
  final Offset ringScale;

  final ValueListenable<ConstellationCamera> camera;
  final ValueListenable<double> clock;
  final Animation<double> entrance;
  final Animation<double> ripple;
  final List<ConstellationPaintNode> nodes;
  final String? focusId;
  final MentalMapFormulationTab? layer;
  final bool patient;
  final bool dark;
  final bool empty;
  final bool reduceMotion;

  // Por instância (o painter é recriado quando muda foco/camada/tema): criados
  // uma vez, sem alocação por quadro.
  late final List<ui.Shader> _linkShaders = [
    for (final n in nodes) _linkShader(n),
  ];
  final Paint _p = Paint();

  Color get _ink => dark ? Colors.white : const Color(0xFF0D1B3D);

  @override
  void paint(Canvas canvas, Size size) {
    cache.ensureLayout(_layoutKey);
    final cam = camera.value;
    final t = reduceMotion ? 0.35 : clock.value;
    final e = reduceMotion ? 1.0 : entrance.value;
    final ms = e * 900;
    final w = size.width;

    _paintStars(canvas, cam, t, e);

    canvas.save();
    canvas.translate(w / 2 - cam.x * cam.s, cam.cy - cam.y * cam.s);
    canvas.scale(cam.s);

    _paintRings(canvas, ms);
    for (final n in nodes) {
      _paintLink(canvas, n, ms, t);
    }
    _paintCrown(canvas, ms);
    _paintRipple(canvas);
    for (final n in nodes) {
      _paintNodeDecor(canvas, n, ms, t);
    }
    canvas.restore();
  }

  // ---- estrelas ----------------------------------------------------------
  void _paintStars(Canvas canvas, ConstellationCamera cam, double t, double e) {
    final base = dark ? Colors.white : const Color(0xFF00B2A9);
    for (final s in kConstellationStars) {
      final x = ((s.x - cam.x * s.z * .25) % 460 + 460) % 460;
      final y = s.y - cam.y * s.z * .25;
      final twinkle = reduceMotion ? .8 : .6 + .4 * math.sin(t * s.f + s.p);
      final a = (dark ? 1.0 : .25) * s.a * math.min(1, e * 3) * twinkle;
      _p
        ..style = PaintingStyle.fill
        ..color = base.withValues(alpha: a.clamp(0.0, 1.0));
      canvas.drawCircle(Offset(x, y), s.r * (dark ? 1 : 1.6), _p);
    }
  }

  // ---- anéis -------------------------------------------------------------
  void _paintRings(Canvas canvas, double ms) {
    final re = _clamp01((ms - 100) / 500);
    for (final r in _rings) {
      final on = layer == r.layer;
      final al = (on ? .5 : (layer != null || focusId != null ? .06 : .16)) *
          (dark ? 1 : .8);
      _p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.butt
        ..color = on
            ? const Color(0xFF00B2A9).withValues(alpha: .8)
            : _ink.withValues(alpha: al);
      final a0 = r.a0 * math.pi / 180;
      final fullSweep = (r.a1 - r.a0) * math.pi / 180;
      if (re >= 1) {
        canvas.drawPath(
          cache.scaled(
              'ring-${r.layer.name}',
              () => _stretch(cache.dashed(
                  'ring-${r.layer.name}', r.radius, a0, fullSweep, 3, 7))),
          _p,
        );
      } else {
        // só na entrada (900 ms): o traço cresce, então é montado na hora
        canvas.drawPath(
            _stretch(_dashedPathAt(
                Offset.zero, r.radius, a0, fullSweep * re, 3, 7)),
            _p);
      }
    }
  }

  Path _stretch(Path path) => ringScale == const Offset(1, 1)
      ? path
      : path.transform(
          Matrix4.diagonal3Values(ringScale.dx, ringScale.dy, 1).storage);

  ui.Shader _linkShader(ConstellationPaintNode n) {
    final st = n.style;
    final dim = _dim(n);
    final from = (dark ? Colors.white : const Color(0xFF3B82F6))
        .withValues(alpha: (st.active ? .55 : .18) * dim);
    final to = st.color.withValues(alpha: (st.active ? .8 : .25) * dim);
    return ui.Gradient.linear(Offset.zero, n.offset, [from, to]);
  }

  /// Arco tracejado montado na hora (só durante a entrada de 900 ms).
  Path _dashedPathAt(
      Offset c, double r, double start, double sweep, double dash, double gap) {
    return constellationDashedPath(r, start, sweep, dash, gap).shift(c);
  }

  /// Círculo tracejado: do cache quando o raio é estável (depois da entrada).
  void _dashedCircle(
      Canvas canvas, Offset c, double r, double dash, double gap, bool stable) {
    if (stable) {
      final path = cache.dashed(
          'c-${r.toStringAsFixed(1)}-$dash-$gap', r, 0, math.pi * 2, dash, gap);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.drawPath(path, _p);
      canvas.restore();
    } else {
      canvas.drawPath(_dashedPathAt(c, r, 0, math.pi * 2, dash, gap), _p);
    }
  }

  // ---- ligações + partículas --------------------------------------------
  double _dim(ConstellationPaintNode n) =>
      (focusId != null && focusId != n.id) ||
              (layer != null && layer != n.layer)
          ? .25
          : 1.0;

  void _paintLink(
      Canvas canvas, ConstellationPaintNode n, double ms, double t) {
    // Trilha cresce do centro: Interval(35·o, 35·o + 400) com easeOutCubic.
    final lp = Curves.easeOutCubic
        .transform(_clamp01((ms - n.order * 35) / 400));
    if (lp <= 0) return;
    final st = n.style;
    final dim = _dim(n);
    final hot = focusId == n.id;
    final geo = cache.link(n.id, n.offset);
    _p
      ..style = PaintingStyle.stroke
      ..strokeWidth = hot ? 2.2 : (st.active ? 1.4 : 1)
      ..shader = _linkShaders[n.index];
    if (st.active) {
      if (lp >= 1) {
        canvas.drawPath(geo.path, _p);
      } else {
        canvas.drawPath(geo.metric.extractPath(0, geo.metric.length * lp), _p);
      }
    } else if (lp >= 1) {
      // Nó sem dado: fibra tênue pontilhada (montada uma vez por layout).
      canvas.drawPath(geo.dots ??= _buildDots(geo, 1), _p);
    } else {
      canvas.drawPath(_buildDots(geo, lp), _p);
    }
    _p.shader = null;

    // Estado vazio: uma faísca percorre a fibra uma vez (nó-convite).
    final e = ms / 900;
    if (empty && !reduceMotion && e > .3 && e < 1) {
      final pt = constellationCurvePoint(n.offset, (e - .3) / .7);
      _p
        ..style = PaintingStyle.fill
        ..color = const Color(0xFF00B2A9).withValues(alpha: .9);
      canvas.drawCircle(pt, 2.2, _p);
    }

    if (!st.active || ms < 900) return;
    final np =
        constellationParticleCount(items: n.items, patient: patient, hot: hot);
    final sp = (patient ? .10 : .16) * (hot ? 1.8 : 1);
    for (var j = 0; j < np; j++) {
      final u = reduceMotion
          ? (j + .5) / np
          : ((t * sp + j / np + n.index * .13) % 1);
      final pt = constellationCurvePoint(n.offset, 1 - u);
      final a = math.sin(math.pi * u) * dim;
      _p
        ..style = PaintingStyle.fill
        ..color = st.color.withValues(alpha: .22 * a);
      canvas.drawCircle(pt, 5, _p);
      _p.color = (dark ? Colors.white : st.color).withValues(alpha: .95 * a);
      canvas.drawCircle(pt, 1.7, _p);
    }
  }

  Path _buildDots(ConstellationLinkGeometry geo, double lp) {
    final len = geo.metric.length * lp;
    var d = 0.0;
    final dashed = Path();
    while (d < len) {
      dashed.addPath(
        geo.metric.extractPath(d, math.min(d + 2, len)),
        Offset.zero,
      );
      d += 8;
    }
    return dashed;
  }

  // ---- coroa do centro ---------------------------------------------------
  void _paintCrown(Canvas canvas, double ms) {
    _p
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..shader = null;
    final rect = Rect.fromCircle(center: Offset.zero, radius: 46);
    for (var i = 0; i < nodes.length; i++) {
      final n = nodes[i];
      final a = math.atan2(n.offset.dy, n.offset.dx);
      final on = n.style.active && ms / 900 * 9 > i;
      _p.color = on
          ? n.style.color.withValues(alpha: focusId != null ? .4 : .95)
          : _ink.withValues(alpha: .14);
      canvas.drawArc(rect, a - .2, .4, false, _p);
    }
    _p.strokeCap = StrokeCap.butt;
  }

  // ---- onda do foco ------------------------------------------------------
  void _paintRipple(Canvas canvas) {
    final k = ripple.value;
    if (reduceMotion || k <= 0 || k >= 1 || focusId == null) return;
    final n = nodes.where((x) => x.id == focusId).firstOrNull;
    if (n == null) return;
    final eased = Curves.easeInOutCubic.transform(k);
    _p
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = n.style.color.withValues(alpha: 1 - k);
    canvas.drawCircle(n.offset, 28 + 50 * eased, _p);
  }

  // ---- halo e contorno de cada nó ---------------------------------------
  void _paintNodeDecor(
      Canvas canvas, ConstellationPaintNode n, double ms, double t) {
    // Orbe nasce sobre a estrela: Interval(150 + 40·o, 470 + 40·o), easeOutBack.
    final p = Curves.easeOutBack
        .transform(_clamp01((ms - (150 + n.order * 40)) / 320));
    if (p <= 0) return;
    final st = n.style;
    final dim = _dim(n) == 1.0 ? 1.0 : .28;
    final r = st.diameter / 2 * p;
    final c = n.offset;
    _p
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..shader = null;

    if (!st.active) {
      // Nó apagado/convite: borda tracejada fraca, sem halo.
      _p.color = (dark ? Colors.white : const Color(0xFFCBD7EC))
          .withValues(alpha: (dark ? .38 : 1) * p * dim);
      _dashedCircle(canvas, c, r, 4, 4, ms >= 900);
      if (empty && !reduceMotion) {
        final k = _clamp01((ms - (650 + n.index * 30)) / 600);
        if (k > 0 && k < 1) {
          _p.color = Colors.white.withValues(alpha: math.sin(math.pi * k) * .9);
          canvas.drawCircle(c, r + 2, _p);
        }
      }
      return;
    }

    // halo pulsante (parado com "reduzir movimento")
    if (!reduceMotion && ms >= 900) {
      final period = constellationHaloPeriod(st.intensity);
      final ph = (t % period) / period;
      _p.color = st.color.withValues(alpha: .6 * (1 - ph) * dim);
      canvas.drawCircle(c, (st.diameter / 2 + 9) * (.78 + .62 * ph), _p);
    }
    // anel: cheio = preenchido, tracejado = parcial
    _p.color = st.color.withValues(alpha: .7 * p * dim);
    final ringR = r + 5;
    if (st.dashed) {
      _dashedCircle(canvas, c, ringR, 4, 3, ms >= 900);
    } else {
      canvas.drawCircle(c, ringR, _p);
    }
  }

  @override
  bool shouldRepaint(ConstellationPainter old) =>
      old.nodes != nodes ||
      old.focusId != focusId ||
      old.layer != layer ||
      old.patient != patient ||
      old.dark != dark ||
      old.empty != empty ||
      old.reduceMotion != reduceMotion ||
      old.ringScale != ringScale;
}
