// T4 item 0 — cabeçalho compacto com trilha SÓ em largura >= 1024.
// Abaixo disso a árvore de widgets do cabeçalho fica idêntica à de antes
// (linha de base em test/fixtures/header_412_arvore.txt). Dados FICTÍCIOS.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/demo/demo_mode.dart';
import 'package:terapia_esquema/shared/widgets/app_header/app_header.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/initial_assessment.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/initial_assessment_providers.dart';
import 'package:terapia_esquema/features/mental_map/domain/case_conceptualization.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_data.dart';
import 'package:terapia_esquema/features/mental_map/presentation/case_conceptualization_page.dart';
import 'package:terapia_esquema/features/mental_map/providers/case_conceptualization_providers.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/patient_context_header.dart';
import 'package:terapia_esquema/features/personality_assessment/providers/personality_assessment_providers.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/personality_assessment/presentation/personality_assessment_list_page.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/schemas_result_page.dart';
import 'package:terapia_esquema/features/results/presentation/patient_results_page.dart';

import 'psychologist_desktop_fixtures.dart';

class _On extends DemoModeNotifier {
  @override
  bool build() => true;
}

const _id = kDemoPatientId;
const _psi = ProfileRole.psychologist;
const _baseline = 'test/fixtures/header_412_arvore.txt';

final _paginas = <String, Widget Function()>{
  'personalidade': () =>
      const PersonalityAssessmentListPage(role: _psi, patientId: _id),
  'esquemas': () => const SchemasResultPage(role: _psi, patientId: _id),
  'resultados': () => const PatientResultsPage(role: _psi, patientId: _id),
};

/// Árvore de widgets em texto: tipo + textos, sem códigos que mudam a cada
/// execução.
String _arvore(WidgetTester t) {
  final b = StringBuffer();
  void visita(Element e, int nivel) {
    final w = e.widget;
    final texto = w is Text ? ' "${w.data ?? w.textSpan?.toPlainText()}"' : '';
    b.writeln('${'  ' * nivel}${w.runtimeType}$texto');
    e.visitChildren((c) => visita(c, nivel + 1));
  }

  // Só o cabeçalho (o componente alterado), não a página inteira.
  visita(t.element(find.byType(AppHeader).first), 0);
  return b.toString();
}

