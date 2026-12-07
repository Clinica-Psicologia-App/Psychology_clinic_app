// T4 notas 2 · Avaliação de personalidade (lista) — só >= 1024 muda.
// Em 412 a árvore da página fica idêntica à linha de base
// (test/fixtures/personalidade_412_arvore.txt.gz). Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/demo/demo_mode.dart';
import 'package:terapia_esquema/features/personality_assessment/domain/personality_assessment.dart';
import 'package:terapia_esquema/features/personality_assessment/presentation/personality_assessment_list_page.dart';
import 'package:terapia_esquema/features/personality_assessment/providers/personality_assessment_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/shared/widgets/app_scaffold.dart';

import 'psychologist_desktop_fixtures.dart';

class _On extends DemoModeNotifier {
  @override
  bool build() => true;
}

const _id = kDemoPatientId;
const _baseline = 'test/fixtures/personalidade_412_arvore.txt.gz';

List<PersonalityAssessment> _lista() => [
      PersonalityAssessment(
        id: 'a1',
        patientId: _id,
        instrument: 'NEO PI-R',
        results: const PersonalityResults(),
        createdAt: DateTime(2026, 11, 1),
        updatedAt: DateTime(2026, 11, 1),
        appliedOn: DateTime(2026, 10, 20),
      ),
      PersonalityAssessment(
        id: 'a2',
        patientId: _id,
        instrument: 'NEO PI-R',
        results: const PersonalityResults(),
        createdAt: DateTime(2026, 9, 1),
        updatedAt: DateTime(2026, 9, 1),
      ),
    ];

String _arvore(WidgetTester t) {
  final b = StringBuffer();
  void visita(Element e, int nivel) {
    final w = e.widget;
    final texto = w is Text ? ' "${w.data ?? w.textSpan?.toPlainText()}"' : '';
    b.writeln('${'  ' * nivel}${w.runtimeType}$texto');
    e.visitChildren((c) => visita(c, nivel + 1));
  }

  visita(t.element(find.byType(AppCanopyScaffold).first), 0);
  return b.toString();
}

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

Future<void> _abre(WidgetTester t, Size size, {required bool vazio}) async {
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
    psiRouter('/psychologist/patients/$_id',
        ficha: (_, s) => const PersonalityAssessmentListPage(
            role: ProfileRole.psychologist, patientId: _id)),
    completion: {_id: psiCompletion['p3']!},
    overrides: [
      demoModeProvider.overrideWith(_On.new),
      personalityAssessmentsProvider.overrideWith(
          (ref, id) async => vazio ? <PersonalityAssessment>[] : _lista()),
    ],
  ));
  for (var i = 0; i < 25; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  // Já existe (fora desta tarefa): o aviso do framework "ListTile dentro de
  // DecoratedBox" do cartão da avaliação; é descartado aqui.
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
    final b = StringBuffer();
    for (final vazio in [true, false]) {
      b.writeln('=== ${vazio ? 'vazia' : 'com avaliações'}');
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
    testWidgets(
        '${largura.toInt()} vazia: botão junto da mensagem, sem flutuante',
        (t) async {
      await _abre(t, Size(largura, 900), vazio: true);
      expect(find.byType(FloatingActionButton), findsNothing);
      final botao = t.getRect(find.byKey(const Key('registrar_avaliacao')));
      final msg = t
          .getRect(find.text('Nenhuma avaliação de personalidade registrada.'));
      expect(botao.top - msg.bottom, lessThan(80), reason: 'perto da mensagem');
      expect(botao.top, greaterThan(msg.bottom));
      expect((botao.center.dx - msg.center.dx).abs(), lessThan(4));
    });

    testWidgets(
        '${largura.toInt()} com avaliações: botão no alto à direita da coluna',
        (t) async {
      await _abre(t, Size(largura, 900), vazio: false);
      expect(find.byType(FloatingActionButton), findsNothing);
      final botao = t.getRect(find.byKey(const Key('registrar_avaliacao')));
      final lista = t.getRect(find.byType(ListView).first);
      expect(lista.width, lessThanOrEqualTo(760));
      expect(botao.right, closeTo(lista.right - 14, 1));
      expect(botao.top, lessThan(lista.top + 40));
      expect(find.textContaining('Aplicado em'), findsWidgets);
    });
  }

  testWidgets('412: continua o botão flutuante', (t) async {
    await _abre(t, const Size(412, 915), vazio: false);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.byKey(const Key('registrar_avaliacao')), findsNothing);
  });
}
