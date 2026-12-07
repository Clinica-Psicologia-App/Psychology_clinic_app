// T4 item 7 · Mapa mental (psicóloga) — só >= 1024 muda. Em 412 a árvore da
// página (psicóloga e paciente) fica idêntica à linha de base
// (test/fixtures/mapa_mental_{psicologa,paciente}_412_arvore.txt.gz). Dados
// FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/mental_map/presentation/patient_mental_map_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/presentation_mode_shell.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

import 'mental_map_tree_stage_test.dart' show treeData;
import 'psychologist_desktop_fixtures.dart';
import 'support_mapa_lab_fixture.dart';

const _pid = 'pac-1';
const _basePsi = 'test/fixtures/mapa_mental_psicologa_412_arvore.txt.gz';
const _basePac = 'test/fixtures/mapa_mental_paciente_412_arvore.txt.gz';
const _ctx =
    StaffMentalMapContext(role: ProfileRole.psychologist, patientId: _pid);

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

String _arvore(WidgetTester t, Type raiz) {
  final b = StringBuffer();
  void visita(Element e, int nivel) {
    final w = e.widget;
    final texto = w is Text ? ' "${w.data ?? w.textSpan?.toPlainText()}"' : '';
    b.writeln('${'  ' * nivel}${w.runtimeType}$texto');
    e.visitChildren((c) => visita(c, nivel + 1));
  }

  visita(t.element(find.byType(raiz)), 0);
  return b.toString();
}

Future<void> _abre(WidgetTester t, Size size, {required bool paciente}) async {
  final erros = capturaErros();
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(
          (ref) => FakeMapAuth(paciente ? mapPatientProfile : mapPsiProfile)),
      patientDetailProvider(_pid).overrideWith(
          (ref) => const Patient(id: _pid, fullName: 'Marina Exemplo')),
      if (paciente) ...[
        myPatientIdProvider.overrideWith((ref) => _pid),
        myMentalMapProvider.overrideWith(() => FakeMyMap(treeData())),
      ] else
        staffMentalMapProvider(_ctx).overrideWith((ref) async => treeData()),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: paciente
          ? const PatientMentalMapPage()
          : const StaffPatientMentalMapPage(
              role: ProfileRole.psychologist, patientId: _pid),
    ),
  ));
  for (var i = 0; i < 30; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
  verificaErros(erros);
}

