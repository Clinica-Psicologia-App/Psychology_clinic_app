// T4 item 10 · Questionários da psicóloga (catálogo) — só >= 1024 muda. Em 412
// e entre 768 e 1023 a árvore fica idêntica à linha de base
// (test/fixtures/questionarios_psicologa_412_arvore.txt.gz). Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/psychologist_questionnaires_page.dart';

import 'psychologist_desktop_fixtures.dart';

const _baseline = 'test/fixtures/questionarios_psicologa_412_arvore.txt.gz';
const _rota = '/psychologist/questionnaires';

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

  visita(t.element(find.byType(PsychologistQuestionnairesPage)), 0);
  return b.toString();
}

Future<void> _abre(WidgetTester t, Size size, {bool detalhado = false}) async {
  final erros = capturaErros();
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_home_psicologo': true,
  });
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await t.pumpWidget(psiApp(psiRouter(_rota),
      completion: psiCompletion,
      questionnaires: detalhado ? () async => psiCatalogDetalhado() : null));
  for (var i = 0; i < 25; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  verificaErros(erros);
}

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  testWidgets('412 e 900: árvore da página idêntica à linha de base',
      (t) async {
    final b = StringBuffer();
    for (final (nome, size, det) in [
      ('412', const Size(412, 3000), false),
      ('412 detalhado', const Size(412, 3000), true),
      ('900', const Size(900, 900), false),
      ('900 detalhado', const Size(900, 900), true),
    ]) {
      b.writeln('=== $nome');
      await _abre(t, size, detalhado: det);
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

  for (final largura in const [1280.0, 1440.0]) {
    testWidgets(
        '${largura.toInt()} com menu: catálogo limitado e painel com o botão principal',
        (t) async {
      await _abre(t, Size(largura, 900));
      expect(
          find.byKey(const Key('questionarios_wide_layout')), findsOneWidget);
      final painel =
          t.getRect(find.byKey(const Key('questionarios_painel_liberar')));
      final tabela = t.getRect(find.byType(Scrollable).first);
      expect(painel.width, 320);
      expect(painel.left, greaterThan(tabela.right - 1));
      // A tabela deixou de ocupar a tela toda.
      expect(tabela.width, lessThan(largura - 221 - 320));
      final botao = find.widgetWithText(FilledButton, 'Liberar para paciente');
      expect(botao, findsOneWidget);
      expect(painel.contains(t.getCenter(botao)), isTrue);
      expect(find.text('Instrumento fictício 1'), findsOneWidget);
      expect(find.text('Código'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('1024 com menu: painel em faixa acima do catálogo, sem estouro',
      (t) async {
    await _abre(t, const Size(1024, 800));
    final painel =
        t.getRect(find.byKey(const Key('questionarios_painel_liberar')));
    final titulo = t.getRect(find.text('Catálogo disponível'));
    expect(painel.bottom, lessThanOrEqualTo(titulo.top));
    expect(find.widgetWithText(FilledButton, 'Liberar para paciente'),
        findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      '1280: o botão leva ao mesmo destino de antes (escolher paciente)',
      (t) async {
    await _abre(t, const Size(1280, 900));
    await t.tap(find.widgetWithText(FilledButton, 'Liberar para paciente'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Escolha um paciente'), findsNothing,
        reason: 'sem texto novo');
    // Saiu do catálogo para a lista de pacientes.
    expect(find.byKey(const Key('questionarios_wide_layout')), findsNothing);
  });

  testWidgets('900: abaixo de 1024 a tabela segue como antes', (t) async {
    await _abre(t, const Size(900, 900));
    expect(find.byKey(const Key('questionarios_wide_layout')), findsNothing);
    expect(find.text('Liberar para paciente'), findsOneWidget);
  });
}