Future<String> _renderiza(WidgetTester t, String nome, Size size) async {
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_home_psicologo': true,
    'coach_seen_tour_esquemas_entrada': true,
  });
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await t.pumpWidget(psiApp(
    psiRouter('/psychologist/patients/$_id',
        ficha: (_, s) => _paginas[nome]!()),
    completion: {_id: psiCompletion['p3']!},
    overrides: [demoModeProvider.overrideWith(_On.new)],
  ));
  for (var i = 0; i < 25; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  // Largo: o cabeçalho compacto não é um AppHeader (não há árvore a comparar).
  return find.byType(AppHeader).evaluate().isEmpty ? '' : _arvore(t);
}

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  testWidgets('412: árvore do cabeçalho idêntica à linha de base', (t) async {
    final b = StringBuffer();
    for (final nome in _paginas.keys) {
      b.writeln('=== $nome');
      b.write(await _renderiza(t, nome, const Size(412, 915)));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    }
    final atual = b.toString();
    if (Platform.environment['GERAR_BASE'] == '1') {
      File(_baseline).writeAsStringSync(atual);
      return;
    }
    expect(atual, File(_baseline).readAsStringSync().replaceAll('\r\n', '\n'));
  });

  for (final largura in const [1024.0, 1280.0, 1440.0]) {
    testWidgets(
        '${largura.toInt()}: trilha, nome e título no cabeçalho compacto',
        (t) async {
      await _renderiza(t, 'personalidade', Size(largura, 900));
      expect(find.byKey(const Key('patient_header_compact')), findsOneWidget);
      expect(find.byKey(const Key('trail_pacientes')), findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const Key('patient_header_trail')),
              matching: find.text('Marina Exemplo')),
          findsOneWidget);
      expect(find.byKey(const Key('trail_tela')), findsOneWidget);
      expect(find.text('Avaliação de personalidade'), findsWidgets);
      final altura = t.getSize(find.byKey(const Key('patient_header_compact')));
      expect(altura.height, lessThan(125), reason: 'cabeçalho compacto');
    });

    testWidgets('${largura.toInt()}: sem paciente carregado ainda é compacto',
        (t) async {
      SharedPreferences.setMockInitialValues({
        'coach_seen_tour_home_psicologo': true,
      });
      t.view.physicalSize = Size(largura, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(psiApp(
        psiRouter('/psychologist/patients/p9',
            ficha: (_, s) => const PersonalityAssessmentListPage(
                role: _psi, patientId: 'p9')),
        overrides: [
          patientDetailProvider.overrideWith((ref, id) async => null),
        ],
      ));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const Key('patient_header_compact')), findsOneWidget);
      expect(find.byKey(const Key('trail_pacientes')), findsOneWidget);
      final altura = t.getSize(find.byKey(const Key('patient_header_compact')));
      expect(altura.height, lessThan(125), reason: 'esqueleto compacto');
    });
  }

  testWidgets('1280: "Pacientes" da trilha leva à lista', (t) async {
    await _renderiza(t, 'personalidade', const Size(1280, 900));
    await t.tap(find.byKey(const Key('trail_pacientes')));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final rota = GoRouter.of(t.element(find.byType(Scaffold).first));
    expect(
        rota.routeInformationProvider.value.uri.path, '/psychologist/patients');
  });

  Future<void> abreComAcoes(WidgetTester t, Size size, List<String> log) async {
    SharedPreferences.setMockInitialValues({
      'coach_seen_tour_home_psicologo': true,
    });
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(psiApp(
      psiRouter('/psychologist/patients/$_id',
          ficha: (_, s) => Scaffold(
                body: PatientContextHeader(
                  patientId: _id,
                  pageTitle: 'Tela',
                  role: _psi,
                  actions: [
                    PatientHeaderActionBtn(
                        label: 'Atualizar',
                        icon: Icons.refresh,
                        onTap: () => log.add('atualizar')),
                    PatientHeaderActionBtn(
                        label: 'Referência',
                        icon: Icons.menu_book_outlined,
                        inMenu: true,
                        onTap: () => log.add('referencia')),
                    const PatientHeaderActionBtn(
                        label: 'Desligada',
                        icon: Icons.block,
                        inMenu: true,
                        onTap: null),
                  ],
                ),
              )),
      completion: {_id: psiCompletion['p3']!},
      overrides: [demoModeProvider.overrideWith(_On.new)],
    ));
    for (var i = 0; i < 25; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('1440: ação em botão e ação no menu, ambas clicáveis', (t) async {
    final log = <String>[];
    await abreComAcoes(t, const Size(1440, 900), log);
    expect(find.byKey(const Key('patient_header_compact')), findsOneWidget);
    await t.tap(find.byKey(const Key('header_action_Atualizar')));
    await t.pump();
    expect(log, ['atualizar']);
    await t.tap(find.byKey(const Key('patient_header_menu')));
    await t.pumpAndSettle();
    expect(find.text('Desligada'), findsOneWidget);
    final off = t.widget<PopupMenuItem<PatientHeaderActionBtn>>(find
        .ancestor(
            of: find.text('Desligada'),
            matching: find.byWidgetPredicate(
                (w) => w is PopupMenuItem<PatientHeaderActionBtn>))
        .first);
    expect(off.enabled, isFalse);
    await t.tap(find.text('Referência'));
    await t.pumpAndSettle();
    expect(log, ['atualizar', 'referencia']);
  });

  testWidgets(
      '1024: nome e título longos + 4 ações: sem estouro, reticências e ações tocáveis',
      (t) async {
    const nomeLongo = 'Maria Aparecida Fictícia de Albuquerque e Nascimento '
        'Sobrinha Ximenes Bittencourt Exemplo';
    const tituloLongo = 'Resultados dos questionários aplicados e liberados '
        'para a paciente neste ciclo';
    final log = <String>[];
    SharedPreferences.setMockInitialValues({
      'coach_seen_tour_home_psicologo': true,
    });
    final erros = <FlutterErrorDetails>[];
    final original = FlutterError.onError;
    FlutterError.onError = erros.add;
    addTearDown(() => FlutterError.onError = original);
    t.view.physicalSize = const Size(1024, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(psiApp(
      psiRouter('/psychologist/patients/$_id',
          ficha: (_, s) => Scaffold(
                body: PatientContextHeader(
                  patientId: _id,
                  pageTitle: tituloLongo,
                  role: _psi,
                  actions: [
                    for (final a in ['Atualizar', 'Exportar PDF', 'Editar'])
                      PatientHeaderActionBtn(
                          label: a,
                          icon: Icons.edit_outlined,
                          onTap: () => log.add(a)),
                    PatientHeaderActionBtn(
                        label: 'Apresentar',
                        icon: Icons.slideshow,
                        inMenu: true,
                        onTap: () => log.add('Apresentar')),
                  ],
                ),
              )),
      completion: {_id: psiCompletion['p3']!},
      overrides: [
        demoModeProvider.overrideWith(_On.new),
        patientDetailProvider.overrideWith((ref, id) async =>
            const Patient(id: _id, fullName: nomeLongo, isActive: true)),
      ],
    ));
    for (var i = 0; i < 25; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    FlutterError.onError = original;
    for (final e in erros) {
      expect(e.exceptionAsString(),
          contains('ListTile background color or ink splashes may be invisible'),
          reason: 'erro inesperado: ${e.exceptionAsString()}');
    }
    expect(t.takeException(), isNull);
    // Nome e título cortados com reticências (1 linha), sem estouro.
    for (final f in [find.text(nomeLongo), find.byKey(const Key('trail_tela'))]) {
      expect(f, findsWidgets);
      expect(t.renderObject<RenderParagraph>(f.first).didExceedMaxLines, isTrue,
          reason: 'deveria truncar com reticências');
    }
    // Ações dentro da tela e tocáveis.
    final tela = const Rect.fromLTWH(0, 0, 1024, 900);
    for (final a in ['Atualizar', 'Exportar PDF', 'Editar']) {
      final k = find.byKey(Key('header_action_$a'));
      expect(k, findsOneWidget);
      final r = t.getRect(k);
      expect(tela.contains(r.topLeft) && tela.contains(r.bottomRight), isTrue,
          reason: '$a fora da tela: $r');
      await t.tap(k);
      await t.pump();
    }
    expect(log, ['Atualizar', 'Exportar PDF', 'Editar']);
    await t.tap(find.byKey(const Key('patient_header_menu')));
    await t.pumpAndSettle();
    await t.tap(find.text('Apresentar'));
    await t.pumpAndSettle();
    expect(log.last, 'Apresentar');
  });

  Future<void> abreComPsicologa(
      WidgetTester t, ProfileRole papel, String? psicologa) async {
    SharedPreferences.setMockInitialValues({
      'coach_seen_tour_home_psicologo': true,
    });
    t.view.physicalSize = const Size(1280, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(psiApp(
      psiRouter('/psychologist/patients/$_id',
          ficha: (_, s) => Scaffold(
                body: PatientContextHeader(
                    patientId: _id, pageTitle: 'Tela', role: papel),
              )),
      completion: {_id: psiCompletion['p3']!},
      overrides: [
        patientDetailProvider.overrideWith((ref, id) async => Patient(
            id: _id,
            fullName: 'Marina Exemplo',
            isActive: true,
            responsiblePsychologistName: psicologa)),
      ],
    ));
    for (var i = 0; i < 25; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('1280: paciente vê "Sua psicóloga: X" e não vê "Paciente ativo"',
      (t) async {
    await abreComPsicologa(t, ProfileRole.patient, 'Dra. Helena Exemplo');
    expect(find.text('Sua psicóloga: Dra. Helena Exemplo'), findsOneWidget);
    expect(find.textContaining('Paciente ativo'), findsNothing);
  });

  testWidgets('1280: paciente sem psicóloga: a linha some', (t) async {
    await abreComPsicologa(t, ProfileRole.patient, null);
    expect(find.byKey(const Key('header_sua_psicologa')), findsNothing);
    expect(find.textContaining('Sua psicóloga'), findsNothing);
    expect(find.textContaining('Paciente ativo'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('1280: psicóloga vê "Paciente ativo · X" como hoje', (t) async {
    await abreComPsicologa(t, _psi, 'Dra. Helena Exemplo');
    expect(find.text('Paciente ativo · Dra. Helena Exemplo'), findsOneWidget);
    expect(find.textContaining('Sua psicóloga'), findsNothing);
  });

  testWidgets('1280: psicóloga sem nome vê só "Paciente ativo"', (t) async {
    await abreComPsicologa(t, _psi, null);
    expect(find.text('Paciente ativo'), findsOneWidget);
  });

  Future<void> abreCelular(WidgetTester t, ProfileRole papel) async {
    SharedPreferences.setMockInitialValues({
      'coach_seen_tour_home_psicologo': true,
    });
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(psiApp(
      psiRouter('/psychologist/patients/$_id',
          ficha: (_, s) => Scaffold(
                body: PatientContextHeader(
                    patientId: _id, pageTitle: 'Tela', role: papel),
              )),
      completion: {_id: psiCompletion['p3']!},
      overrides: [
        patientDetailProvider.overrideWith((ref, id) async => const Patient(
            id: _id,
            fullName: 'Marina Exemplo',
            isActive: false,
            responsiblePsychologistName: 'Dra. Helena Exemplo')),
      ],
    ));
    for (var i = 0; i < 25; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('412: paciente vê só o chip "Sua psicóloga: X"', (t) async {
    await abreCelular(t, ProfileRole.patient);
    expect(find.text('Sua psicóloga: Dra. Helena Exemplo'), findsOneWidget);
    expect(find.text('Paciente inativo'), findsNothing);
    expect(find.text('Inativa'), findsNothing);
    expect(find.text('Dra. Helena Exemplo'), findsNothing);
  });

  testWidgets('412: psicóloga vê os chips de hoje', (t) async {
    await abreCelular(t, _psi);
    expect(find.text('Paciente inativo'), findsOneWidget);
    expect(find.text('Dra. Helena Exemplo'), findsOneWidget);
    expect(find.textContaining('Sua psicóloga'), findsNothing);
  });

  testWidgets('412: as ações continuam no cabeçalho do celular', (t) async {
    await abreComAcoes(t, const Size(412, 915), []);
    expect(find.byKey(const Key('patient_header_actions')), findsNothing);
    expect(find.byKey(const Key('patient_header_compact')), findsNothing);
  });

  testWidgets('1440: Conceitualização mostra PDF, Editar, Word e Apresentar',
      (t) async {
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const ctx = StaffMentalMapContext(role: _psi, patientId: 'p3');
    await t.pumpWidget(ProviderScope(
      overrides: [
        staffMentalMapProvider(ctx)
            .overrideWith((ref) async => MentalMapData.empty),
        caseConceptualizationProvider('p3')
            .overrideWith((ref) async => CaseConceptualization.empty()),
        initialAssessmentProvider(
                const InitialAssessmentContext(role: _psi, patientId: 'p3'))
            .overrideWith(
                (ref) async => const InitialAssessment(patientId: 'p3')),
        personalityIntegrationsProvider('p3').overrideWith((ref) async => []),
        personalityAssessmentsProvider('p3').overrideWith((ref) async => []),
      ],
      child: MaterialApp.router(
          routerConfig: GoRouter(routes: [
        GoRoute(
            path: '/',
            builder: (_, __) =>
                const CaseConceptualizationPage(role: _psi, patientId: 'p3')),
      ])),
    ));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('patient_header_compact')), findsOneWidget);
    expect(find.byKey(const Key('header_action_PDF')), findsOneWidget);
    expect(find.byKey(const Key('header_action_Editar')), findsOneWidget);
    await t.tap(find.byKey(const Key('patient_header_menu')));
    await t.pumpAndSettle();
    expect(find.text('Word'), findsOneWidget);
    expect(find.text('Apresentar'), findsOneWidget);
  });
}
