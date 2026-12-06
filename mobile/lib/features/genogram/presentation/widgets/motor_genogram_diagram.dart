import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_animations.dart';
import '../../domain/genogram_data.dart';
import '../../domain/genogram_gender.dart';
import '../../domain/genogram_layout.dart';
import '../../domain/genogram_layout_adapter.dart';
import '../../domain/genogram_person.dart';
import 'genogram_palette.dart';

/// Nome da faixa de cada geração (textos aprovados no protótipo). Gerações sem
/// nome aprovado ficam sem rótulo.
String? genogramGenerationLabel(int generation) => switch (generation) {
      -2 => 'Avós',
      -1 => 'Pais',
      0 => 'Paciente e irmãos',
      1 => 'Filhos',
      _ => null,
    };

/// Pessoas do genograma por geração (mais antiga primeiro), na mesma ordem do
/// desenho. Quem o motor não consegue ligar à família fica na chave
/// [genogramUnlinkedGeneration].
const genogramUnlinkedGeneration = 99;

Map<int, List<GenogramPerson>> genogramPeopleByGeneration(GenogramData data) {
  final input = buildLayoutInput(
    people: data.people,
    relationships: data.relationships,
  );
  final byId = {for (final p in data.people) p.id: p};
  final out = <int, List<GenogramPerson>>{};
  if (input == null) {
    return {
      genogramUnlinkedGeneration: [...data.people],
    };
  }
  final layout = buildGenogramStructure(
    people: input.people,
    edges: input.edges,
    focusId: input.focusId,
    twins: input.twins,
  );
  final diagram = positionGenogram(layout, colWidth: 116, rowHeight: 150);
  for (final n in diagram.nodes) {
    final p = byId[n.id];
    if (p == null) continue;
    out
        .putIfAbsent(
            n.connected ? n.generation : genogramUnlinkedGeneration, () => [])
        .add(p);
  }
  for (final list in out.values) {
    list.sort((a, b) => (a.birthYear ?? 9999).compareTo(b.birthYear ?? 9999));
  }
  final keys = out.keys.toList()..sort();
  return {for (final k in keys) k: out[k]!};
}

/// Comando do desenho para os botões da tela ("Ajustar à tela", + e −).
class GenogramViewController {
  _MotorGenogramDiagramState? _state;

  /// Enquadra a família inteira na tela.
  void fit() => _state?._fit();

  /// Aproxima (>1) ou afasta (<1) em torno do centro da tela.
  void zoomBy(double factor) => _state?._zoomBy(factor);
}

/// Desenho do genograma pelo MOTOR: monta a topologia + posições a partir dos
/// vínculos estruturais explícitos e desenha a árvore bilateral (linhagem
/// paterna à esquerda, materna à direita, gerações em faixas). Só faz sentido
/// quando há vínculos; a página decide entre este e o desenho por inferência.
class MotorGenogramDiagram extends StatefulWidget {
  const MotorGenogramDiagram({
    super.key,
    required this.data,
    this.showEmotional = true,
    this.onTapPerson,
    this.interactive = true,
    this.themeT = 0,
    this.viewController,
    this.focusPersonId,
    this.fitPadding = const EdgeInsets.all(8),
  });

  final GenogramData data;

  /// `false` desenha o diagrama estático (sem zoom/arraste, sem animação e sem
  /// fundo), ajustado à largura disponível — usado no pôster exportável.
  final bool interactive;

  /// Liga/desliga o overlay das relações emocionais (conflito, próxima…).
  final bool showEmotional;

  /// Chamado ao tocar num símbolo (edição no próprio diagrama). Recebe o id da
  /// pessoa. Quando nulo, os toques não fazem nada.
  final void Function(String personId)? onTapPerson;

  /// 0 = tema claro (padrão), 1 = escuro; valores no meio são a troca.
  final double themeT;

  /// Botões "Ajustar à tela" e zoom.
  final GenogramViewController? viewController;

  /// Pessoa aberta na folha: o resto do desenho esmaece.
  final String? focusPersonId;

  /// Folga ao enquadrar (os botões do zoom ficam sobre o desenho).
  final EdgeInsets fitPadding;

  /// `true` se há estrutura suficiente para o motor desenhar (ao menos um
  /// vínculo estrutural e um paciente).
  static bool hasStructure(GenogramData data) {
    final input = buildLayoutInput(
      people: data.people,
      relationships: data.relationships,
    );
    return input != null && input.edges.isNotEmpty;
  }

  @override
  State<MotorGenogramDiagram> createState() => _MotorGenogramDiagramState();
}

const _entryMs = 1400.0;

/// Escala (x) da matriz do enquadramento. O máximo entre os eixos não serve: o
/// eixo z fica em 1 e esconderia escalas menores que 1.
double _scaleX(Matrix4 m) => m.storage[0];

