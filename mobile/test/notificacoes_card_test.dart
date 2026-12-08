// T4 fix · HomeNotificationsCard (mobile <1024) — respiro no topo do cabeçalho.
// Em 412 a árvore fica idêntica à linha de base após o fix
// (test/fixtures/notificacoes_card_412_arvore.txt.gz). Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/auth/presentation/widgets/home_notifications_card.dart';

import 'psychologist_desktop_fixtures.dart';

const _baseline = 'test/fixtures/notificacoes_card_412_arvore.txt.gz';

String _arvore(WidgetTester t) {
  final b = StringBuffer();
  void visita(Element e, int nivel) {
    final w = e.widget;
    final texto = w is Text ? ' "${w.data ?? w.textSpan?.toPlainText()}"' : '';
    b.writeln('${'  ' * nivel}${w.runtimeType}$texto');
    e.visitChildren((c) => visita(c, nivel + 1));
  }

  visita(t.element(find.byType(HomeNotificationsCard).first), 0);
  return b.toString();
}

Future<void> _abre(WidgetTester t, Size size) async {
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_home_psicologo': true,
  });
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await t.pumpWidget(
      psiApp(psiRouter('/psychologist'), completion: psiCompletion));
  for (var i = 0; i < 25; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  testWidgets('412: árvore do cartão idêntica à linha de base', (t) async {
    await _abre(t, const Size(412, 915));
    final atual = _arvore(t);
    if (Platform.environment['GERAR_BASE'] == '1') {
      File(_baseline).writeAsBytesSync(gzip.encode(utf8.encode(atual)));
      return;
    }
    final base = utf8.decode(gzip.decode(File(_baseline).readAsBytesSync()));
    expect(atual, base);
  });

  for (final largura in const [360.0, 412.0]) {
    testWidgets(
        '${largura.toInt()}: distância topo do cartão ao título >= 12',
        (t) async {
      await _abre(t, Size(largura, 915));
      final card = t.getRect(find.byKey(const ValueKey('home-notifications')));
      final titulo = t.getRect(find.text('Notificações'));
      final gap = titulo.top - card.top;
      expect(gap, greaterThanOrEqualTo(12),
          reason: 'gap=$gap deve ser >= 12 em ${largura.toInt()}px');
      expect(t.takeException(), isNull);
    });
  }
}
