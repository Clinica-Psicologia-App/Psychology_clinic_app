// T4 notas 2 · Genograma (StaffPatientGenogramPage) — só >= 1024 muda.
// Em 412 a árvore da lista fica idêntica à linha de base
// (test/fixtures/genograma_412_arvore.txt.gz). Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/demo/demo_mode.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_data.dart';
import 'package:terapia_esquema/features/genogram/presentation/patient_genogram_page.dart';
import 'package:terapia_esquema/features/genogram/presentation/widgets/genogram_widgets.dart';
import 'package:terapia_esquema/features/genogram/providers/genogram_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

import 'psychologist_desktop_fixtures.dart';

class _On extends DemoModeNotifier {
  @override
  bool build() => true;
}

const _id = kDemoPatientId;
const _baseline = 'test/fixtures/genograma_412_arvore.txt.gz';

String _arvore(WidgetTester t) {
  final b = StringBuffer();
  void visita(Element e, int nivel) {
    final w = e.widget;
    final texto = w is Text ? ' "${w.data ?? w.textSpan?.toPlainText()}"' : '';
    b.writeln('${'  ' * nivel}${w.runtimeType}$texto');
    e.visitChildren((c) => visita(c, nivel + 1));
  }

  visita(t.element(find.byType(ListView).first), 0);
  return b.toString();
}

Future<void> _abre(WidgetTester t, Size size, {bool vazio = false}) async {
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_home_psicologo': true,
  });
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await t.pumpWidget(psiApp(
    psiRouter('/psychologist/patients/$_id',
        ficha: (_, s) => const StaffPatientGenogramPage(
            role: ProfileRole.psychologist, patientId: _id)),
    completion: {_id: psiCompletion['p3']!},
    overrides: [
      demoModeProvider.overrideWith(_On.new),
      if (vazio)
        staffGenogramProvider.overrideWith((ref, ctx) async =>
            GenogramData(people: const [], relationships: const [])),
    ],
  ));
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

  testWidgets('412: árvore da lista idêntica à linha de base', (t) async {
    final b = StringBuffer();
    for (final vazio in [false, true]) {
      b.writeln('=== ${vazio ? 'vazio' : 'com dados'}');
      await _abre(t, const Size(412, 915), vazio: vazio);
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
    for (final vazio in [false, true]) {
      testWidgets('${largura.toInt()} ${vazio ? 'vazio' : 'com dados'}: duas colunas',
          (t) async {
        await _abre(t, Size(largura, 900), vazio: vazio);
        expect(find.byKey(const Key('genogram_wide_layout')), findsOneWidget);
        // Pessoas e Relações lado a lado (em 1024 a legenda vai para baixo).
        final pessoas = t.getTopLeft(find.text('Pessoas'));
        final relacoes = t.getTopLeft(find.text('Relações'));
        expect(relacoes.dy, pessoas.dy);
        expect(relacoes.dx, greaterThan(pessoas.dx + 150));
        // Legenda à direita das listas; contagem não repete (sem o cartão).
        final legenda = t.getTopLeft(find.text('Legenda dos símbolos'));
        if (largura >= 1280) {
          expect(legenda.dx, greaterThan(pessoas.dx + 300));
        } else {
          expect(legenda.dy, greaterThan(relacoes.dy));
        }
        expect(find.byType(GenogramSummaryCard), findsNothing);
        expect(find.textContaining('pessoa(s)'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('412: sem o layout de duas colunas', (t) async {
    await _abre(t, const Size(412, 915));
    expect(find.byKey(const Key('genogram_wide_layout')), findsNothing);
    expect(find.byType(GenogramSummaryCard), findsOneWidget);
  });
}
