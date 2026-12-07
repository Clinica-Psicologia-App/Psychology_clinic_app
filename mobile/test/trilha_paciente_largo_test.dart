// T4 item 16 · Trilha da paciente — só >= 1024 muda. Em 412 a árvore da trilha
// fica idêntica à linha de base (test/fixtures/trilha_paciente_412_arvore.txt.gz).
// Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/patient_journey/domain/journey_step.dart';
import 'package:terapia_esquema/features/patient_journey/domain/journey_step_availability.dart';
import 'package:terapia_esquema/features/patient_journey/domain/journey_step_id.dart';
import 'package:terapia_esquema/features/patient_journey/presentation/widgets/journey_trail.dart';

const _baseline = 'test/fixtures/trilha_paciente_412_arvore.txt.gz';

/// O catálogo real (sem progresso) e uma variação com avanço, nó de apoio
/// indicado pela psicóloga e título comprido.
List<JourneyStep> _catalogo() => buildPatientJourneySteps(null);

List<JourneyStep> _variada() => [
      for (final s in buildPatientJourneySteps(null))
        if (s.id == JourneyStepId.initialAssessment)
          JourneyStep(
            id: s.id,
            title: 'Conhecendo você com um título bem comprido para quebrar',
            subtitle: s.subtitle,
            icon: s.icon,
            availability: JourneyStepAvailability.inProgress,
            phase: s.phase,
            order: s.order,
            progressFraction: 0.6,
          )
        else if (s.isSupportNode && s.id == JourneyStepId.library)
          JourneyStep(
            id: s.id,
            title: s.title,
            subtitle: s.subtitle,
            icon: s.icon,
            availability: JourneyStepAvailability.available,
            phase: s.phase,
            order: s.order,
            parentStepId: s.parentStepId,
            recommendedByTherapistName: 'Dra. Helena',
            progressFraction: 0.25,
          )
        else
          s,
    ];

/// Só o aviso conhecido e anterior a esta tarefa ("ListTile dentro de
/// DecoratedBox", casado pela mensagem) é tolerado; qualquer outro erro do
/// framework (RenderFlex overflow etc.) faz o teste falhar.
void Function(FlutterErrorDetails)? _onErrorOriginal;

List<FlutterErrorDetails> capturaErros() {
  final erros = <FlutterErrorDetails>[];
  _onErrorOriginal = FlutterError.onError;
  FlutterError.onError = erros.add;
  addTearDown(() => FlutterError.onError = _onErrorOriginal);
  return erros;
}

void verificaErros(List<FlutterErrorDetails> erros) {
  // Volta o tratador do framework: erros posteriores falham o teste normal.
  FlutterError.onError = _onErrorOriginal;
  for (final e in erros) {
    expect(e.exceptionAsString(),
        contains('ListTile background color or ink splashes may be invisible'),
        reason: 'erro inesperado no render: ${e.exceptionAsString()}');
  }
  erros.clear();
}

String _arvore(WidgetTester t) {
  final b = StringBuffer();
  void visita(Element e, int nivel) {
    final w = e.widget;
    final texto = w is Text ? ' "${w.data ?? w.textSpan?.toPlainText()}"' : '';
    b.writeln('${'  ' * nivel}${w.runtimeType}$texto');
    e.visitChildren((c) => visita(c, nivel + 1));
  }

  visita(t.element(find.byType(JourneyTrail)), 0);
  return b.toString();
}

