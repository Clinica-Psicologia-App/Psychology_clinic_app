// T5 · Síntese desenvolvimental — só >= 1024 muda.
// Em 412 a árvore da página fica idêntica à linha de base
// (test/fixtures/sintese_desenvolvimental_412_arvore.txt.gz). Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/demo/demo_mode.dart';
import 'package:terapia_esquema/features/life_story/domain/clinical_hypothesis.dart';
import 'package:terapia_esquema/features/life_story/domain/family_context.dart';
import 'package:terapia_esquema/features/life_story/domain/family_person.dart';
import 'package:terapia_esquema/features/life_story/domain/life_story_deepen_enums.dart';
import 'package:terapia_esquema/features/life_story/domain/life_timeline_event.dart';
import 'package:terapia_esquema/features/life_story/presentation/developmental_synthesis_page.dart';
import 'package:terapia_esquema/features/life_story/providers/life_story_providers.dart';
import 'package:terapia_esquema/shared/widgets/app_scaffold.dart';

import 'psychologist_desktop_fixtures.dart';

class _On extends DemoModeNotifier {
  @override
  bool build() => true;
}

const _id = kDemoPatientId;
const _baseline = 'test/fixtures/sintese_desenvolvimental_412_arvore.txt.gz';

List<LifeTimelineEvent> _events() => [
      const LifeTimelineEvent(
        id: 'ev1',
        patientId: _id,
        title: 'Mudança de escola',
        needs: [EmotionalNeed.safety],
      ),
      const LifeTimelineEvent(
        id: 'ev2',
        patientId: _id,
        title: 'Separação dos pais',
        needs: [EmotionalNeed.affection],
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
        ficha: (_, s) => const DevelopmentalSynthesisPage(patientId: _id)),
    completion: {_id: psiCompletion['p3']!},
    overrides: [
      demoModeProvider.overrideWith(_On.new),
      timelineForPatientProvider(_id).overrideWith(
          (ref) async => vazio ? <LifeTimelineEvent>[] : _events()),
      familyForPatientProvider(_id)
          .overrideWith((ref) async => const <FamilyPerson>[]),
      familyContextForPatientProvider(_id)
          .overrideWith((ref) async => const FamilyContext()),
      hypothesesForPatientProvider(_id)
          .overrideWith((ref) async => const <ClinicalHypothesis>[]),
    ],
  ));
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
    final b = StringBuffer();
    for (final vazio in [true, false]) {
      b.writeln('=== ${vazio ? 'vazia' : 'com eventos'}');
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
    testWidgets('${largura.toInt()} vazia: intro visível, sem overflow', (t) async {
      await _abre(t, Size(largura, 900), vazio: true);
      expect(
          find.textContaining('Organização dos dados'),
          findsOneWidget);
    });

    testWidgets(
        '${largura.toInt()} com eventos: blocos 1 e 3 lado a lado e largura <= 1120',
        (t) async {
      await _abre(t, Size(largura, 900), vazio: false);
      final lista = t.getRect(find.byType(ListView).first);
      expect(lista.width, lessThanOrEqualTo(1120),
          reason: 'ListView deve estar limitada a 1120 px em $largura');
      // Bloco 1 e bloco 3 estão visíveis
      expect(find.textContaining('Mudança de escola'), findsOneWidget);
      expect(find.textContaining('Separação dos pais'), findsOneWidget);
      // Verificar que os blocos estão lado a lado (mesma posição vertical)
      final b1 = t.getRect(find.textContaining('Mudança de escola'));
      final b3 = t.getRect(find.textContaining('Separação dos pais'));
      expect((b1.top - b3.top).abs(), lessThan(50),
          reason: 'bloco 1 e bloco 3 devem estar na mesma linha');
    });
  }
}
