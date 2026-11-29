// H4/H5: menu inferior da psicóloga — o widget isolado (medidas, selo, leitor
// de tela, a troca "respiro com ondas", toque no meio e reduzir movimento).
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/theme/app_colors.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/shared/widgets/psychologist_mobile/app_bottom_menu.dart';

const _phone = Size(412, 600);
const _content = Color(0xFFFF0000);
final _bar = find.byType(AppBottomMenu);
final _badge = find.byKey(const ValueKey('app-bottom-menu-badge'));
final _shot = GlobalKey();

class _Harness extends StatefulWidget {
  const _Harness({
    this.badge = 0,
    this.onSelected,
    this.onScreenTap,
    this.below = 0,
  });

  final int badge;
  final ValueChanged<int>? onSelected;
  final VoidCallback? onScreenTap;

  /// Faixa de tela abaixo do menu, para ver se algo é pintado ali.
  final double below;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    // Como a casca: a tela em cima e o menu depois dela.
    final column = Column(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onScreenTap,
            child: const ColoredBox(color: _content, child: SizedBox.expand()),
          ),
        ),
        AppBottomMenu(
          selected: _selected,
          onSelected: (i) {
            widget.onSelected?.call(i);
            setState(() => _selected = i);
          },
          items: [
            const AppBottomMenuItem(
              label: 'Início',
              constellation: AppConstellation.home,
            ),
            AppBottomMenuItem(
              label: 'Convites',
              constellation: AppConstellation.mail,
              badge: widget.badge,
              semanticsLabel: 'Convites, ${widget.badge} pendentes',
            ),
          ],
        ),
      ],
    );
    // O fundo é pintado antes do menu: o que passar dele aparece por cima.
    return ColoredBox(
      color: _content,
      child: Padding(
        padding: EdgeInsets.only(bottom: widget.below),
        child: column,
      ),
    );
  }
}

Widget _app({
  int badge = 0,
  ValueChanged<int>? onSelected,
  bool reduceMotion = false,
  double textScale = 1,
  bool dark = false,
  double safeBottom = 0,
  VoidCallback? onScreenTap,
  double below = 0,
}) =>
    RepaintBoundary(
      key: _shot,
      child: MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduceMotion,
            textScaler: TextScaler.linear(textScale),
            padding: EdgeInsets.only(bottom: safeBottom),
          ),
          child: child!,
        ),
        home: Material(
          child: _Harness(
            badge: badge,
            onSelected: onSelected,
            onScreenTap: onScreenTap,
            below: below,
          ),
        ),
      ),
    );

Future<void> _pump(
  WidgetTester tester, {
  int badge = 0,
  ValueChanged<int>? onSelected,
  Size size = _phone,
  bool reduceMotion = false,
  double textScale = 1,
  bool dark = false,
  double safeBottom = 0,
  VoidCallback? onScreenTap,
  double below = 0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(_app(
    badge: badge,
    onSelected: onSelected,
    reduceMotion: reduceMotion,
    textScale: textScale,
    dark: dark,
    safeBottom: safeBottom,
    onScreenTap: onScreenTap,
    below: below,
  ));
  await tester.pump(const Duration(milliseconds: 300));
}

Finder _label(String text) =>
    find.descendant(of: _bar, matching: find.text(text));
FontWeight? _weight(WidgetTester tester, String text) =>
    tester.widget<Text>(_label(text)).style?.fontWeight;

/// Pixels (RGBA) de uma faixa da tela inteira: [height] linhas a partir de
/// [top].
Future<Uint8List> _band(WidgetTester tester, int top, int height) async {
  final boundary =
      _shot.currentContext!.findRenderObject() as RenderRepaintBoundary;
  late Uint8List pixels;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final row = image.width * 4;
    pixels =
        Uint8List.fromList(data!.buffer.asUint8List(top * row, height * row));
    image.dispose();
  });
  return pixels;
}

/// Até quantos pixels acima do menu a faixa de 60 linhas mudou.
int _reachedAbove(Uint8List rest, Uint8List now) {
  final row = rest.length ~/ 60;
  for (var i = 0; i < rest.length; i++) {
    if (rest[i] != now[i]) return 60 - i ~/ row;
  }
  return 0;
}

