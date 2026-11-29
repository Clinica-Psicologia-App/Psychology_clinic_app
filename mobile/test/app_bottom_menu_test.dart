// H4: menu inferior da psicóloga — o widget isolado (medidas, selo, leitor de
// tela, troca animada, reduzir movimento e o desenho por cima da tela).
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/shared/widgets/psychologist_mobile/app_bottom_menu.dart';

const _phone = Size(412, 600);
const _content = Color(0xFFFF0000);
final _bar = find.byType(AppBottomMenu);
final _badge = find.byKey(const ValueKey('app-bottom-menu-badge'));
final _shot = GlobalKey();

class _Harness extends StatefulWidget {
  const _Harness({this.badge = 0, this.onSelected});

  final int badge;
  final ValueChanged<int>? onSelected;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    // Como a casca: a tela em cima e o menu depois dela.
    return Column(
      children: [
        const Expanded(
            child: ColoredBox(color: _content, child: SizedBox.expand())),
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
  }
}

Widget _app({
  int badge = 0,
  ValueChanged<int>? onSelected,
  bool reduceMotion = false,
  double textScale = 1,
  bool dark = false,
  double safeBottom = 0,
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
        home: Material(child: _Harness(badge: badge, onSelected: onSelected)),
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
  ));
  await tester.pump(const Duration(milliseconds: 300));
}

Finder _label(String text) =>
    find.descendant(of: _bar, matching: find.text(text));
FontWeight? _weight(WidgetTester tester, String text) =>
    tester.widget<Text>(_label(text)).style?.fontWeight;

/// Pixels (RGBA) da faixa de 60 px logo acima do menu.
Future<Uint8List> _above(WidgetTester tester) async {
  final top = tester.getRect(_bar).top.floor();
  final boundary =
      _shot.currentContext!.findRenderObject() as RenderRepaintBoundary;
  late Uint8List pixels;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final row = image.width * 4;
    pixels = Uint8List.fromList(
        data!.buffer.asUint8List((top - 60) * row, 60 * row));
    image.dispose();
  });
  return pixels;
}

int _changed(Uint8List a, Uint8List b) {
  var n = 0;
  for (var i = 0; i < a.length; i += 4) {
    if ((a[i] - b[i]).abs() > 24 ||
        (a[i + 1] - b[i + 1]).abs() > 24 ||
        (a[i + 2] - b[i + 2]).abs() > 24) {
      n++;
    }
  }
  return n;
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

  testWidgets('troca de 500 ms: o antigo apaga e o novo acende no pouso',
      (tester) async {
    await _pump(tester);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.tap(_label('Convites'));
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(milliseconds: 200));
    expect(_weight(tester, 'Início'), FontWeight.w600);
    expect(_weight(tester, 'Convites'), FontWeight.w600);
    await tester.pump(const Duration(milliseconds: 220));
    expect(_weight(tester, 'Convites'), FontWeight.w700);
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);

    // Dura 500 ms (o toque no meio recomeça do destino anterior).
    await tester.tap(_label('Início'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(_label('Convites'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 480));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(_weight(tester, 'Convites'), FontWeight.w700);
    expect(_weight(tester, 'Início'), FontWeight.w600);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a estrela passa por cima da tela, acima do menu',
      (tester) async {
    await _pump(tester);
    final rest = await _above(tester);
    await tester.tap(_label('Convites'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(_changed(rest, await _above(tester)), greaterThan(120));
    await tester.pumpAndSettle();
    // Parado, nada sobra em cima da tela.
    expect(_changed(rest, await _above(tester)), 0);
  });

  testWidgets('reduzir movimento: troca direta, sem animação', (tester) async {
    await _pump(tester, reduceMotion: true);
    final rest = await _above(tester);
    await tester.tap(_label('Convites'));
    await tester.pump();
    expect(_weight(tester, 'Convites'), FontWeight.w700);
    expect(_weight(tester, 'Início'), FontWeight.w600);
    await tester.pump(const Duration(milliseconds: 250));
    expect(_changed(rest, await _above(tester)), 0);
    // Sobra só o realce do toque; o menu não tem quadro para desenhar.
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('reduzir movimento ligado no meio: vai ao fim', (tester) async {
    await _pump(tester);
    await tester.tap(_label('Convites'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(_weight(tester, 'Convites'), FontWeight.w600);
    final state = tester.state(_bar);
    // O mesmo menu, agora com a preferência ligada.
    await tester.pumpWidget(_app(reduceMotion: true));
    await tester.pump();
    expect(tester.state(_bar), same(state));
    expect(_weight(tester, 'Convites'), FontWeight.w700);
    expect(_weight(tester, 'Início'), FontWeight.w600);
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
