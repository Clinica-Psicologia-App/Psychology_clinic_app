// T4 · Resultados dos questionários (psicóloga) reaproveita o layout do
// Resultado dos esquemas SÓ em >= 1024 (decisão do Bruno). No celular a árvore
// fica idêntica à linha de base (test/fixtures/resultados_412_arvore.txt.gz).
// A paciente nunca recebe a tela da equipe. Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/demo/demo_mode.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/schemas_result_page.dart';
import 'package:terapia_esquema/features/results/presentation/patient_results_page.dart';
import 'package:terapia_esquema/shared/widgets/app_scaffold.dart';

import 'psychologist_desktop_fixtures.dart';

class _On extends DemoModeNotifier {
  @override
  bool build() => true;
}

const _id = kDemoPatientId;
const _baseline = 'test/fixtures/resultados_412_arvore.txt.gz';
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

Future<void> _abre(WidgetTester t, Size size,
    {ProfileRole role = ProfileRole.psychologist}) async {
  final erros = capturaErros();
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_home_psicologo': true,
    'coach_seen_tour_esquemas_paciente': true,
  });
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await t.pumpWidget(psiApp(
    psiRouter('/psychologist/patients/$_id',
        ficha: (_, s) => PatientResultsPage(role: role, patientId: _id)),
    profile: role == ProfileRole.patient ? _paciente : psiProfile,
    completion: {_id: psiCompletion['p3']!},
    overrides: [demoModeProvider.overrideWith(_On.new)],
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

  testWidgets('412: árvore da psicóloga idêntica à linha de base', (t) async {
    await _abre(t, const Size(412, 915));
    expect(find.byType(SchemasResultPage), findsNothing);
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
        '${largura.toInt()} psicóloga: layout do Resultado dos esquemas + respostas',
        (t) async {
      await _abre(t, Size(largura, 900));
      expect(find.byType(SchemasResultPage), findsOneWidget);
      // Título da tela antiga no cabeçalho (trilha), cartões do layout novo,
      // e a seção que já existia ao fim.
      expect(find.byKey(const Key('trail_tela')), findsOneWidget);
      expect(find.text('Resultados dos questionários'), findsWidgets);
      expect(find.text('Quando um esquema conta como ativado'), findsOneWidget);
      expect(find.text('Esquemas ativados'), findsOneWidget);
      expect(find.text('Perfil consolidado'), findsNothing);
      await t.scrollUntilVisible(find.text('Respostas por questionário'), 300,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Respostas por questionário'), findsOneWidget);
    });

    testWidgets('${largura.toInt()} paciente: nunca recebe a tela da equipe',
        (t) async {
      await _abre(t, Size(largura, 900), role: ProfileRole.patient);
      expect(find.byType(SchemasResultPage), findsNothing);
      expect(find.text('Esquemas ativados'), findsNothing);
      expect(find.text('Quando um esquema conta como ativado'), findsNothing);
    });
  }

  testWidgets('412 psicóloga e paciente: sem a tela de Esquemas', (t) async {
    await _abre(t, const Size(412, 915));
    expect(find.byType(SchemasResultPage), findsNothing);
    expect(find.text('Perfil consolidado'), findsOneWidget);
    await _abre(t, const Size(412, 915), role: ProfileRole.patient);
    expect(find.byType(SchemasResultPage), findsNothing);
  });
}
