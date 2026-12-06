import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/patient_library/domain/library_content_builder.dart';
import 'package:terapia_esquema/features/patient_library/domain/library_indication.dart';
import 'package:terapia_esquema/features/patient_library/domain/library_work.dart';
import 'package:terapia_esquema/features/patient_library/presentation/patient_library_hub_page.dart';
import 'package:terapia_esquema/features/patient_library/providers/patient_library_providers.dart';
import 'package:terapia_esquema/features/psychoeducation/domain/psychoeducation_module.dart';
import 'package:terapia_esquema/features/psychoeducation/presentation/psychoeducation_journey_page.dart';
import 'package:terapia_esquema/features/psychoeducation/presentation/psychoeducation_module_page.dart';
import 'package:terapia_esquema/features/psychoeducation/providers/psychoeducation_providers.dart';

LibraryIndication _ind(int i, String status) => LibraryIndication(
      id: 'i$i',
      status: status,
      work: LibraryWork(
        id: 'w$i',
        displayTitle: 'Obra Exemplo $i',
        workType: 'Filme',
      ),
    );

PsychoeducationModule _mod(int n, String stage, String title,
        {int cards = 2, String? closing = 'Fechamento fictício.'}) =>
    PsychoeducationModule(
      id: 'm$n',
      number: n,
      stage: stage,
      title: title,
      presentation: 'Apresentação fictícia.',
      closing: closing,
      cards: [
        for (var i = 0; i < cards; i++)
          PsychoeducationCard(
            title: 'Card ${i + 1}',
            patientText: 'Texto fictício do card ${i + 1}.',
            reflection: i == 0 ? 'Reflexão fictícia?' : null,
          ),
      ],
    );

final _modules = [
  _mod(1, 'Conhecer', 'Primeiro módulo'),
  _mod(2, 'Conhecer', 'Segundo módulo'),
  _mod(5, 'Compreender', 'Quinto módulo'),
  _mod(9, 'Transformar', 'Nono módulo', cards: 3),
];