/// O que o menu desenha num quadro.
typedef _Frame = ({
  List<double> scales,
  List<Color> icons,
  List<({Offset center, double radius})> rings,
  List<Offset> halos,
  List<PaintingStyle> paths,
});

_Frame _frame(WidgetTester tester) {
  final paint = find.descendant(
      of: _bar,
      matching:
          find.byWidgetPredicate((w) => w is CustomPaint && w.painter != null));
  final canvas = TestRecordingCanvas();
  tester
      .widget<CustomPaint>(paint)
      .painter!
      .paint(canvas, tester.getSize(paint));
  final _Frame frame = (scales: [], icons: [], rings: [], halos: [], paths: []);
  for (final recorded in canvas.invocations) {
    final call = recorded.invocation;
    final args = call.positionalArguments;
    switch (call.memberName) {
      case #scale:
        frame.scales.add(args[0] as double);
      case #drawPath:
        final paint = args[1] as Paint;
        frame.paths.add(paint.style);
        frame.icons.add(paint.color);
      case #drawCircle:
        final center = args[0] as Offset;
        final paint = args[2] as Paint;
        if (paint.shader != null) {
          frame.halos.add(center);
        } else if (paint.style == PaintingStyle.stroke) {
          frame.rings.add((center: center, radius: args[1] as double));
        }
    }
  }
  return frame;
}

/// Os tons sem as casas que a interpolação deixa sobrando.
List<int> _argb(List<Color> colors) => [for (final c in colors) c.toARGB32()];

/// Tons do ícone aceso e apagado no tema claro.
final _lit = AppColors.blue.toARGB32();
const _unlit = 0xFF5E6C8A;

/// Meio da constelação do destino [i] (dois destinos).
Offset _center(int i) => Offset(_phone.width * (i * 2 + 1) / 4, 20);

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(_label(label));
  await tester.pump();
}

/// Avança quadro a quadro, guardando o que foi desenhado.
Future<void> _run(WidgetTester tester, List<_Frame> frames, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
    frames.add(_frame(tester));
  }
}

/// Maior mudança de tamanho e de tom de um ícone entre quadros seguidos.
({double size, double tone}) _biggestStep(List<_Frame> frames) {
  var size = 0.0;
  var tone = 0.0;
  for (var f = 1; f < frames.length; f++) {
    for (var i = 0; i < frames[f].scales.length; i++) {
      size =
          math.max(size, (frames[f].scales[i] - frames[f - 1].scales[i]).abs());
      final a = frames[f - 1].icons[i];
      final b = frames[f].icons[i];
      tone = [tone, (a.r - b.r).abs(), (a.g - b.g).abs(), (a.b - b.b).abs()]
          .reduce(math.max);
    }
  }
  return (size: size, tone: tone);
}

