// Disposição radial de um nível da árvore (porte do drawStage() do protótipo
// aprovado). Só geometria: recebe os tamanhos dos rótulos já medidos.
import 'dart:math' as math;

import 'package:flutter/painting.dart';

const double kTreeUpRadius = 24;
const double kTreeKidRadius = 26;
const double kTreeFocusGap = 8; // entre o orbe do foco e o rótulo dele
const double kTreeKidGap = 4;
const double _minRowGap = 8;
const double _bottomPad = 10;

/// A partir desta largura o nível usa a elipse (pai à esquerda).
const double kTreeWideWidth = 900;

double treeKidWidth(double width, double textScale) => (width >= kTreeWideWidth
        ? 150 * textScale
        : math.min(132 * textScale, (width - 8) / 2 - 2))
    .roundToDouble();

double treeFocusWidth(double width) =>
    math.min(width - 24, width >= kTreeWideWidth ? 340 : 330);

/// Largura máxima do rótulo do pai (à direita dele em retrato, abaixo no largo).
double treeUpLabelWidth(double width) =>
    width >= kTreeWideWidth ? 190 : width / 2 - 24 - 10 - 6;

class TreeLayout {
  const TreeLayout({
    required this.up,
    required this.focus,
    required this.kids,
    required this.focusRadius,
    required this.upLabel,
    required this.height,
    required this.wide,
  });

  /// Centro do orbe do pai, do foco e de cada ramo.
  final Offset up;
  final Offset focus;
  final List<Offset> kids;
  final double focusRadius;

  /// Onde fica o rótulo do pai (vazio quando o pai é o centro do mapa).
  final Rect upLabel;

  /// Altura de palco necessária; maior que a pedida, a página rola.
  final double height;
  final bool wide;
}

/// [top] é a base do cabeçalho; [height] a altura disponível; [bottomInset] a
/// barra de gestos. [upLabel] é nulo/zero quando o pai é o centro do mapa.
TreeLayout layoutTree({
  required double width,
  required double height,
  required double top,
  required double bottomInset,
  required Size upLabel,
  required Size focusLabel,
  required List<double> kidLabelHeights,
  required double kidWidth,
}) {
  if (width >= kTreeWideWidth) {
    final wide = _wide(width, height, top, bottomInset, upLabel, focusLabel,
        kidLabelHeights, kidWidth);
    if (wide != null) return wide;
  }
  return _rows(width, height, top, bottomInset, upLabel, focusLabel,
      kidLabelHeights, kidWidth);
}

/// Retrato: fileiras em volta do centro (pai em cima, pares acima e abaixo),
/// para o nome inteiro caber.
TreeLayout _rows(
  double width,
  double height,
  double top,
  double bottomInset,
  Size upLabel,
  Size focusLabel,
  List<double> kidLabelHeights,
  double kidWidth,
) {
  final w2 = width / 2;
  const r = 36.0;
  final n = kidLabelHeights.length;
  final hs = [
    for (final h in kidLabelHeights) kTreeKidRadius * 2 + kTreeKidGap + h,
  ];
  final hUp = math.max(kTreeUpRadius * 2, upLabel.height);
  final hFocus = r * 2 + kTreeFocusGap + focusLabel.height;
  final above = <List<int>>[
    if (n >= 3) [0, 1],
  ];
  final below = <List<int>>[];
  var i = n >= 3 ? 2 : 0;
  while (i < n) {
    if (n - i >= 2) {
      below.add([i, i + 1]);
      i += 2;
    } else {
      below.add([i]);
      i += 1;
    }
  }
  double rowHeight(List<int> row) => row.map((k) => hs[k]).reduce(math.max);
  final rows = [...above, ...below];
  final total = hUp + hFocus + rows.fold(0.0, (a, row) => a + rowHeight(row));
  final gaps = rows.length + 1;
  final needed = top + total + _minRowGap * gaps + _bottomPad + bottomInset;
  final stage = math.max(height, needed);
  final bottom = stage - _bottomPad - bottomInset;
  final gap =
      ((bottom - top - total) / (gaps + 1)).clamp(_minRowGap, 42.0).toDouble();
  var y = top + math.max(0.0, (bottom - top - total - gap * gaps) * .42);
  final xOuter = math.min(w2 - kidWidth / 2 - 3, 132.0);
  final xInner = kidWidth / 2 + 3;
  final kids = List<Offset>.filled(n, Offset.zero);
  void place(List<int> row, bool lastOfMany) {
    final x = lastOfMany ? math.max(xInner, xOuter * .74) : xOuter;
    for (var j = 0; j < row.length; j++) {
      kids[row[j]] = Offset(
        row.length == 1 ? w2 : w2 + (j == 0 ? -x : x),
        y + kTreeKidRadius,
      );
    }
    y += rowHeight(row) + gap;
  }

  final up = Offset(w2, y + hUp / 2);
  y += hUp + gap;
  for (final row in above) {
    place(row, false);
  }
  final focus = Offset(w2, y + r);
  y += hFocus + gap;
  for (var j = 0; j < below.length; j++) {
    place(below[j], j == below.length - 1 && below.length > 1);
  }
  return TreeLayout(
    up: up,
    focus: focus,
    kids: kids,
    focusRadius: r,
    upLabel: upLabel.isEmpty
        ? Rect.zero
        : Rect.fromLTWH(up.dx + kTreeUpRadius + 10, up.dy - upLabel.height / 2,
            upLabel.width, upLabel.height),
    height: stage,
    wide: false,
  );
}