class _MotorGenogramDiagramState extends State<MotorGenogramDiagram>
    with TickerProviderStateMixin {
  /// Entrada: linhas se desenham por geração e os símbolos surgem.
  late final AnimationController _entry;

  /// Camada das relações liga/desliga (fade).
  late final AnimationController _rel;

  /// Esmaecer o resto do desenho quando a folha de uma pessoa está aberta.
  late final AnimationController _focus;

  /// Enquadrar e zoom.
  late final AnimationController _move;

  TransformationController? _tc;
  Matrix4Tween? _tween;
  Size? _viewport;
  bool _moved = false;
  bool _started = false;
  String? _focusShown;

  @override
  void initState() {
    super.initState();
    _entry = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _rel = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: widget.showEmotional ? 1 : 0,
    );
    _focus = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _move = AnimationController(vsync: this)..addListener(_onMove);
    widget.viewController?._state = this;
    _focusShown = widget.focusPersonId;
    if (widget.focusPersonId != null) _focus.value = 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.interactive && AppAnimations.shouldAnimate(context)) {
      _entry.forward();
    } else {
      _entry.value = 1;
    }
  }

  @override
  void didUpdateWidget(MotorGenogramDiagram old) {
    super.didUpdateWidget(old);
    if (old.viewController != widget.viewController) {
      if (old.viewController?._state == this) old.viewController?._state = null;
      widget.viewController?._state = this;
    }
    if (old.showEmotional != widget.showEmotional) {
      final d = AppAnimations.resolve(
          context, const Duration(milliseconds: 220));
      _rel.duration = d;
      if (d == Duration.zero) {
        _rel.value = widget.showEmotional ? 1 : 0;
      } else {
        widget.showEmotional ? _rel.forward() : _rel.reverse();
      }
    }
    if (old.focusPersonId != widget.focusPersonId) {
      if (widget.focusPersonId != null) _focusShown = widget.focusPersonId;
      final d = AppAnimations.resolve(
          context, const Duration(milliseconds: 360));
      _focus.duration = d;
      if (d == Duration.zero) {
        _focus.value = widget.focusPersonId == null ? 0 : 1;
      } else {
        widget.focusPersonId == null ? _focus.reverse() : _focus.forward();
      }
    }
  }

  @override
  void dispose() {
    if (widget.viewController?._state == this) {
      widget.viewController?._state = null;
    }
    _entry.dispose();
    _rel.dispose();
    _focus.dispose();
    _move.dispose();
    _tc?.dispose();
    super.dispose();
  }

  GenogramData get data => widget.data;

  _Built? _built;

  _Built _build() {
    final input = buildLayoutInput(
      people: data.people,
      relationships: data.relationships,
    );
    if (input == null) return const _Built.empty();
    final layout = buildGenogramStructure(
      people: input.people,
      edges: input.edges,
      focusId: input.focusId,
      twins: input.twins,
    );
    final diagram = positionGenogram(layout, colWidth: 116, rowHeight: 150);
    return _Built(layout, diagram, input.focusId);
  }

  // ── Enquadrar e zoom ────────────────────────────────────────────────────────

  Matrix4 _fitMatrix(Size vp, GDiagram d) {
    final pad = widget.fitPadding;
    final aw = math.max(1.0, vp.width - pad.horizontal);
    final ah = math.max(1.0, vp.height - pad.vertical);
    final s = math.min(2.5, math.min(aw / d.width, ah / math.max(d.height, 1)));
    final tx = pad.left + (aw - d.width * s) / 2;
    final ty = pad.top + (ah - d.height * s) / 2;
    return Matrix4.translationValues(tx, ty, 0)..scaleByDouble(s, s, 1.0, 1.0);
  }

  void _onMove() {
    final tween = _tween;
    final tc = _tc;
    if (tween == null || tc == null) return;
    tc.value = tween.transform(Curves.easeOutCubic.transform(_move.value));
  }

  void _animateTo(Matrix4 target, Duration duration) {
    final tc = _tc;
    if (tc == null || !mounted) return;
    _move.stop();
    final d = AppAnimations.resolve(context, duration);
    if (d == Duration.zero) {
      tc.value = target;
      return;
    }
    _tween = Matrix4Tween(begin: tc.value.clone(), end: target);
    _move.duration = d;
    _move.forward(from: 0);
  }

  void _fit() {
    final b = _built, vp = _viewport;
    if (b == null || b.diagram == null || vp == null) return;
    _moved = false;
    _animateTo(_fitMatrix(vp, b.diagram!), const Duration(milliseconds: 320));
  }

  void _zoomBy(double factor) {
    final tc = _tc, vp = _viewport;
    if (tc == null || vp == null) return;
    _moved = true;
    final cur = _scaleX(tc.value);
    final next = (cur * factor).clamp(_minScale, 2.5);
    final k = next / cur;
    final c = Offset(vp.width / 2, vp.height / 2);
    final m = tc.value.clone();
    final tx = m.getTranslation().x, ty = m.getTranslation().y;
    final target = Matrix4.translationValues(
        c.dx - (c.dx - tx) * k, c.dy - (c.dy - ty) * k, 0)
      ..scaleByDouble(next, next, 1.0, 1.0);
    _animateTo(target, const Duration(milliseconds: 320));
  }

  double _minScale = 0.4;

  /// Ao abrir: parte de 1,5x sobre o paciente e recua até caber.
  Matrix4 _startMatrix(Size vp, _Built b) {
    final fit = _fitMatrix(vp, b.diagram!);
    final focus = b.diagram!.byId(b.focusId);
    if (focus == null || !AppAnimations.shouldAnimate(context)) return fit;
    const s = 1.5;
    return Matrix4.translationValues(
        vp.width / 2 - focus.x * s, vp.height / 2 - focus.y * s, 0)
      ..scaleByDouble(s, s, 1.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final built = _built = _build();
    if (built.diagram == null) {
      return const Center(child: Text('Sem paciente identificado.'));
    }
    final diagram = built.diagram!;
    final layout = built.layout!;
    final byId = {for (final p in data.people) p.id: p};
    final fontFamily = DefaultTextStyle.of(context).style.fontFamily;
    final emotional = emotionalRelations(data.relationships);
    final onTapPerson = widget.onTapPerson;
    final palette = GenogramPalette.of(widget.themeT);

    Widget painterBox() => AnimatedBuilder(
          animation: Listenable.merge([_entry, _rel, _focus]),
          builder: (context, _) => CustomPaint(
            size: Size(diagram.width, diagram.height),
            painter: _MotorGenogramPainter(
              layout: layout,
              diagram: diagram,
              byId: byId,
              focusId: built.focusId,
              emotional: emotional,
              fontFamily: fontFamily,
              palette: palette,
              themeT: widget.themeT,
              entry: _entry.value,
              rel: _rel.value,
              focusAmount: _focus.value,
              focusPersonId: _focusShown,
            ),
          ),
        );

    if (!widget.interactive) {
      return AspectRatio(
        aspectRatio: diagram.width / math.max(diagram.height, 1),
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: diagram.width,
            height: math.max(diagram.height, 1),
            child: painterBox(),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final vp = constraints.biggest;
        if (_tc == null) {
          _tc = TransformationController(_startMatrix(vp, built));
          _viewport = vp;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _moved) return;
            _animateTo(_fitMatrix(vp, diagram),
                const Duration(milliseconds: 600));
          });
        } else if (_viewport != vp) {
          _viewport = vp;
          // Enquanto ninguém mexeu, o desenho acompanha o espaço (legenda,
          // folha, girar a tela).
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _moved) return;
            _animateTo(_fitMatrix(vp, diagram),
                const Duration(milliseconds: 320));
          });
        }
        _minScale = math.min(
          0.4,
          _scaleX(_fitMatrix(vp, diagram)),
        );

        final viewer = InteractiveViewer(
          transformationController: _tc,
          constrained: false,
          minScale: _minScale,
          maxScale: 2.5,
          boundaryMargin: const EdgeInsets.all(80),
          onInteractionStart: (_) {
            _moved = true;
            _move.stop();
          },
          child: onTapPerson == null
              ? painterBox()
              : GestureDetector(
                  behavior: HitTestBehavior.deferToChild,
                  onTapUp: (d) {
                    final scale = _scaleX(_tc!.value);
                    final id = _hitTest(diagram, d.localPosition, scale);
                    if (id != null) onTapPerson(id);
                  },
                  child: painterBox(),
                ),
        );

        // Fundo fica FORA do InteractiveViewer: não acompanha o zoom/arraste.
        return Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: palette.backdrop),
              ),
            ),
            Positioned.fill(child: viewer),
          ],
        );
      },
    );
  }

  /// Nó mais próximo do toque (dentro do raio do símbolo). `localPosition` está
  /// no espaço do diagrama porque o GestureDetector é filho do InteractiveViewer.
  static String? _hitTest(GDiagram diagram, Offset at, double scale) {
    // Com o desenho afastado o símbolo fica pequeno: o raio de toque cresce.
    final hitRadius = math.max(26.0, 24 / math.max(scale, 0.2));
    String? best;
    var bestD = hitRadius;
    for (final n in diagram.nodes) {
      final d = (Offset(n.x, n.y) - at).distance;
      if (d <= bestD) {
        bestD = d;
        best = n.id;
      }
    }
    return best;
  }
}

