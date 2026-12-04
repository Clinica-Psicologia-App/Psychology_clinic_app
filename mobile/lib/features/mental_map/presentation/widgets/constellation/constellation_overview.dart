// Visão inicial da constelação como no protótipo aprovado: os nove círculos
// ocupam o espaço entre o cabeçalho e o bloco de baixo. Só geometria.
import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'constellation_model.dart';

const double kOverviewBottomMargin = 18;
const double _gap = 8;
const double _centerRadius = 46; // coroa do centro
const double _maxScale = 1.15;
const double _wideWidth = 900;

/// Texto maior em tela estreita: os círculos abrem espaço para os rótulos.
bool overviewCompact(double width, double textScale) =>
    textScale > 1.05 && width < _wideWidth;

double overviewLabelWidth(double width, double textScale) =>
    (overviewCompact(width, textScale) ? 88 : 96) * textScale;

/// Posição de cada círculo em torno do centro, antes da escala.
Map<String, Offset> overviewSpread(double width, double textScale) {
  if (overviewCompact(width, textScale)) {
    return const {
      'schemas': Offset(0, -202),
      'history': Offset(-120, -196),
      'parental': Offset(120, -196),
      'personality': Offset(-120, -52),
      'modes': Offset(120, -52),
      'attachment': Offset(-63, 82),
      'coping': Offset(63, 82),
      'goals': Offset(-120, 202),
      'problems': Offset(120, 202),
    };
  }
  return {
    for (final slot in kConstellationSlots) slot.id: slot.offset,
    'goals': const Offset(-132, 158),
    'problems': const Offset(132, 158),
  };
}

/// Tamanho de um círculo: raio com o anel e o rótulo já medido.
class OverviewNodeBox {
  const OverviewNodeBox({required this.radius, required this.label});
  final double radius;
  final Size label;
}

class OverviewLayout {
  const OverviewLayout({
    required this.offsets,
    required this.sx,
    required this.sy,
    required this.cy,
    required this.height,
  });

  /// Posição de cada círculo em relação ao centro (zoom 1).
  final Map<String, Offset> offsets;

  /// Escala horizontal e vertical das posições (e dos anéis).
  final double sx;
  final double sy;

  /// Linha do palco onde fica o centro do mapa.
  final double cy;

  /// Altura do palco: a tela, ou mais se não couber (a página rola).
  final double height;
}

OverviewLayout layoutOverview({
  required double width,
  required double screenHeight,
  required double headerBottom,
  required double hudHeight,
  required double bottomInset,
  required double textScale,
  required Map<String, OverviewNodeBox> nodes,
}) {
  final spread = overviewSpread(width, textScale);
  final labelWidth = overviewLabelWidth(width, textScale);
  final ids = [
    for (final id in spread.keys)
      if (nodes.containsKey(id)) id,
  ];
  final maxX = ids.fold(1.0, (m, id) => math.max(m, spread[id]!.dx.abs()));
  final limitX = math.max(.5, (width / 2 - 4 - labelWidth / 2) / maxX);

  double sxFor(double s) =>
      math.min(limitX, width >= _wideWidth ? 1.9 : math.max(s, 1.0));

  List<(Rect, Rect)> boxes(double s) {
    final sx = sxFor(s);
    return [
      for (final id in ids)
        () {
          final c = Offset(spread[id]!.dx * sx, spread[id]!.dy * s);
          final n = nodes[id]!;
          return (
            Rect.fromCircle(center: c, radius: n.radius),
            Rect.fromLTWH(c.dx - n.label.width / 2, c.dy + n.radius - 1,
                n.label.width, n.label.height),
          );
        }(),
    ];
  }

  (double, double) extent(double s) {
    var top = -_centerRadius;
    var bottom = _centerRadius;
    for (final (orb, label) in boxes(s)) {
      top = math.min(top, orb.top);
      bottom = math.max(bottom, label.bottom);
    }
    return (top, bottom);
  }

  bool clear(double s) {
    final center = Rect.fromCircle(center: Offset.zero, radius: _centerRadius);
    final all = boxes(s);
    for (var i = 0; i < all.length; i++) {
      final (orb, label) = all[i];
      if (orb.deflate(4).overlaps(center.deflate(8)) ||
          label.overlaps(center.deflate(4))) {
        return false;
      }
      for (var j = 0; j < all.length; j++) {
        if (i == j) continue;
        if (label.overlaps(all[j].$1) || label.overlaps(all[j].$2)) {
          return false;
        }
      }
    }
    return true;
  }

  final available = screenHeight -
      kOverviewBottomMargin -
      bottomInset -
      hudHeight -
      _gap -
      (headerBottom + _gap);
  var s = math.min(_maxScale, limitX);
  while (s > .6) {
    final (top, bottom) = extent(s);
    if (bottom - top <= available) break;
    s -= .01;
  }
  // Nunca encolher a ponto de um rótulo tocar outro círculo: o palco cresce.
  var clearAt = s;
  while (!clear(clearAt) && clearAt < 1.6) {
    clearAt += .01;
  }
  if (clear(clearAt)) s = clearAt;

  final (top, bottom) = extent(s);
  final height = math.max(
    screenHeight,
    headerBottom +
        _gap +
        (bottom - top) +
        _gap +
        hudHeight +
        kOverviewBottomMargin +
        bottomInset,
  );
  final y0 = headerBottom + _gap;
  final y1 = height - kOverviewBottomMargin - bottomInset - hudHeight - _gap;
  final sx = sxFor(s);
  return OverviewLayout(
    offsets: {
      for (final id in spread.keys)
        id: Offset(spread[id]!.dx * sx, spread[id]!.dy * s),
    },
    sx: sx,
    sy: s,
    cy: y0 + (y1 - y0) / 2 - (top + bottom) / 2,
    height: height.ceilToDouble(),
  );
}