/// Largo: elipse com o pai à esquerda. Nulo se algo não couber (aí valem as
/// fileiras).
TreeLayout? _wide(
  double width,
  double height,
  double top,
  double bottomInset,
  Size upLabel,
  Size focusLabel,
  List<double> kidLabelHeights,
  double kidWidth,
) {
  const r = 44.0;
  final w2 = width / 2;
  final bottom = height - _bottomPad - bottomInset;
  final cy = top + (bottom - top) / 2 - 16;
  final rx = math.min(350.0, w2 - kidWidth / 2 - 20);
  final ry = math.min(215.0, (bottom - top) / 2 - 100);
  if (ry <= 0) return null;
  final focus = Offset(w2, cy);
  final up = Offset(w2 - rx, cy);
  final n = kidLabelHeights.length;
  final span = n >= 4 ? 130.0 : (n == 3 ? 100.0 : (n == 2 ? 80.0 : 0.0));
  final kids = [
    for (var i = 0; i < n; i++)
      () {
        final a = (-span + 2 * span * (i + .5) / n) * math.pi / 180;
        return Offset(w2 + rx * math.cos(a), cy + ry * math.sin(a));
      }(),
  ];
  final upRect = upLabel.isEmpty
      ? Rect.zero
      : Rect.fromLTWH(up.dx - upLabel.width / 2, up.dy + kTreeUpRadius + 10,
          upLabel.width, upLabel.height);
  // (item, retângulo): orbe e rótulo do mesmo item não contam como colisão
  final boxes = <(int, Rect)>[
    (-1, Rect.fromCircle(center: up, radius: kTreeUpRadius)),
    if (!upRect.isEmpty) (-1, upRect),
    (-2, Rect.fromCircle(center: focus, radius: r)),
    (
      -2,
      Rect.fromLTWH(focus.dx - focusLabel.width / 2,
          focus.dy + r + kTreeFocusGap, focusLabel.width, focusLabel.height)
    ),
    for (var i = 0; i < n; i++)
      (
        i,
        Rect.fromLTWH(
            kids[i].dx - kidWidth / 2,
            kids[i].dy - kTreeKidRadius,
            kidWidth,
            kTreeKidRadius * 2 + kTreeKidGap + kidLabelHeights[i])
      ),
  ];
  for (var i = 0; i < boxes.length; i++) {
    final (item, b) = boxes[i];
    if (b.left < 0 || b.right > width || b.top < top || b.bottom > bottom) {
      return null;
    }
    for (var j = i + 1; j < boxes.length; j++) {
      if (boxes[j].$1 != item && b.overlaps(boxes[j].$2)) return null;
    }
  }
  return TreeLayout(
    up: up,
    focus: focus,
    kids: kids,
    focusRadius: r,
    upLabel: upRect,
    height: height,
    wide: true,
  );
}
