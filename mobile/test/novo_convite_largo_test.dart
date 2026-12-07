// T4 item 11 · Novo convite — só >= 1024 muda. Em 412 a árvore da página fica
// idêntica à linha de base (test/fixtures/novo_convite_412_arvore.txt.gz).
// Dados FICTÍCIOS; nenhum convite é enviado.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/patient_invitations/presentation/create_patient_invitation_page.dart';

import 'psychologist_desktop_fixtures.dart';

const _baseline = 'test/fixtures/novo_convite_412_arvore.txt.gz';
const _rota = '/psychologist/patient-invitations/new';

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

  visita(t.element(find.byType(CreatePatientInvitationPage)), 0);
  return b.toString();
}

Future<void> _abre(WidgetTester t, Size size) async {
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
  await t.pumpWidget(psiApp(psiRouter(_rota), completion: psiCompletion));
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

  testWidgets('412: árvore da página idêntica à linha de base', (t) async {
    await _abre(t, const Size(412, 915));
    final atual = _arvore(t);
    if (Platform.environment['GERAR_BASE'] == '1') {
      File(_baseline).writeAsBytesSync(gzip.encode(utf8.encode(atual)));
      return;
    }
    final base = utf8.decode(gzip.decode(File(_baseline).readAsBytesSync()));
    expect(atual, base);
  });

  for (final largura in const [1024.0, 1280.0, 1440.0]) {
    testWidgets(
        '${largura.toInt()}: botão no cartão do formulário, sem estouro',
        (t) async {
      await _abre(t, Size(largura, 800));
      expect(find.byKey(const Key('convite_wide_layout')), findsOneWidget);
      final cartao = t.getRect(find.byKey(const Key('convite_cartao_dados')));
      final botao = t.getRect(find.text('Gerar convite'));
      final email = t.getRect(find.byType(TextFormField).at(1));
      expect(cartao.contains(botao.center), isTrue,
          reason: 'botão dentro do cartão');
      expect(botao.top - email.bottom, lessThan(120),
          reason: 'botão logo abaixo dos campos');
      expect(cartao.right - botao.right, lessThan(40),
          reason: 'à direita do cartão');
      // Resumo e responsável ao lado, não embaixo.
      final resp = t.getRect(find.text('Psicólogo responsável'));
      expect(resp.left, greaterThan(cartao.right));
      expect(find.text('Senha pelo paciente'), findsOneWidget);
      expect(find.text('Cadastro assistido'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('1280: e-mail e telefone lado a lado', (t) async {
    await _abre(t, const Size(1280, 800));
    final email = t.getRect(find.byType(TextFormField).at(1));
    final fone = t.getRect(find.byType(TextFormField).at(2));
    expect(email.top, fone.top);
    expect(fone.left, greaterThan(email.right));
  });

  testWidgets('1280: Gerar convite com e-mail vazio usa a mesma validação',
      (t) async {
    await _abre(t, const Size(1280, 800));
    await t.tap(find.text('Gerar convite'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Informe o e-mail'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).at(1), 'sem-arroba');
    await t.tap(find.text('Gerar convite'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('E-mail inválido'), findsOneWidget);
  });

  testWidgets('900: abaixo de 1024 continua o layout de antes', (t) async {
    await _abre(t, const Size(900, 800));
    expect(find.byKey(const Key('convite_wide_layout')), findsNothing);
    expect(find.text('Gerar convite'), findsOneWidget);
  });
}