Future<List<JourneyStep>> _abre(WidgetTester t, Size size,
    {List<JourneyStep>? steps,
    void Function(JourneyStep)? onTap,
    double? area}) async {
  final erros = capturaErros();
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final lista = steps ?? _catalogo();
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: area,
          child: JourneyTrail(steps: lista, onStepTap: onTap ?? (_) {}),
        ),
      ),
    ),
  ));
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
  verificaErros(erros);
  return lista;
}

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  testWidgets('412: árvore da trilha idêntica à linha de base', (t) async {
    final b = StringBuffer();
    for (final (nome, lista) in [
      ('catálogo', _catalogo()),
      ('variada', _variada())
    ]) {
      b.writeln('=== $nome');
      await _abre(t, const Size(412, 4200), steps: lista);
      b.write(_arvore(t));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    }
    final atual = b.toString();
    if (Platform.environment['GERAR_BASE'] == '1') {
      File(_baseline).writeAsBytesSync(gzip.encode(utf8.encode(atual)));
      return;
    }
    final base = utf8.decode(gzip.decode(File(_baseline).readAsBytesSync()));
    expect(atual, base);
  });

  for (final largura in const [1024.0, 1280.0, 1440.0]) {
    testWidgets(
        '${largura.toInt()}: trilha na horizontal, títulos inteiros, sem estouro',
        (t) async {
      final lista = await _abre(t, Size(largura, 800), steps: _variada());
      expect(find.byKey(const Key('trilha_wide')), findsOneWidget);
      final principais = lista.where((s) => !s.isSupportNode).toList();
      final ys = <double>{};
      var anterior = -1.0;
      for (final s in principais) {
        final titulo = find.text(s.title);
        expect(titulo, findsOneWidget, reason: s.title);
        // Título inteiro: até 3 linhas, e o texto cabe (sem reticências).
        final texto = t.widget<Text>(titulo);
        expect(texto.maxLines, 3);
        final render = t.renderObject<RenderParagraph>(titulo);
        expect(render.didExceedMaxLines, isFalse, reason: s.title);
        final x = t.getCenter(titulo).dx;
        expect(x, greaterThan(anterior),
            reason: 'ordem da esquerda p/ direita');
        anterior = x;
        ys.add((t.getTopLeft(titulo).dy / 10).round() * 10);
      }
      expect(ys.length, greaterThanOrEqualTo(2), reason: 'duas alturas');
      if (largura >= 1280) {
        // Cabe sem rolar na horizontal.
        expect(
            find.byWidgetPredicate((w) =>
                w is SingleChildScrollView &&
                w.scrollDirection == Axis.horizontal),
            findsNothing);
      }
      expect(find.text('Fase 1 · Conhecer'), findsOneWidget);
      expect(find.text('VOCÊ ESTÁ AQUI'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  for (final largura in const [1024.0, 1280.0, 1440.0]) {
    testWidgets(
        '${largura.toInt()}: fases em 1 linha sem sobrepor, margens e "você está aqui" no nó atual',
        (t) async {
      final lista = await _abre(t, Size(largura, 800), steps: _variada());
      // Rótulos de fase: uma linha cada e retângulos que não se cruzam.
      final fases = <Rect>[];
      for (var n = 1; n <= 5; n++) {
        final f = find.byKey(Key('trilha_fase_$n'));
        if (f.evaluate().isEmpty) continue;
        final r = t.getRect(f);
        expect(r.height, lessThan(24), reason: 'fase $n em 1 linha');
        fases.add(r);
      }
      expect(fases.length, greaterThanOrEqualTo(4));
      for (var a = 0; a < fases.length; a++) {
        for (var b = a + 1; b < fases.length; b++) {
          expect(fases[a].overlaps(fases[b]), isFalse,
              reason: 'fases $a e $b: ${fases[a]} × ${fases[b]}');
        }
      }
      // Margem lateral mínima de 24 px nos cartões de rótulo (com o canvas
      // rolado ao início).
      final principais = lista.where((s) => !s.isSupportNode).toList();
      final primeiro = t.getRect(find
          .ancestor(
              of: find.text(principais.first.title),
              matching: find.byType(DecoratedBox))
          .first);
      expect(primeiro.left, greaterThanOrEqualTo(23.5));
      // "Você está aqui" colado ao nó atual (o 1º, em andamento) e longe de
      // qualquer nó de apoio.
      final tag = t.getRect(find.byKey(const Key('trilha_voce_esta_aqui')));
      // O ícone mede 32 px dentro do nó de 60 px.
      final atual =
          t.getRect(find.byIcon(principais.first.icon).first).inflate(14);
      final apoio = lista.firstWhere((s) => s.isSupportNode);
      final noApoio = t.getRect(find.byIcon(apoio.icon).first).inflate(10);
      double dist(Rect a, Rect b) {
        final dx = math.max(0.0, math.max(a.left - b.right, b.left - a.right));
        final dy = math.max(0.0, math.max(a.top - b.bottom, b.top - a.bottom));
        return math.sqrt(dx * dx + dy * dy);
      }

      expect(dist(tag, atual), lessThan(16), reason: 'colado ao nó atual');
      expect(tag.overlaps(noApoio), isFalse);
      expect(dist(tag, atual), lessThan(dist(tag, noApoio)));
      expect(t.takeException(), isNull);
    });
  }

  // Área útil de 1024 px com o menu lateral do app (220 px + divisor).
  const area1024 = 803.0;

  /// Passo atual = o último do fio (todos os anteriores concluídos).
  List<JourneyStep> atualNoFim() {
    final todos = buildPatientJourneySteps(null);
    final principais = todos.where((s) => !s.isSupportNode).toList();
    final ultimo = principais.last.id;
    return [
      for (final s in todos)
        if (s.isSupportNode)
          s
        else
          JourneyStep(
            id: s.id,
            title: s.title,
            subtitle: s.subtitle,
            icon: s.icon,
            availability: s.id == ultimo
                ? JourneyStepAvailability.inProgress
                : JourneyStepAvailability.completed,
            phase: s.phase,
            order: s.order,
          ),
    ];
  }

  Rect noDe(WidgetTester t, JourneyStep s) =>
      t.getRect(find.byIcon(s.icon).first);

  Finder seta(String k) => find.byKey(Key(k));
  bool ativa(WidgetTester t, String k) =>
      t
          .widget<IconButton>(
              find.descendant(of: seta(k), matching: find.byType(IconButton)))
          .onPressed !=
      null;

  testWidgets('1024 com menu: abre no passo atual (1º), com barra e seta ">"',
      (t) async {
    final lista = await _abre(t, const Size(1024, 800),
        steps: _catalogo(), area: area1024);
    // Um só indicador de posição: a régua da faixa; nenhum Scrollbar.
    expect(find.byType(Scrollbar), findsNothing);
    expect(find.byKey(const Key('trilha_indicacao')), findsOneWidget);
    final primeiro = lista.firstWhere((s) => !s.isSupportNode);
    final r = noDe(t, primeiro);
    expect(r.left, greaterThanOrEqualTo(0));
    expect(r.right, lessThanOrEqualTo(area1024));
    expect(seta('trilha_seta_proxima'), findsOneWidget);
    expect(ativa(t, 'trilha_seta_proxima'), isTrue);
    // No início, "<" aparece na faixa, mas desabilitada.
    expect(seta('trilha_seta_anterior'), findsOneWidget);
    expect(ativa(t, 'trilha_seta_anterior'), isFalse);
    expect(find.byTooltip('Ver próximos passos'), findsOneWidget);
  });

  testWidgets('1024 com menu: passo atual à direita (9º) abre à vista',
      (t) async {
    final lista = await _abre(t, const Size(1024, 800),
        steps: atualNoFim(), area: area1024);
    final ultimo = lista.lastWhere((s) => !s.isSupportNode);
    final r = noDe(t, ultimo);
    expect(r.left, greaterThanOrEqualTo(0));
    expect(r.right, lessThanOrEqualTo(area1024),
        reason: 'passo atual dentro da viewport: $r');
    expect(ativa(t, 'trilha_seta_anterior'), isTrue);
    expect(ativa(t, 'trilha_seta_proxima'), isFalse,
        reason: 'no fim, ">" desabilitada');
    expect(find.byTooltip('Ver passos anteriores'), findsOneWidget);
  });

  testWidgets('1024 com menu: a seta ">" rola e revela o último passo',
      (t) async {
    final lista = await _abre(t, const Size(1024, 800),
        steps: _catalogo(), area: area1024);
    final ultimo = lista.lastWhere((s) => !s.isSupportNode);
    expect(noDe(t, ultimo).right, greaterThan(area1024),
        reason: 'começa fora da tela');
    for (var i = 0; i < 6 && ativa(t, 'trilha_seta_proxima'); i++) {
      await t.tap(find.descendant(of: seta('trilha_seta_proxima'), matching: find.byType(IconButton)));
      await t.pumpAndSettle();
    }
    final r = noDe(t, ultimo);
    expect(r.right, lessThanOrEqualTo(area1024));
    expect(ativa(t, 'trilha_seta_proxima'), isFalse);
    expect(ativa(t, 'trilha_seta_anterior'), isTrue);
    // E a seta "<" volta ao começo.
    for (var i = 0; i < 6 && ativa(t, 'trilha_seta_anterior'); i++) {
      await t.tap(find.descendant(of: seta('trilha_seta_anterior'), matching: find.byType(IconButton)));
      await t.pumpAndSettle();
    }
    expect(ativa(t, 'trilha_seta_anterior'), isFalse);
    expect(ativa(t, 'trilha_seta_proxima'), isTrue);
  });

  // Faixa abaixo da trilha: a seta nunca cobre texto algum da trilha.
  for (final (largura, area) in const [(1024.0, 803.0), (1280.0, 1000.0)]) {
    for (final nome in const ['início', 'fim']) {
      testWidgets(
          '${largura.toInt()} (área ${area.toInt()}, $nome): setas não cruzam nenhum Text da trilha',
          (t) async {
        await _abre(t, Size(largura, 800),
            steps: nome == 'fim' ? atualNoFim() : _catalogo(), area: area);
        final textos = find.descendant(
            of: find.byType(JourneyTrail), matching: find.byType(Text));
        expect(textos, findsWidgets);
        for (final k in const ['trilha_seta_anterior', 'trilha_seta_proxima']) {
          final r = t.getRect(seta(k));
          for (final e in textos.evaluate()) {
            final tr = t.getRect(find.byElementPredicate((x) => x == e));
            expect(r.overlaps(tr), isFalse,
                reason: '$k $r × ${(e.widget as Text).data} $tr');
          }
        }
        // Faixa logo abaixo do canvas.
        final rolagem = t.getRect(find.byWidgetPredicate((w) =>
            w is SingleChildScrollView && w.scrollDirection == Axis.horizontal));
        expect(t.getRect(seta('trilha_seta_anterior')).top,
            greaterThanOrEqualTo(rolagem.bottom - 0.5));
      });
    }
  }

  for (final largura in const [1280.0, 1440.0]) {
    testWidgets('${largura.toInt()} com menu: cabe, sem barra nem setas',
        (t) async {
      await _abre(t, Size(largura, 800),
          steps: _catalogo(), area: largura - 221);
      expect(find.byType(Scrollbar), findsNothing);
      expect(seta('trilha_seta_proxima'), findsNothing);
      expect(seta('trilha_seta_anterior'), findsNothing);
    });
  }

  testWidgets('1280: tocar no nó abre o balão e a ação chama o mesmo passo',
      (t) async {
    final abertos = <JourneyStepId>[];
    final lista = await _abre(t, const Size(1280, 800),
        steps: _catalogo(), onTap: (s) => abertos.add(s.id));
    final primeiro = lista.where((s) => !s.isSupportNode).first;
    await t.tap(find.byIcon(primeiro.icon).first);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text(primeiro.subtitle), findsOneWidget);
    await t.tap(find.descendant(
        of: find.byType(Overlay).last, matching: find.byType(FilledButton)));
    await t.pump(const Duration(milliseconds: 300));
    expect(abertos, [primeiro.id]);
  });

  testWidgets('1280: nó de apoio indicado mostra a etiqueta e abre o passo',
      (t) async {
    final abertos = <JourneyStepId>[];
    await _abre(t, const Size(1280, 800),
        steps: _variada(), onTap: (s) => abertos.add(s.id));
    expect(find.textContaining('Dra. Helena'), findsOneWidget);
    final apoio = _variada().firstWhere((s) => s.isSupportNode);
    await t.tap(find.byIcon(apoio.icon).last);
    await t.pump(const Duration(milliseconds: 300));
    expect(abertos, isNotEmpty);
  });

  testWidgets('412: continua a trilha vertical em zigue-zague', (t) async {
    await _abre(t, const Size(412, 900));
    expect(find.byKey(const Key('trilha_wide')), findsNothing);
  });
}
