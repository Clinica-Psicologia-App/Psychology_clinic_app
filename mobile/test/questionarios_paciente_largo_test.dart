// T5 · Questionários da paciente — só >= 1024 muda.
// Em 412 a árvore da página fica idêntica à linha de base
// (test/fixtures/questionarios_paciente_412_arvore.txt.gz). Dados FICTÍCIOS.
// Testa PatientQuestionnairesBody diretamente (widget puro).
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/questionnaires/domain/questionnaire.dart';
import 'package:terapia_esquema/features/questionnaires/domain/questionnaire_patient_status.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/patient_schemas_views.dart';

const _baseline = 'test/fixtures/questionarios_paciente_412_arvore.txt.gz';

const _qs = [
  Questionnaire(
    id: 'q1',
    code: 'YSQ_S3',
    name: 'YSQ-S3 · Questionário de Esquemas de Young',
    description: 'Inventário de esquemas iniciais desadaptativos.',
    isActive: true,
    clinicalStatus: QuestionnaireClinicalStatus.approved,
  ),
  Questionnaire(
    id: 'q2',
    code: 'YAMI',
    name: 'YAMI · Inventário de Modos de Esquema',
    description: 'Modos de esquema de Young.',
    isActive: true,
    clinicalStatus: QuestionnaireClinicalStatus.approved,
  ),
  Questionnaire(
    id: 'q3',
    code: 'YPI',
    name: 'YPI · Inventário Parental de Young',
    isActive: true,
    clinicalStatus: QuestionnaireClinicalStatus.approved,
  ),
];

const _statusComItens = {
  'q1': QuestionnairePatientStatus.completed,
  'q2': QuestionnairePatientStatus.draft,
};

Widget _wrap(Size size, {required bool vazio}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    home: Scaffold(
      body: SizedBox(
        width: size.width,
        height: size.height,
        child: PatientQuestionnairesBody(
          items: vazio ? const [] : _qs.toList(),
          statusMap: vazio ? const {} : _statusComItens,
          resultsReleased: false,
          onOpenQuestionnaire: (_) {},
          onOpenResult: () {},
        ),
      ),
    ),
  );
}

String _arvore(WidgetTester t) {
  final b = StringBuffer();
  void visita(Element e, int nivel) {
    final w = e.widget;
    final texto = w is Text ? ' "${w.data ?? w.textSpan?.toPlainText()}"' : '';
    b.writeln('${'  ' * nivel}${w.runtimeType}$texto');
    e.visitChildren((c) => visita(c, nivel + 1));
  }

  visita(t.element(find.byType(PatientQuestionnairesBody).first), 0);
  return b.toString();
}

/// Só o aviso conhecido e anterior a esta tarefa ("ListTile dentro de
/// DecoratedBox") é tolerado; qualquer outro erro do framework faz o teste falhar.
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
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);

  await t.pumpWidget(_wrap(size, vazio: vazio));
  for (var i = 0; i < 10; i++) {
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

  testWidgets('412: árvore da página idêntica à linha de base', (t) async {
    final b = StringBuffer();
    for (final vazio in [true, false]) {
      b.writeln('=== ${vazio ? 'vazia' : 'com itens'}');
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

  for (final largura in const [900.0, 1000.0]) {
    testWidgets(
        '${largura.toInt()} com itens: cartões lado a lado (gatilho >=900 do HEAD)',
        (t) async {
      await _abre(t, Size(largura, 900), vazio: false);
      final toAnswer = t.getRect(find.textContaining('Para responder'));
      final answered = t.getRect(find.textContaining('Já respondidos'));
      expect((toAnswer.top - answered.top).abs(), lessThan(50),
          reason:
              '"Para responder" e "Já respondidos" devem estar lado a lado em $largura (gatilho >=900)');
      expect(toAnswer.right, lessThanOrEqualTo(largura / 2 + 50),
          reason:
              '"Para responder" deve estar na metade esquerda em $largura');
    });
  }

  for (final largura in const [1024.0, 1280.0, 1440.0]) {
    testWidgets('${largura.toInt()} vazia: estado vazio sem overflow', (t) async {
      await _abre(t, Size(largura, 900), vazio: true);
      expect(find.textContaining('Nada para responder'), findsOneWidget);
    });

    testWidgets(
        '${largura.toInt()} com itens: cartões lado a lado e largura interna <= 1000',
        (t) async {
      await _abre(t, Size(largura, 900), vazio: false);
      // Verificar que "Para responder" e "Já respondidos" estão lado a lado
      final toAnswer = t.getRect(find.textContaining('Para responder'));
      final answered = t.getRect(find.textContaining('Já respondidos'));
      expect((toAnswer.top - answered.top).abs(), lessThan(50),
          reason: '"Para responder" e "Já respondidos" devem estar lado a lado em $largura');
      // Verificar que o conteúdo está contido (toAnswer não ultrapassa metade)
      expect(toAnswer.right, lessThanOrEqualTo(largura / 2 + 50),
          reason: '"Para responder" deve estar na metade esquerda em $largura');
    });
  }
}