class _Built {
  _Built(this.layout, this.diagram, this.focusId);
  const _Built.empty()
      : layout = null,
        diagram = null,
        focusId = '';

  final GLayout? layout;
  final GDiagram? diagram;
  final String focusId;
}

// ── Linhas de relação sobre uma curva ──────────────────────────────────────────

/// Curva (polilinha) com comprimento acumulado, para andar por distância.
class _Poly {
  _Poly(List<Offset> pts) {
    this.pts = _resample(pts, 2);
    cum = [0];
    for (var i = 1; i < this.pts.length; i++) {
      cum.add(cum.last + (this.pts[i] - this.pts[i - 1]).distance);
    }
  }

  late final List<Offset> pts;
  late final List<double> cum;

  double get length => cum.last;

  static List<Offset> _resample(List<Offset> src, double step) {
    if (src.length < 2) return src;
    final acc = <double>[0];
    for (var i = 1; i < src.length; i++) {
      acc.add(acc.last + (src[i] - src[i - 1]).distance);
    }
    final total = acc.last;
    if (total < 1e-6) return [src.first, src.last];
    final n = math.max(2, (total / step).round());
    final out = <Offset>[];
    var j = 1;
    for (var k = 0; k <= n; k++) {
      final s = total * k / n;
      while (j < src.length - 1 && acc[j] < s) {
        j++;
      }
      final seg = acc[j] - acc[j - 1];
      final t = seg < 1e-9 ? 0.0 : ((s - acc[j - 1]) / seg).clamp(0.0, 1.0);
      out.add(Offset.lerp(src[j - 1], src[j], t)!);
    }
    return out;
  }

  /// Posição e normal à distância [s] do início.
  (Offset, Offset) at(double s) {
    s = s.clamp(0.0, length);
    var i = 1;
    while (i < pts.length - 1 && cum[i] < s) {
      i++;
    }
    final seg = cum[i] - cum[i - 1];
    final t = seg < 1e-9 ? 0.0 : (s - cum[i - 1]) / seg;
    final p = Offset.lerp(pts[i - 1], pts[i], t)!;
    final d = pts[i] - pts[i - 1];
    final m = d.distance;
    final n = m < 1e-9 ? const Offset(0, -1) : Offset(-d.dy / m, d.dx / m);
    return (p, n);
  }

  List<Offset> slice(double s0, double s1, {double offset = 0}) {
    final out = <Offset>[];
    final steps = math.max(1, ((s1 - s0) / 2).ceil());
    for (var k = 0; k <= steps; k++) {
      final (p, n) = at(s0 + (s1 - s0) * k / steps);
      out.add(p + n * offset);
    }
    return out;
  }
}

void _strokePoly(Canvas canvas, List<Offset> pts, Paint paint) {
  if (pts.length < 2) return;
  final path = Path()..moveTo(pts.first.dx, pts.first.dy);
  for (final p in pts.skip(1)) {
    path.lineTo(p.dx, p.dy);
  }
  canvas.drawPath(path, paint);
}

/// Desenha uma linha de relação emocional sobre [curve], com o mesmo traço
/// que a legenda usa (linha dupla, tracejada, ziguezague, traços).
void paintGenogramRelationLine(
  Canvas canvas,
  List<Offset> curve,
  GEmotion kind,
  GenogramPalette pal, {
  double width = 1.8,
}) {
  if (curve.length < 2) return;
  final poly = _Poly(curve);
  if (poly.length < 2) return;
  Paint stroke(Color c) => Paint()
    ..color = c
    ..strokeWidth = width
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void doubleLine(Color c) {
    _strokePoly(canvas, poly.slice(0, poly.length, offset: 2.4), stroke(c));
    _strokePoly(canvas, poly.slice(0, poly.length, offset: -2.4), stroke(c));
  }

  void zigzag(Color c) {
    const step = 9.0, amp = 4.0;
    final pts = <Offset>[poly.at(0).$1];
    var d = 0.0, s = 1.0;
    while (d < poly.length) {
      final next = math.min(d + step, poly.length);
      final (mid, n) = poly.at((d + next) / 2);
      pts.add(mid + n * (amp * s));
      pts.add(poly.at(next).$1);
      s = -s;
      d = next;
    }
    _strokePoly(canvas, pts, stroke(c));
  }

  switch (kind) {
    case GEmotion.close:
      doubleLine(pal.close);
    case GEmotion.closeAndConflict:
      doubleLine(pal.close);
      zigzag(pal.conflict);
    case GEmotion.conflict:
      zigzag(pal.conflict);
    case GEmotion.distant:
      const dash = 6.0, gap = 4.0;
      var d = 0.0;
      while (d < poly.length) {
        _strokePoly(canvas, poly.slice(d, math.min(d + dash, poly.length)),
            stroke(pal.distant));
        d += dash + gap;
      }
    case GEmotion.broken:
      final paint = stroke(pal.broken);
      final mid = poly.length / 2;
      _strokePoly(canvas, poly.slice(0, mid - 3), paint);
      _strokePoly(canvas, poly.slice(mid + 3, poly.length), paint);
      for (final off in [-3.0, 3.0]) {
        final (p, n) = poly.at(mid + off);
        canvas.drawLine(p + n * 5, p - n * 5, paint);
      }
  }
}