Future<List<String>> _pump(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(412, 860),
  double scale = 1.0,
  bool reduce = false,
  List<LibraryIndication> list = const [],
  List<PsychoeducationModule>? modules,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  if (reduce) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  final pushed = <String>[];
  Widget stub(GoRouterState s) {
    pushed.add(s.uri.toString());
    return Scaffold(body: Text('ROTA ${s.uri}'));
  }

  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => page),
    GoRoute(path: '/patient/library-stream/:id', builder: (_, s) => stub(s)),
    GoRoute(path: '/patient/psychoeducation', builder: (_, s) => stub(s)),
    GoRoute(path: '/patient/psychoeducation/:id', builder: (_, s) => stub(s)),
    GoRoute(path: '/m/:id', builder: (_, s) => stub(s)),
    GoRoute(path: '/patient/therapy-resources', builder: (_, s) => stub(s)),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      myLibraryContentProvider
          .overrideWith((ref) async => buildLibraryContent(list)),
      psychoeducationJourneyProvider
          .overrideWith((ref) async => modules ?? _modules),
    ],
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: router,
    ),
  ));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  return pushed;
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first);
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  setUpAll(() async {
    for (final f in ['Regular', 'Bold']) {
      await ui.loadFontFromList(
          File('assets/fonts/Poppins-$f.ttf').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  group('hub da Biblioteca', () {
    testWidgets('com filme em andamento: continuar, contagens reais e entradas',
        (tester) async {
      final pushed = await _pump(tester, const PatientLibraryHubPage(),
          list: [_ind(1, 'Em andamento'), _ind(2, 'Indicado'), _ind(3, 'Assistido')]);
      expect(find.text('CONTINUAR DE ONDE PAROU'), findsOneWidget);
      expect(find.text('Obra Exemplo 1'), findsWidgets);
      expect(find.text('Psicoeducação'), findsOneWidget);
      expect(find.text('4 módulos · 3 etapas'), findsOneWidget);
      expect(find.text('3 indicações do seu psicólogo'), findsOneWidget);
      expect(find.text('Meus recursos'), findsOneWidget);
      expect(find.text('Continue assistindo'), findsOneWidget);
      // O banco não guarda progresso por módulo: nada disso aparece.
      expect(find.textContaining('concluído'), findsNothing);
      expect(find.textContaining('2 de 5'), findsNothing);

      await _tap(tester, find.text('Continuar'));
      expect(pushed.last, '/patient/library-stream/i1');
    });

    testWidgets('sem filme em andamento não mostra "continuar"',
        (tester) async {
      await _pump(tester, const PatientLibraryHubPage(),
          list: [_ind(2, 'Indicado')]);
      expect(find.text('CONTINUAR DE ONDE PAROU'), findsNothing);
      expect(find.text('Continue assistindo'), findsNothing);
      expect(find.text('1 indicação do seu psicólogo'), findsOneWidget);
    });

    testWidgets('sem indicações: texto neutro e entradas continuam',
        (tester) async {
      await _pump(tester, const PatientLibraryHubPage());
      expect(find.text('Nenhuma indicação ainda'), findsOneWidget);
      expect(find.text('Psicoeducação'), findsOneWidget);
    });

    testWidgets('toque em Psicoeducação abre a jornada', (tester) async {
      final pushed = await _pump(tester, const PatientLibraryHubPage());
      await _tap(tester, find.text('Psicoeducação'));
      expect(pushed.last, '/patient/psychoeducation');
    });

    for (final c in {
      '360 × 1,3': (const Size(360, 780), 1.3),
      '412': (const Size(412, 860), 1.0),
      'web 1280': (const Size(1280, 800), 1.0),
    }.entries) {
      testWidgets('sem estouro em ${c.key}', (tester) async {
        await _pump(tester, const PatientLibraryHubPage(),
            size: c.value.$1,
            scale: c.value.$2,
            list: [_ind(1, 'Em andamento'), _ind(2, 'Indicado')]);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('jornada de psicoeducação', () {
    Widget journey({bool staff = false}) => PsychoeducationJourneyPage(
        moduleRouteBuilder: (id) => '/m/$id', staffView: staff);

    testWidgets('contagens vêm dos módulos; sem concluído/em andamento',
        (tester) async {
      await _pump(tester, journey());
      expect(find.text('Sua Jornada de Autoconhecimento'), findsOneWidget);
      expect(find.text('4 módulos'), findsOneWidget);
      expect(find.text('3 etapas'), findsOneWidget);
      expect(find.text('2 módulos'), findsOneWidget); // etapa Conhecer
      expect(find.text('3 cards'), findsOneWidget);
      expect(find.text('Concluído'), findsNothing);
      expect(find.text('Em andamento'), findsNothing);
      expect(find.textContaining('de 5'), findsNothing);
      expect(find.textContaining('19 módulos'), findsNothing);
    });

    testWidgets('linha de módulo abre o módulo', (tester) async {
      final pushed = await _pump(tester, journey());
      await _tap(tester, find.text('Quinto módulo'));
      expect(pushed.last, '/m/m5');
    });

    testWidgets('lado da psicóloga usa o mesmo layout', (tester) async {
      await _pump(tester, journey(staff: true));
      expect(find.text('Biblioteca de Psicoeducação'), findsOneWidget);
      expect(find.text('Primeiro módulo'), findsOneWidget);
    });

    for (final c in {
      '360 × 1,3': (const Size(360, 780), 1.3),
      '412': (const Size(412, 860), 1.0),
      'web 1280': (const Size(1280, 800), 1.0),
    }.entries) {
      testWidgets('sem estouro em ${c.key}', (tester) async {
        await _pump(tester, journey(), size: c.value.$1, scale: c.value.$2);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('leitor do módulo', () {
    Future<void> jumpTo(WidgetTester t, int page) async {
      final pv = t.widget<PageView>(find.byType(PageView));
      pv.controller!.jumpToPage(page);
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 250));
      }
    }

    testWidgets('progresso em segmentos e texto em 17', (tester) async {
      await _pump(tester, const PsychoeducationModulePage(moduleId: 'm5'));
      expect(find.bySemanticsLabel('Página 1 de 4'), findsOneWidget);
      await jumpTo(tester, 1);
      expect(find.bySemanticsLabel('Página 2 de 4'), findsOneWidget);
      expect(find.text('CARD 1 DE 2'), findsOneWidget);
      final txt = tester.widget<Text>(find.text('Texto fictício do card 1.'));
      expect(txt.style?.fontSize, 17);
      expect(find.text('Reflexão'), findsOneWidget);
      expect(find.text('Voltar'), findsOneWidget);
      expect(find.text('Avançar'), findsOneWidget);
    });

    testWidgets('fechamento: celebração, "A seguir" e abertura do próximo',
        (tester) async {
      final pushed =
          await _pump(tester, const PsychoeducationModulePage(moduleId: 'm5'));
      await jumpTo(tester, 3);
      expect(find.text('Módulo concluído'), findsOneWidget);
      expect(find.text('Fechamento fictício.'), findsOneWidget);
      expect(find.text('A seguir'), findsOneWidget);
      expect(find.text('Nono módulo'), findsOneWidget);
      expect(find.text('Concluir'), findsOneWidget);
      await _tap(tester, find.text('Nono módulo'));
      expect(pushed.last, '/patient/psychoeducation/m9');
    });

    testWidgets('web: conteúdo e barra limitados a 720 px, centralizados',
        (tester) async {
      await _pump(tester, const PsychoeducationModulePage(moduleId: 'm5'),
          size: const Size(1280, 800));
      await jumpTo(tester, 1);
      final card = tester.getRect(find.text('CARD 1 DE 2'));
      expect(card.left, greaterThan(280));
      final avancar = tester.getRect(find.text('Avançar'));
      final voltar = tester.getRect(find.text('Voltar'));
      expect(voltar.left, greaterThan(280));
      expect(avancar.right, lessThan(1000));
      await jumpTo(tester, 3);
      final fim = tester.getRect(find.text('Módulo concluído'));
      expect((fim.center.dx - 640).abs(), lessThan(2));
    });

    testWidgets('último módulo não tem "A seguir"', (tester) async {
      await _pump(tester, const PsychoeducationModulePage(moduleId: 'm9'));
      await jumpTo(tester, 4);
      expect(find.text('Módulo concluído'), findsOneWidget);
      expect(find.text('A seguir'), findsNothing);
    });

    testWidgets('com reduzir movimento a celebração já aparece pronta',
        (tester) async {
      await _pump(tester, const PsychoeducationModulePage(moduleId: 'm5'),
          reduce: true);
      await jumpTo(tester, 3);
      expect(find.text('Módulo concluído'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final c in {
      '360 × 1,3': (const Size(360, 780), 1.3),
      '412': (const Size(412, 860), 1.0),
      'web 1280': (const Size(1280, 800), 1.0),
    }.entries) {
      testWidgets('sem estouro em ${c.key} (card e fechamento)', (tester) async {
        await _pump(tester, const PsychoeducationModulePage(moduleId: 'm5'),
            size: c.value.$1, scale: c.value.$2);
        await jumpTo(tester, 1);
        expect(tester.takeException(), isNull);
        await jumpTo(tester, 3);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
