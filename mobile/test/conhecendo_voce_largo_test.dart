// T4 notas 2 · Conhecendo você (paciente) — só >= 1024 muda.
// Em 412 a árvore do corpo fica idêntica à linha de base
// (test/fixtures/conhecendo_voce_412_arvore.txt.gz). Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/demo/demo_mode.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/initial_assessment_patient_page.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';

import 'psychologist_desktop_fixtures.dart';

class _On extends DemoModeNotifier {
  @override
  bool build() => true;
}

const _id = kDemoPatientId;
const _baseline = 'test/fixtures/conhecendo_voce_412_arvore.txt.gz';
const _paciente = UserProfile(
  id: 'pac-1',
  clinicId: 'c1',
  role: ProfileRole.patient,
  fullName: 'Marina Exemplo',
  email: 'marina@example.com',
  isActive: true,
);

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
  await t.pumpWidget(psiApp(
    psiRouter('/psychologist/patients/$_id',
        ficha: (_, s) => const InitialAssessmentPatientPage(
            role: ProfileRole.patient, patientId: _id)),
    profile: _paciente,
    completion: {_id: psiCompletion['p3']!},
    overrides: [
      demoModeProvider.overrideWith(_On.new),
      myPatientIdProvider.overrideWith((ref) async => _id),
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

  testWidgets('412: árvore do formulário idêntica à linha de base', (t) async {
    await _abre(t, const Size(412, 915));
    expect(find.text('Conhecendo você'), findsWidgets);
    final atual = _arvore(t);
    if (Platform.environment['GERAR_BASE'] == '1') {
      File(_baseline).writeAsBytesSync(gzip.encode(utf8.encode(atual)));
      return;
    }
    final base = utf8.decode(gzip.decode(File(_baseline).readAsBytesSync()));
    expect(atual, base);
  });

  for (final largura in const [1024.0, 1280.0, 1440.0]) {
    testWidgets('${largura.toInt()}: etapas à esquerda, formulário e botão na mesma coluna',
        (t) async {
      await _abre(t, Size(largura, 900));
      expect(find.byKey(const Key('conhecendo_wide_layout')), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        expect(find.byKey(Key('step_item_$i')), findsOneWidget);
      }
      expect(find.byKey(const Key('step_bar_0')), findsNothing);
      final etapa = t.getTopLeft(find.byKey(const Key('step_item_0')));
      final campo = t.getTopLeft(find.text('Como prefere ser chamado(a)?'));
      expect(campo.dx, greaterThan(etapa.dx + 200));
      final botao = t.getRect(find.widgetWithText(FilledButton, 'Salvar informações'));
      final form = t.getRect(find.byType(ListView).first);
      expect(botao.width, lessThanOrEqualTo(form.width));
      expect(botao.left, greaterThanOrEqualTo(form.left));
      expect(form.width, lessThanOrEqualTo(760));
      expect(botao.width, lessThan(largura - 300));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('412: indicador de barras do celular, sem o layout largo',
      (t) async {
    await _abre(t, const Size(412, 915));
    expect(find.byKey(const Key('conhecendo_wide_layout')), findsNothing);
    expect(find.byKey(const Key('step_bar_0')), findsOneWidget);
  });
}