/// Amostra da linha de uma relação, na legenda e na folha da pessoa.
class GenogramLinePreview extends StatelessWidget {
  const GenogramLinePreview({
    super.key,
    required this.kind,
    required this.palette,
    this.width = 30,
    this.height = 12,
  });

  final GEmotion kind;
  final GenogramPalette palette;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(width, height),
        painter: _LinePreviewPainter(kind, palette),
      ),
    );
  }
}

class _LinePreviewPainter extends CustomPainter {
  _LinePreviewPainter(this.kind, this.palette);
  final GEmotion kind;
  final GenogramPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    paintGenogramRelationLine(
      canvas,
      [Offset(2, size.height / 2), Offset(size.width - 2, size.height / 2)],
      kind,
      palette,
      width: 1.6,
    );
  }

  @override
  bool shouldRepaint(_LinePreviewPainter old) =>
      old.kind != kind || old.palette != palette;
}

/// Símbolo de uma pessoa (quadrado, círculo ou losango), com a idade dentro, e
/// o X do falecimento atrás de uma plaquinha: a idade fica sempre legível.
class GenogramSymbolIcon extends StatelessWidget {
  const GenogramSymbolIcon({
    super.key,
    required this.person,
    required this.palette,
    this.size = 44,
    this.isPatient = false,
  });

  final GenogramPerson person;
  final GenogramPalette palette;
  final double size;
  final bool isPatient;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _SymbolIconPainter(
            person, palette, isPatient, style.fontFamily),
      ),
    );
  }
}

class _SymbolIconPainter extends CustomPainter {
  _SymbolIconPainter(this.person, this.pal, this.isPatient, this.fontFamily);
  final GenogramPerson person;
  final GenogramPalette pal;
  final bool isPatient;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width * 0.34;
    final g = person.gender;
    final fill = Paint()
      ..color = isPatient ? pal.patientFill : pal.fill
      ..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = isPatient ? pal.patientStroke : pal.stroke
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;
    void shape(Paint p) {
      if (g == GenogramGender.female) {
        canvas.drawCircle(c, r, p);
      } else if (g == GenogramGender.male) {
        canvas.drawRect(Rect.fromCenter(center: c, width: r * 2, height: r * 2), p);
      } else {
        canvas.drawPath(
            Path()
              ..moveTo(c.dx, c.dy - r * 1.15)
              ..lineTo(c.dx + r * 1.15, c.dy)
              ..lineTo(c.dx, c.dy + r * 1.15)
              ..lineTo(c.dx - r * 1.15, c.dy)
              ..close(),
            p);
      }
    }