void main() {
  testWidgets('56 px mais a área segura; alvos de meia tela', (tester) async {
    await _pump(tester);
    expect(tester.getSize(_bar), Size(_phone.width, 56));
    for (final label in ['Início', 'Convites']) {
      final target =
          find.ancestor(of: _label(label), matching: find.byType(InkWell));
      expect(tester.getSize(target), Size(_phone.width / 2, 56));
      expect(tester.widget<Text>(_label(label)).style?.fontSize, 12);
    }
    await _pump(tester, safeBottom: 24);
    expect(tester.getSize(_bar).height, 80);
    expect(tester.getRect(_label('Início')).bottom, _phone.height - 24 - 5);
  });

  testWidgets('cores da paleta clara: ativo azul em negrito', (tester) async {
    await _pump(tester);
    Color? color(String text) => tester.widget<Text>(_label(text)).style?.color;
    expect(color('Início'), const Color(0xFF326DD1));
    expect(_weight(tester, 'Início'), FontWeight.w700);
    expect(color('Convites'), const Color(0xFF5E6C8A));
    expect(_weight(tester, 'Convites'), FontWeight.w600);
  });

  testWidgets('selo: some com zero, mostra o número e para em 9+',
      (tester) async {
    await _pump(tester);
    expect(_badge, findsNothing);
    for (final (count, text) in const [(1, '1'), (9, '9'), (12, '9+')]) {
      await _pump(tester, badge: count);
      expect(find.descendant(of: _badge, matching: find.text(text)),
          findsOneWidget);
      // Entre o meio do destino e a borda dele, acima do rótulo.
      final badge = tester.getRect(_badge);
      expect(badge.left, closeTo(_phone.width * .75 + 9, .01));
      expect(badge.bottom, lessThan(tester.getRect(_label('Convites')).top));
    }
  });

  testWidgets('toque avisa o destino', (tester) async {
    final taps = <int>[];
    await _pump(tester, onSelected: taps.add);
    await tester.tap(_label('Convites'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tapAt(tester.getRect(_bar).topLeft + const Offset(4, 4));
    await tester.pump(const Duration(seconds: 1));
    expect(taps, [1, 0]);
  });

  testWidgets('leitor de tela: botão, selecionado, frase e dica',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final taps = <int>[];
    await _pump(tester, badge: 3, onSelected: taps.add);
    final home = find.bySemanticsLabel('Início');
    final invitations = find.bySemanticsLabel('Convites, 3 pendentes');
    expect(
        tester.getSemantics(home),
        isSemantics(
            label: 'Início',
            isButton: true,
            hasSelectedState: true,
            isSelected: true,
            hasTapAction: true));
    expect(tester.getSemantics(invitations),
        isSemantics(isButton: true, isSelected: false, hasTapAction: true));
    // O selo não é lido à parte.
    expect(find.bySemanticsLabel('3'), findsNothing);
    tester.semantics.tap(find.semantics.byLabel('Convites, 3 pendentes'));
    await tester.pump(const Duration(seconds: 1));
    expect(taps, [1]);
    semantics.dispose();

    await tester.longPress(_label('Convites'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Convites'), findsNWidgets(2));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('o toque responde na hora: rótulo e destino já trocados',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final taps = <int>[];
    await _pump(tester, onSelected: taps.add);
    await _tap(tester, 'Convites');
    expect(taps, [1]);
    expect(tester.hasRunningAnimations, isTrue);
    expect(_weight(tester, 'Convites'), FontWeight.w700);
    expect(_weight(tester, 'Início'), FontWeight.w600);
    expect(tester.widget<Text>(_label('Convites')).style?.color,
        const Color(0xFF326DD1));
    expect(tester.getSemantics(find.bySemanticsLabel('Convites, 0 pendentes')),
        isSemantics(isSelected: true));
    await tester.pumpAndSettle();
    semantics.dispose();
  });

  testWidgets('respiro: o ícone novo cresce 12% e volta; o antigo só apaga',
      (tester) async {
    await _pump(tester);
    expect(_frame(tester).scales, [1, 1]);
    await _tap(tester, 'Convites');
    await tester.pump(const Duration(milliseconds: 285));
    final peak = _frame(tester);
    expect(peak.scales[0], 1);
    expect(peak.scales[1], closeTo(1.12, .0005));
    // Aceso o novo (azul do app), apagado o antigo.
    expect(_argb(peak.icons), [_unlit, _lit]);
    expect(peak.halos, [_center(1)]);

    final frames = <_Frame>[peak];
    await _run(tester, frames, 700);
    for (final frame in frames) {
      expect(frame.scales[0], 1);
      expect(frame.scales[1], inInclusiveRange(1, 1.12001));
    }
    expect(frames.last.scales, [1, 1]);
    expect(_biggestStep(frames).size, lessThan(.02));
  });

  testWidgets('dura 950 ms e não repete', (tester) async {
    await _pump(tester);
    expect(tester.hasRunningAnimations, isFalse);
    await _tap(tester, 'Convites');
    // O realce do toque some antes; o que continua é a respiração.
    await tester.pump(const Duration(milliseconds: 930));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_frame(tester).scales, [1, 1]);
  });

  testWidgets('anéis: dois ao expirar, em volta do novo, e somem no fim',
      (tester) async {
    await _pump(tester);
    expect(_frame(tester).rings, isEmpty);
    await _tap(tester, 'Convites');
    // Ainda inspirando.
    await tester.pump(const Duration(milliseconds: 250));
    expect(_frame(tester).rings, isEmpty);
    await tester.pump(const Duration(milliseconds: 225));
    final middle = _frame(tester).rings;
    expect(middle.map((r) => r.center), [_center(1), _center(1)]);
    // O primeiro saiu antes: é o maior.
    expect(middle[0].radius, greaterThan(middle[1].radius));
    expect(middle[1].radius, greaterThan(15));
    await tester.pumpAndSettle();
    final end = _frame(tester);
    expect(end.rings, isEmpty);
    expect(end.halos, isEmpty);
  });

  testWidgets('sem estrela cadente: só as constelações em traço',
      (tester) async {
    await _pump(tester);
    await _tap(tester, 'Convites');
    final frames = <_Frame>[_frame(tester)];
    await _run(tester, frames, 960);
    for (final frame in frames) {
      expect(frame.paths, [PaintingStyle.stroke, PaintingStyle.stroke]);
    }
  });

  testWidgets('anéis passam até 20 px da borda de cima, nunca abaixo',
      (tester) async {
    // Sem área segura, o anel maior desceria além da barra.
    await _pump(tester, below: 40);
    final bar = tester.getRect(_bar);
    final top = bar.top.toInt();
    final bottom = bar.bottom.toInt();
    final above = await _band(tester, top - 60, 60);
    final below = await _band(tester, bottom, 40);
    await _tap(tester, 'Convites');
    var reach = 0;
    for (var t = 32; t < 992; t += 32) {
      await tester.pump(const Duration(milliseconds: 32));
      final now = await _band(tester, top - 60, 60);
      reach = math.max(reach, _reachedAbove(above, now));
      expect(await _band(tester, bottom, 40), below, reason: 'aos $t ms');
    }
    expect(reach, inInclusiveRange(16, 20));
    // Parado, nada sobra em cima da tela.
    expect(await _band(tester, top - 60, 60), above);
  });

  testWidgets('o que está acima do menu continua recebendo o toque',
      (tester) async {
    var screenTaps = 0;
    final taps = <int>[];
    await _pump(tester, onScreenTap: () => screenTaps++, onSelected: taps.add);
    await _tap(tester, 'Convites');
    await tester.pump(const Duration(milliseconds: 475));
    // Bem em cima dos anéis, acima da barra.
    final ring = _frame(tester).rings.first;
    expect(ring.center.dy - ring.radius, lessThan(-6));
    await tester.tapAt(Offset(ring.center.dx, tester.getRect(_bar).top - 6));
    await tester.pump(const Duration(seconds: 1));
    expect(screenTaps, 1);
    expect(taps, [1]);
  });

  testWidgets('a troca repinta só a camada dos ícones e da luz',
      (tester) async {
    await _pump(tester);
    final layers = tester
        .renderObjectList<RenderRepaintBoundary>(
            find.descendant(of: _bar, matching: find.byType(RepaintBoundary)))
        .toList();
    expect(layers, hasLength(2));
    final bar = layers.first;
    final light = layers.last;
    // A camada sobe 20 px além da barra e acaba onde ela acaba.
    expect(light.size, Size(bar.size.width, bar.size.height + 20));
    await _tap(tester, 'Convites');
    // Passado o realce do toque, só a camada de cima se move.
    await tester.pump(const Duration(milliseconds: 400));
    bar.debugResetMetrics();
    light.debugResetMetrics();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(bar.debugSymmetricPaintCount + bar.debugAsymmetricPaintCount, 0);
    expect(light.debugAsymmetricPaintCount, 20);
    await tester.pumpAndSettle();
  });

  testWidgets('toque no meio: o ícone não salta de tamanho nem de tom',
      (tester) async {
    await _pump(tester);
    await _tap(tester, 'Convites');
    await tester.pump(const Duration(milliseconds: 285));
    final frames = <_Frame>[_frame(tester)];
    expect(frames.single.scales[1], closeTo(1.12, .0005));

    await _tap(tester, 'Início');
    frames.add(_frame(tester));
    // No instante do toque o desenho é o mesmo de antes dele.
    expect(frames.last.scales, frames.first.scales);
    expect(_argb(frames.last.icons), _argb(frames.first.icons));
    expect(frames.last.halos, [_center(1)]);
    expect(_weight(tester, 'Início'), FontWeight.w700);

    await _run(tester, frames, 960);
    final step = _biggestStep(frames);
    expect(step.size, lessThan(.02));
    expect(step.tone, lessThan(.08));
    // A luz interrompida some; a nova respira no destino tocado.
    expect(frames[8].halos, containsAll([_center(0), _center(1)]));
    expect(frames[22].halos, [_center(0)]);
    expect(frames.last.scales, [1, 1]);
    expect(frames.last.halos, isEmpty);
    expect(frames.last.rings, isEmpty);
    expect(_argb(frames.last.icons), [_lit, _unlit]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('toques seguidos continuam sem salto', (tester) async {
    await _pump(tester);
    final frames = <_Frame>[_frame(tester)];
    for (final (label, ms) in const [
      ('Convites', 90),
      ('Início', 60),
      ('Convites', 400),
      ('Início', 40),
      ('Convites', 960),
    ]) {
      await _tap(tester, label);
      frames.add(_frame(tester));
      await _run(tester, frames, ms);
    }
    final step = _biggestStep(frames);
    expect(step.size, lessThan(.02));
    // Do repouso ao primeiro toque o tom ainda não mudou.
    expect(step.tone, lessThan(.08));
    expect(frames.last.scales, [1, 1]);
    expect(frames.last.halos, isEmpty);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('reduzir movimento: troca direta, sem animação', (tester) async {
    await _pump(tester, reduceMotion: true);
    await _tap(tester, 'Convites');
    expect(_weight(tester, 'Convites'), FontWeight.w700);
    expect(_weight(tester, 'Início'), FontWeight.w600);
    final frame = _frame(tester);
    expect(frame.scales, [1, 1]);
    expect(_argb(frame.icons), [_unlit, _lit]);
    expect(frame.halos, isEmpty);
    await tester.pump(const Duration(milliseconds: 475));
    expect(_frame(tester).rings, isEmpty);
    // Sobra só o realce do toque; o menu não tem quadro para desenhar.
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('reduzir movimento ligado no meio: vai ao fim', (tester) async {
    await _pump(tester);
    await _tap(tester, 'Convites');
    await tester.pump(const Duration(milliseconds: 475));
    expect(_frame(tester).rings, hasLength(2));
    final state = tester.state(_bar);
    // O mesmo menu, agora com a preferência ligada.
    await tester.pumpWidget(_app(reduceMotion: true));
    await tester.pump();
    expect(tester.state(_bar), same(state));
    final frame = _frame(tester);
    expect(frame.scales, [1, 1]);
    expect(frame.rings, isEmpty);
    expect(frame.halos, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('letra grande: cresce até 1,3 sem encostar no ícone',
      (tester) async {
    final heights = <double>[];
    for (final scale in [1.3, 2.0]) {
      await _pump(tester,
          size: const Size(360, 640), textScale: scale, badge: 12);
      final bar = tester.getRect(_bar);
      heights.add(bar.height);
      // A maior constelação termina a ~33 px do topo.
      expect(tester.getRect(_label('Início')).top - bar.top,
          greaterThanOrEqualTo(35));
      expect(tester.takeException(), isNull);
    }
    expect(heights.first, closeTo(60.5, .01));
    expect(heights.last, heights.first);
  });

  testWidgets('tema escuro: superfície do tema e rótulo ativo legível',
      (tester) async {
    await _pump(tester, dark: true);
    expect(tester.widget<Text>(_label('Início')).style?.color,
        const Color(0xFF60A5FA));
    expect(tester.widget<Text>(_label('Convites')).style?.color,
        AppTheme.dark.colorScheme.onSurfaceVariant);
    expect(tester.takeException(), isNull);
  });
}