/// A psicóloga, dentro da casca de desktop (menu lateral), como no app.
Future<void> _abrePsi(WidgetTester t, Size size) async {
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
  await t.pumpWidget(psiApp(
    psiRouter('/psychologist/patients/$_pid',
        ficha: (_, s) => const StaffPatientMentalMapPage(
            role: ProfileRole.psychologist, patientId: _pid)),
    completion: psiCompletion,
    overrides: [
      staffMentalMapProvider(_ctx).overrideWith((ref) async => treeData()),
    ],
  ));
  for (var i = 0; i < 30; i++) {
    await t.pump(const Duration(milliseconds: 50));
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

  for (final (nome, paciente, arquivo, raiz) in [
    ('psicóloga', false, _basePsi, StaffPatientMentalMapPage),
    ('paciente', true, _basePac, PatientMentalMapPage),
  ]) {
    testWidgets('412 $nome: árvore da página idêntica à linha de base',
        (t) async {
      await _abre(t, const Size(412, 915), paciente: paciente);
      final atual = _arvore(t, raiz);
      if (Platform.environment['GERAR_BASE'] == '1') {
        File(arquivo).writeAsBytesSync(gzip.encode(utf8.encode(atual)));
        return;
      }
      final base = utf8.decode(gzip.decode(File(arquivo).readAsBytesSync()));
      expect(atual, base);
    });
  }

  testWidgets('1440 com menu: palco e painel "Visão integrada" lado a lado',
      (t) async {
    await _abrePsi(t, const Size(1440, 900));
    expect(find.byKey(const Key('mapa_wide_layout')), findsOneWidget);
    final painel = t.getRect(find.byKey(const Key('mapa_painel_lateral')));
    expect(painel.width, 320);
    expect(painel.right, closeTo(1440, 1));
    expect(find.text('Visão integrada'), findsOneWidget);
    // Os 9 círculos, com o mesmo estado que o mapa mostra.
    for (final id in [
      'schemas',
      'modes',
      'problems',
      'goals',
      'attachment',
      'coping',
      'parental',
      'history',
      'personality'
    ]) {
      expect(find.byKey(Key('mapa_painel_no_$id')), findsOneWidget, reason: id);
    }
    // Nada identificável no painel (o nome só aparece no palco).
    expect(
        find.descendant(
            of: find.byKey(const Key('mapa_painel_lateral')),
            matching: find.textContaining('Marina')),
        findsNothing);
    // O palco continua inteiro: Apresentar, tema, Síntese clínica.
    expect(find.text('Apresentar'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('1280 com menu: ainda ao lado; 1024 com menu: faixa embaixo',
      (t) async {
    await _abrePsi(t, const Size(1280, 900));
    expect(find.byKey(const Key('mapa_wide_layout')), findsOneWidget);
    expect(find.byKey(const Key('mapa_wide_faixa')), findsNothing);
    await t.pumpWidget(const SizedBox());
    await _abrePsi(t, const Size(1024, 900));
    expect(find.byKey(const Key('mapa_wide_faixa')), findsOneWidget);
    expect(find.byKey(const Key('mapa_wide_layout')), findsNothing);
    // O palco mantém a largura toda e o cabeçalho (nome inteiro).
    expect(find.text('Apresentar'), findsOneWidget);
    expect(find.text('Marina Silveira'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('900 com menu: sem painel (abaixo de 1024)', (t) async {
    await _abrePsi(t, const Size(900, 900));
    expect(find.byKey(const Key('mapa_painel_lateral')), findsNothing);
  });

  for (final largura in const [1024.0, 1440.0]) {
    testWidgets('${largura.toInt()}: a paciente nunca recebe o painel',
        (t) async {
      await _abre(t, Size(largura, 900), paciente: true);
      expect(find.byKey(const Key('mapa_painel_lateral')), findsNothing);
      expect(find.byKey(const Key('mapa_wide_layout')), findsNothing);
      expect(find.byKey(const Key('mapa_wide_faixa')), findsNothing);
    });
  }

  testWidgets('modo apresentação: o painel não aparece', (t) async {
    await _abrePsi(t, const Size(1440, 900));
    expect(find.byKey(const Key('mapa_painel_lateral')), findsOneWidget);
    await t.tap(find.text('Apresentar'));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(PresentationModeShell), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(PresentationModeShell),
            matching: find.byKey(const Key('mapa_painel_lateral'))),
        findsNothing);
    expect(find.byKey(const Key('mapa_painel_lateral')), findsNothing,
        reason: 'a página de baixo fica coberta');
  });

  testWidgets(
      'painel só de leitura: sem botão/toque e sem repetir as etiquetas',
      (t) async {
    await _abrePsi(t, const Size(1440, 900));
    final painel = find.byKey(const Key('mapa_painel_lateral'));
    for (final tipo in [
      InkWell,
      GestureDetector,
      ButtonStyleButton,
      IconButton,
    ]) {
      expect(find.descendant(of: painel, matching: find.byType(tipo)),
          findsNothing,
          reason: '$tipo');
    }
    expect(
        find.descendant(
            of: painel,
            matching: find.byWidgetPredicate((w) =>
                w is Icon &&
                (w.icon == Icons.chevron_right ||
                    w.icon == Icons.arrow_forward_rounded ||
                    w.icon == Icons.arrow_forward))),
        findsNothing);
    // As etiquetas ficam só no topo do palco (uma vez cada).
    for (final texto in ['Em construção', '4 questionário(s)', '2 meta(s)']) {
      expect(find.text(texto), findsOneWidget, reason: texto);
      expect(
          find.descendant(of: painel, matching: find.text(texto)), findsNothing,
          reason: texto);
    }
    // A leitura de tela diz o texto, não "botão".
    final no = t.getSemantics(find.byKey(const Key('mapa_painel_no_schemas')));
    // ignore: deprecated_member_use
    expect(no.hasFlag(SemanticsFlag.isButton), isFalse);
  });
}