    shape(fill);
    shape(stroke);
    final age = _genogramAge(person);
    if (person.isDeceased) {
      final x = Paint()
        ..color = pal.stroke
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke;
      canvas.drawLine(c + Offset(-r, -r), c + Offset(r, r), x);
      canvas.drawLine(c + Offset(r, -r), c + Offset(-r, r), x);
      if (age != null) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(center: c, width: r * 1.2, height: r * 0.9),
                const Radius.circular(4)),
            fill);
      }
    }
    if (age != null) {
      final tp = TextPainter(
        text: TextSpan(
            text: '$age',
            style: TextStyle(
                fontFamily: fontFamily,
                fontSize: size.width * 0.27,
                fontWeight: FontWeight.w700,
                color: pal.name)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_SymbolIconPainter old) =>
      old.person != person || old.pal != pal || old.isPatient != isPatient;
}

int? _genogramAge(GenogramPerson p) {
  if (p.birthYear == null) return null;
  // Falecido sem ano de morte: a idade de hoje seria enganosa.
  if (p.isDeceased && p.deathYear == null) return null;
  final end = p.deathYear ?? DateTime.now().year;
  final a = end - p.birthYear!;
  return a >= 0 && a < 130 ? a : null;
}

class _MotorGenogramPainter extends CustomPainter {
  _MotorGenogramPainter({
    required this.layout,
    required this.diagram,
    required this.byId,
    required this.focusId,
    required this.emotional,
    required this.palette,
    this.themeT = 0,
    this.fontFamily,
    this.entry = 1,
    this.rel = 1,
    this.focusAmount = 0,
    this.focusPersonId,
  }) {
    var g = 1 << 30;
    for (final n in diagram.nodes) {
      if (n.connected) g = math.min(g, n.generation);
    }
    _minGen = g == 1 << 30 ? 0 : g;
    if (focusPersonId != null && focusAmount > 0) {
      _lit = _litSet(focusPersonId!);
    }
  }

  final GLayout layout;
  final GDiagram diagram;
  final Map<String, GenogramPerson> byId;
  final String focusId;
  final List<GEmotionalRel> emotional;
  final GenogramPalette palette;
  final double themeT;
  final String? fontFamily;

  /// 0→1: progresso da entrada (linhas por geração, depois os símbolos).
  final double entry;

  /// 0→1: camada das relações emocionais.
  final double rel;

  /// 0→1: o resto do desenho esmaece enquanto a folha de uma pessoa está aberta.
  final double focusAmount;
  final String? focusPersonId;

  late final int _minGen;
  Set<String>? _lit;

  static const _pat = Color(0xFF1F7A8C);
  static const _mat = Color(0xFF8A5CB0);
  static const _tealDeep = Color(0xFF0A5F59);
  static const _red = Color(0xFFB03A3A);

  static const _r = 22.0;

  GPositioned? _p(String id) => diagram.byId(id);

  /// Quanto do trecho [startMs, startMs + durMs] da entrada já passou.
  double _seg(double startMs, double durMs) =>
      ((entry * _entryMs - startMs) / durMs).clamp(0.0, 1.0);

  int _gi(GPositioned n) => n.generation - _minGen;

  Set<String> _litSet(String id) {
    final s = {id};
    for (final c in layout.couples) {
      if (c.a == id || c.b == id) {
        s
          ..add(c.a)
          ..add(c.b);
      }
    }
    for (final g in layout.sibGroups) {
      if (g.members.contains(id)) s.addAll(g.parents);
      if (g.parents.contains(id)) s.addAll(g.members);
    }
    for (final e in emotional) {
      if (e.a == id || e.b == id) {
        s
          ..add(e.a)
          ..add(e.b);
      }
    }
    return s;
  }

  double get _dim => 1 - 0.68 * focusAmount;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Faixas de geração e de linhagem.
    final bandT = _seg(200, 400);
    if (bandT > 0) {
      canvas.saveLayer(rect, Paint()..color = Color.fromRGBO(0, 0, 0, bandT));
      _stripes(canvas, size);
      _bands(canvas);
      canvas.restore();
    }

    // Linhas da família: se desenham por geração.
    final dim = focusPersonId == null ? 1.0 : _dim;
    if (dim < 0.999) {
      canvas.saveLayer(rect, Paint()..color = Color.fromRGBO(0, 0, 0, dim));
    }
    _connectors(canvas);
    if (dim < 0.999) canvas.restore();

    // Camada das relações emocionais.
    if (rel > 0 && emotional.isNotEmpty) _emotionalLayer(canvas, rect);

    // Pessoas surgem em cascata (fade + escala 0,9→1).
    for (final n in diagram.nodes) {
      final fade = _seg(120.0 + 90 * _gi(n), 250);
      if (fade <= 0) continue;
      final t = Curves.easeOutCubic.transform(fade);
      final lit = focusPersonId == null || (_lit?.contains(n.id) ?? true);
      final alpha = fade * (lit ? 1.0 : _dim);
      final bounds = Rect.fromCircle(center: Offset(n.x, n.y), radius: 110);

      canvas.saveLayer(bounds, Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
      canvas.save();
      final s = 0.9 + 0.1 * t;
      canvas.translate(n.x, n.y);
      canvas.scale(s);
      canvas.translate(-n.x, -n.y);
      if (n.id == focusId) _focusHalo(canvas, n);
      _node(canvas, n);
      canvas.restore();
      canvas.restore();
    }

    // Pessoas que o motor não conseguiu ligar à família ficam numa fileira
    // solta: avisa o que ela significa.
    final loose = diagram.nodes.where((n) => !n.connected).toList();
    if (loose.isNotEmpty && diagram.nodes.any((n) => n.connected)) {
      final cx = loose.map((n) => n.x).reduce((a, b) => a + b) / loose.length;
      _text(canvas, 'Sem vínculo definido',
          Offset(cx, loose.first.y - _r - 30),
          size: 11, weight: FontWeight.w600, color: palette.role, center: true);
    }
  }

  /// Halo do paciente: segue a forma do símbolo (círculo no feminino, quadrado
  /// no masculino, losango nos demais). Parado: nada fica em loop.
  void _focusHalo(Canvas canvas, GPositioned n) {
    final c = Offset(n.x, n.y);
    const r = _r + 8;
    final paint = Paint()
      ..color = palette.patientStroke.withValues(alpha: 0.20)
      ..style = PaintingStyle.fill;

    final gender = byId[n.id]?.gender;
    if (gender == GenogramGender.female) {
      canvas.drawCircle(c, r, paint);
    } else if (gender == null ||
        gender == GenogramGender.unknown ||
        gender == GenogramGender.other) {
      _drawDiamond(canvas, c, r, paint);
    } else {
      canvas.drawRect(
        Rect.fromCenter(center: c, width: r * 2, height: r * 2),
        paint,
      );
    }
  }

  void _drawDiamond(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - r, c.dy)
      ..close();
    canvas.drawPath(path, paint);
  }

  // ── Camada emocional (overlay) ─────────────────────────────────────────────

  /// Retângulos que uma relação deve evitar: símbolos, nomes e linhas de casal.
  List<(Rect, double)> _obstacles() {
    final out = <(Rect, double)>[];
    for (final n in diagram.nodes) {
      out.add((Rect.fromCircle(center: Offset(n.x, n.y), radius: _r + 6), 3));
      out.add((
        Rect.fromLTWH(n.x - 34, n.y + _r + 2, 68, 34),
        3,
      ));
    }
    for (final c in layout.couples) {
      final a = _p(c.a), b = _p(c.b);
      if (a == null || b == null) continue;
      final left = a.x < b.x ? a : b;
      final right = a.x < b.x ? b : a;
      out.add((
        Rect.fromLTRB(left.x + _r, left.y - 6, right.x - _r, right.y + 6),
        1,
      ));
    }
    return out;
  }

  /// Curva da relação entre [a] e [b], desviada dos nomes e símbolos: testa
  /// alguns arcos (de cima, depois de baixo) e fica com o que menos cruza.
  List<Offset> _curve(GPositioned a, GPositioned b, List<(Rect, double)> obs) {
    final pa = Offset(a.x, a.y), pb = Offset(b.x, b.y);
    final d = pb - pa;
    final len = d.distance;
    if (len < 1) return [pa, pb];
    var n = Offset(-d.dy / len, d.dx / len);
    if (n.dy > 0 || (n.dy == 0 && n.dx > 0)) n = -n; // prefere o arco de cima
    final mid = (pa + pb) / 2;
    const fractions = [0.0, 0.14, -0.14, 0.26, -0.26, 0.38, -0.38, 0.5, -0.5];
    List<Offset>? best;
    var bestScore = double.infinity;
    for (final f in fractions) {
      final ctrl = mid + n * (f * len * 2);
      final pts = <Offset>[];
      for (var i = 0; i <= 40; i++) {
        final t = i / 40, u = 1 - t;
        pts.add(pa * (u * u) + ctrl * (2 * u * t) + pb * (t * t));
      }
      var score = 0.0;
      for (var i = 4; i <= 36; i++) {
        final p = pts[i];
        for (final (r, w) in obs) {
          if (!r.contains(p)) continue;
          // O próprio símbolo e o próprio nome do par não contam.
          final own = (r.center - pa).distance < 60 ||
              (r.center - pb).distance < 60;
          if (own && r.height <= 2 * (_r + 6) + 1 && r.width <= 2 * (_r + 6) + 1) {
            continue;
          }
          if (own && r.height == 34) {
            if (i < 12 || i > 28) continue;
          }
          score += w;
        }
      }
      score += f.abs() * 4; // desvio grande só quando compensa
      if (score < bestScore - 1e-9) {
        bestScore = score;
        best = pts;
      }
    }
    final pts = best!;
    // Encosta na borda dos símbolos.
    final start = pts.indexWhere((p) {
      final u = p - pa;
      return u.distance >= _edgeDistance(a.id, u / math.max(u.distance, 1e-6)) + 1.5;
    });
    var end = pts.lastIndexWhere((p) {
      final u = p - pb;
      return u.distance >= _edgeDistance(b.id, u / math.max(u.distance, 1e-6)) + 1.5;
    });
    if (start < 0 || end <= start) return [pa, pb];
    return pts.sublist(start, end + 1);
  }

  void _emotionalLayer(Canvas canvas, Rect rect) {
    final obs = _obstacles();
    for (final e in emotional) {
      final a = _p(e.a), b = _p(e.b);
      if (a == null || b == null) continue;
      final touches = focusPersonId == null ||
          focusPersonId == e.a ||
          focusPersonId == e.b;
      final alpha = rel * (touches ? 1.0 : 1 - 0.88 * focusAmount);
      if (alpha <= 0) continue;
      if (alpha < 0.999) {
        canvas.saveLayer(rect, Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
      }
      paintGenogramRelationLine(
        canvas,
        _curve(a, b, obs),
        e.kind,
        palette,
        width: 1.9,
      );
      if (alpha < 0.999) canvas.restore();
    }
  }

  /// Distância do centro até a borda do símbolo na direção `unit`.
  double _edgeDistance(String id, Offset unit) {
    final gender = byId[id]?.gender;
    if (gender == GenogramGender.female) return _r;
    if (gender == null ||
        gender == GenogramGender.unknown ||
        gender == GenogramGender.other) {
      // Losango: borda = r / (|cos| + |sin|) no espaço rotacionado 45°
      final ax = unit.dx.abs(), ay = unit.dy.abs();
      final denom = ax + ay;
      return denom < 1e-6 ? _r : _r / denom * math.sqrt2;
    }
    final m = math.max(unit.dx.abs(), unit.dy.abs());
    return m < 1e-6 ? _r : _r / m;
  }

  void _dashed(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dash = 6.0, gap = 4.0;
    final total = (b - a).distance;
    if (total < 1e-6) return;
    final unit = (b - a) / total;
    var d = 0.0;
    while (d < total) {
      canvas.drawLine(
          a + unit * d, a + unit * math.min(d + dash, total), paint);
      d += dash + gap;
    }
  }

  /// Faixas horizontais por geração, com o nome da geração.
  void _stripes(Canvas canvas, Size size) {
    final rows = <int, double>{};
    for (final n in diagram.nodes) {
      if (n.connected) rows[n.generation] = n.y;
    }
    final gens = rows.keys.toList()..sort();
    final h = diagram.rowHeight;
    for (var i = 0; i < gens.length; i++) {
      final y = rows[gens[i]]!;
      final top = y - h / 2;
      if (i.isEven) {
        canvas.drawRect(
            Rect.fromLTWH(0, top, size.width, h), Paint()..color = palette.stripe);
      }
      final label = genogramGenerationLabel(gens[i]);
      if (label != null) {
        _text(canvas, label.toUpperCase(), Offset(8, top + 6),
            size: 9,
            weight: FontWeight.w700,
            color: palette.stripeLabel,
            letterSpacing: 0.9,
            outline: false);
      }
    }
  }

  void _bands(Canvas canvas) {
    void band(GLineage lin, Color c) {
      final xs = diagram.nodes.where((n) => n.lineage == lin).toList();
      if (xs.isEmpty) return;
      final minX = xs.map((n) => n.x).reduce(math.min) - _r - 14;
      final maxX = xs.map((n) => n.x).reduce(math.max) + _r + 14;
      final minY = xs.map((n) => n.y).reduce(math.min) - _r - 24;
      final maxY = xs.map((n) => n.y).reduce(math.max) + _r + 28;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTRB(minX, minY, maxX, maxY), const Radius.circular(16)),
        Paint()..color = c.withValues(alpha: 0.08),
      );
    }

    band(GLineage.paternal, _pat);
    band(GLineage.maternal, _mat);
  }

  /// Linha que cresce de [a] até [b] (se desenha) na geração [gi].
  void _grow(Canvas canvas, Offset a, Offset b, Paint paint, int gi,
      {bool dashed = false}) {
    final t = Curves.easeOutCubic.transform(_seg(250.0 + 90 * gi, 450));
    if (t <= 0) return;
    final end = Offset.lerp(a, b, t)!;
    if (dashed) {
      _dashed(canvas, a, end, paint);
    } else {
      canvas.drawLine(a, end, paint);
    }
  }

  void _connectors(Canvas canvas) {
    final paint = Paint()
      ..color = palette.line
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;

    for (final c in layout.couples) {
      final a = _p(c.a), b = _p(c.b);
      if (a == null || b == null) continue;
      final left = a.x < b.x ? a : b;
      final right = a.x < b.x ? b : a;
      final gi = _gi(left);
      _grow(canvas, Offset(left.x + _r, left.y), Offset(right.x - _r, right.y),
          paint, gi);
      // Separação (1 barra) ou divórcio (2 barras) sobre a linha do casal.
      if (!c.current && _seg(250.0 + 90 * gi, 450) >= 1) {
        final mx = (left.x + right.x) / 2;
        final my = left.y;
        final dp = Paint()
          ..color = _red
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke;
        if (c.separated) {
          canvas.drawLine(Offset(mx - 4, my + 7), Offset(mx + 4, my - 7), dp);
        } else {
          for (final off in [-4.0, 4.0]) {
            canvas.drawLine(
                Offset(mx + off - 4, my + 7), Offset(mx + off + 4, my - 7), dp);
          }
        }
      }
    }

    for (final g in layout.sibGroups) {
      final parents = g.parents.map(_p).whereType<GPositioned>().toList();
      final kids = g.members.map(_p).whereType<GPositioned>().toList();
      if (parents.isEmpty || kids.isEmpty) continue;
      final gi = _gi(kids.first);
      final midX = sibGroupDropX(layout, diagram, g) ??
          parents.map((p) => p.x).reduce((a, b) => a + b) / parents.length;
      final parentY = parents.first.y;
      final childY = kids.first.y;
      final barY = (parentY + childY) / 2 + 20;
      _grow(canvas, Offset(midX, parentY), Offset(midX, barY), paint, gi);
      // A barra de irmãos cobre os filhos E o ponto de descida do casal, para
      // o traço nunca ficar solto quando o casal não fica exatamente em cima.
      final barLeft = math.min(midX, kids.map((k) => k.x).reduce(math.min));
      final barRight = math.max(midX, kids.map((k) => k.x).reduce(math.max));
      if (barRight > barLeft) {
        _grow(canvas, Offset(barLeft, barY), Offset(barRight, barY), paint, gi);
      }
      _descents(canvas, kids, barY, paint, gi);
    }
  }

  /// Desce da barra de irmãos até cada filho. Gêmeos convergem num único ponto
  /// (Λ); filhos adotivos descem tracejado.
  void _descents(
      Canvas canvas, List<GPositioned> kids, double barY, Paint paint, int gi) {
    final kidIds = {for (final k in kids) k.id};
    final twinOf = <String, Set<String>>{};
    for (final tg in layout.twinGroups) {
      final here = tg.where(kidIds.contains).toSet();
      if (here.length >= 2) {
        for (final id in here) {
          twinOf[id] = here;
        }
      }
    }
    final dashed = Paint()
      ..color = palette.line
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    void drop(double fromX, GPositioned k) {
      final a = Offset(fromX, barY);
      final b = Offset(k.x, k.y - _r);
      if (layout.adoptedChildren.contains(k.id)) {
        _grow(canvas, a, b, dashed, gi, dashed: true);
      } else {
        _grow(canvas, a, b, paint, gi);
      }
    }

    final done = <String>{};
    for (final k in kids) {
      final group = twinOf[k.id];
      if (group == null) {
        drop(k.x, k);
        continue;
      }
      if (done.contains(k.id)) continue;
      final members = kids.where((c) => group.contains(c.id)).toList();
      final apexX =
          members.map((c) => c.x).reduce((a, b) => a + b) / members.length;
      for (final m in members) {
        drop(apexX, m);
        done.add(m.id);
      }
    }
  }

  void _node(Canvas canvas, GPositioned n) {
    final c = Offset(n.x, n.y);
    final person = byId[n.id];
    final isIndex = n.id == focusId;
    final gender = person?.gender;
    final isFemale = gender == GenogramGender.female;
    final isDiamond = gender == null ||
        gender == GenogramGender.unknown ||
        gender == GenogramGender.other;
    final isPregnancyLoss = person?.pregnancyLossType != null;

    // ── Símbolo de perda gestacional: pequeno triângulo ──────────────────────
    if (isPregnancyLoss) {
      _drawPregnancyLoss(canvas, c, person!, isIndex);
      _drawLabel(canvas, n, c, person, isIndex);
      return;
    }

    final fillColor = isIndex ? palette.patientFill : palette.fill;
    final fill = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = isIndex ? palette.patientStroke : palette.stroke
      ..strokeWidth = isIndex ? 2.6 : 2.2
      ..style = PaintingStyle.stroke;

    // Cuidador(a) principal: halo âmbar atrás do símbolo.
    if (person?.isPrimaryCaregiver ?? false) {
      final haloPaint = Paint()
        ..color = palette.care.withValues(alpha: 0.18)
        ..style = PaintingStyle.fill;
      if (isFemale) {
        canvas.drawCircle(c, _r + 9, haloPaint);
      } else if (isDiamond) {
        _drawDiamond(canvas, c, _r + 9, haloPaint);
      } else {
        canvas.drawRect(
            Rect.fromCenter(
                center: c, width: (_r + 9) * 2, height: (_r + 9) * 2),
            haloPaint);
      }
    }

    // ── Símbolo principal ─────────────────────────────────────────────────────
    if (isFemale) {
      canvas.drawCircle(c, _r, fill);
      canvas.drawCircle(c, _r, stroke);
    } else if (isDiamond) {
      _drawDiamond(canvas, c, _r, fill);
      _drawDiamond(canvas, c, _r, stroke);
    } else {
      final rect = Rect.fromCenter(center: c, width: _r * 2, height: _r * 2);
      canvas.drawRect(rect, fill);
      canvas.drawRect(rect, stroke);
    }

    // ── Adoecimento: metade inferior preenchida ───────────────────────────────
    final illnessType = person?.illnessType;
    if (illnessType != null) {
      final illColor = switch (illnessType) {
        'mental' => const Color(0xFF7240C0), // roxo — transtorno mental
        'both' => const Color(0xFFBA7517), // âmbar — física e mental
        _ => const Color(0xFFE24B4A), // vermelho — doença física
      };
      final halfFill = Paint()
        ..color = illColor.withValues(alpha: 0.80)
        ..style = PaintingStyle.fill;
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(
          c.dx - _r - 2, c.dy, c.dx + _r + 2, c.dy + _r + 2));
      if (isFemale) {
        canvas.drawCircle(c, _r, halfFill);
      } else if (isDiamond) {
        _drawDiamond(canvas, c, _r, halfFill);
      } else {
        canvas.drawRect(
            Rect.fromCenter(center: c, width: _r * 2, height: _r * 2),
            halfFill);
      }
      canvas.restore();
    }

    // ── Anel de cuidador ──────────────────────────────────────────────────────
    if (person?.isPrimaryCaregiver ?? false) {
      final ringPaint = Paint()
        ..color = palette.care
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke;
      _ring(canvas, c, isFemale, isDiamond, ringPaint);
    } else if (person?.isPartialCaregiver ?? false) {
      final ringPaint = Paint()
        ..color = palette.care.withValues(alpha: 0.55)
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke;
      _ring(canvas, c, isFemale, isDiamond, ringPaint);
    }

    final age = person == null ? null : _genogramAge(person);

    // Falecimento: "X" sobre o símbolo, por trás de uma plaquinha: o X nunca
    // cobre a idade.
    if (person?.isDeceased ?? false) {
      final x = Paint()
        ..color = palette.stroke
        ..strokeWidth = 1.8
        ..style = PaintingStyle.stroke;
      canvas.drawLine(
          Offset(c.dx - _r, c.dy - _r), Offset(c.dx + _r, c.dy + _r), x);
      canvas.drawLine(
          Offset(c.dx + _r, c.dy - _r), Offset(c.dx - _r, c.dy + _r), x);
      if (age != null) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: c, width: 25, height: 19),
              const Radius.circular(5)),
          fill,
        );
      }
    }

    // Idade dentro do símbolo.
    if (age != null) {
      _text(canvas, '$age', c,
          size: 13,
          weight: FontWeight.w600,
          color: palette.name,
          center: true,
          outlineColor: fillColor);
    }

    _drawLabel(canvas, n, c, person, isIndex);
  }

  void _ring(Canvas canvas, Offset c, bool isFemale, bool isDiamond,
      Paint ringPaint) {
    if (isFemale) {
      canvas.drawCircle(c, _r + 6, ringPaint);
    } else if (isDiamond) {
      _drawDiamond(canvas, c, _r + 6, ringPaint);
    } else {
      canvas.drawRect(
          Rect.fromCenter(
              center: c, width: (_r + 6) * 2, height: (_r + 6) * 2),
          ringPaint);
    }
  }

  /// Símbolo pequeno de perda gestacional (triângulo) + rótulo.
  void _drawPregnancyLoss(
      Canvas canvas, Offset c, GenogramPerson person, bool isIndex) {
    final lossType = person.pregnancyLossType!;
    // Natimorto: triângulo preenchido; aborto espontâneo: apenas contorno;
    // interrupção: triângulo com X interno.
    final isFilled = lossType == 'stillbirth' || lossType == 'abortion';
    final rSmall = _r * 0.7;
    final path = Path()
      ..moveTo(c.dx, c.dy - rSmall)
      ..lineTo(c.dx + rSmall, c.dy + rSmall * 0.7)
      ..lineTo(c.dx - rSmall, c.dy + rSmall * 0.7)
      ..close();
    if (isFilled) {
      canvas.drawPath(
          path,
          Paint()
            ..color = palette.stroke
            ..style = PaintingStyle.fill);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = palette.stroke
          ..strokeWidth = 1.8
          ..style = PaintingStyle.stroke);
    // Interrupção voluntária: pequeno "X" dentro.
    if (lossType == 'abortion') {
      final x = Paint()
        ..color = palette.fill
        ..strokeWidth = 1.4
        ..style = PaintingStyle.stroke;
      final s = rSmall * 0.45;
      canvas.drawLine(Offset(c.dx - s, c.dy - s + rSmall * 0.2),
          Offset(c.dx + s, c.dy + s + rSmall * 0.2), x);
      canvas.drawLine(Offset(c.dx + s, c.dy - s + rSmall * 0.2),
          Offset(c.dx - s, c.dy + s + rSmall * 0.2), x);
    }
  }

  void _drawLabel(Canvas canvas, GPositioned n, Offset c,
      GenogramPerson? person, bool isIndex) {
    final name = person == null
        ? n.id
        : (person.nickname != null && person.nickname!.trim().isNotEmpty
            ? person.nickname!.trim()
            : person.fullName);
    final lightName = isIndex
        ? _tealDeep
        : n.lineage == GLineage.paternal
            ? _pat
            : n.lineage == GLineage.maternal
                ? _mat
                : palette.name;
    // No escuro todos os nomes ficam claros (a cor da linhagem não tem contraste).
    final nameColor = Color.lerp(lightName, palette.name, themeT) ?? lightName;
    _text(canvas, name, Offset(c.dx, c.dy + _r + 14),
        size: 12, weight: FontWeight.w700, color: nameColor, center: true);
    final role = person?.relationshipLabel;
    if (role != null && !isIndex) {
      _text(canvas, role, Offset(c.dx, c.dy + _r + 30),
          size: 10, weight: FontWeight.w400, color: palette.role, center: true);
    }
  }

  void _text(Canvas canvas, String text, Offset at,
      {required double size,
      required FontWeight weight,
      required Color color,
      bool center = false,
      double letterSpacing = 0,
      bool outline = true,
      Color? outlineColor}) {
    TextPainter build(TextStyle style) => TextPainter(
          text: TextSpan(text: text, style: style),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: letterSpacing > 0 ? 220 : 104);

    final tp = build(TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      fontWeight: weight,
      letterSpacing: letterSpacing,
      color: color,
    ));
    final dx = center ? at.dx - tp.width / 2 : at.dx;
    final dy = center && size >= 13 ? at.dy - tp.height / 2 : at.dy;

    // Contorno na cor do fundo: as linhas de parentesco passam por trás do
    // nome sem cortá-lo (mesma técnica de rótulo sobre mapa).
    if (outline) {
      final o = build(TextStyle(
        fontFamily: fontFamily,
        fontSize: size,
        fontWeight: weight,
        letterSpacing: letterSpacing,
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..strokeJoin = StrokeJoin.round
          ..color = outlineColor ?? palette.outline,
      ));
      o.paint(canvas, Offset(dx, dy));
    }

    tp.paint(canvas, Offset(dx, dy));
  }

  @override
  bool shouldRepaint(_MotorGenogramPainter old) => true;
}
