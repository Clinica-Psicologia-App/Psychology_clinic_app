import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/patient_library/data/patient_library_repository.dart';
import 'package:terapia_esquema/features/patient_library/domain/library_content.dart';
import 'package:terapia_esquema/features/patient_library/domain/library_content_builder.dart';
import 'package:terapia_esquema/features/patient_library/domain/library_indication.dart';
import 'package:terapia_esquema/features/patient_library/domain/library_work.dart';
import 'package:terapia_esquema/features/patient_library/presentation/patient_library_page.dart';
import 'package:terapia_esquema/features/patient_library/presentation/patient_library_work_page.dart';
import 'package:terapia_esquema/features/patient_library/presentation/widgets/library_cine_bar.dart';
import 'package:terapia_esquema/features/patient_library/providers/patient_library_providers.dart';

const _layer = LibraryPatientLayer(
  before: 'Texto fictício antes.',
  during: ['Observe isto (fictício).'],
  after: [
    LibraryQuestion(question: 'Pergunta fictícia?'),
    LibraryQuestion(
        question: 'Qual foi a intensidade da ativação emocional?',
        fieldType: 'Escala de intensidade da ativação emocional: 0 a 10.'),
  ],
);

LibraryIndication _ind(int i, String type, String status,
        {int? activation, String intensity = 'Alta'}) =>
    LibraryIndication(
      id: 'i$i',
      status: status,
      activation: activation,
      work: LibraryWork(
        id: 'w$i',
        displayTitle: 'Obra Exemplo $i',
        workType: type,
        year: 2020,
        intensity: intensity,
        patientLayer: _layer,
      ),
    );

class _Repo implements PatientLibraryRepository {
  _Repo(this.list);
  final List<LibraryIndication> list;
  final updates = <Map<String, Object?>>[];

  @override
  Future<List<LibraryIndication>> getMyLibrary() async => list;

  @override
  Future<void> updateMyIndication({
    required String indicationId,
    String? status,
    DateTime? watchedAt,
    int? activation,
    bool? shareResponses,
    Map<String, dynamic>? patientResponses,
  }) async {
    updates.add({
      'status': status,
      'activation': activation,
      'share': shareResponses,
      'watchedAt': watchedAt,
      'responses': patientResponses,
    });
  }
}

final _all = [
  _ind(1, 'Filme', 'Indicado'),
  _ind(2, 'Filme', 'Em andamento'),
  _ind(3, 'Série', 'Em andamento'),
  _ind(4, 'Filme', 'Assistido'),
  _ind(5, 'Minissérie', 'Sugerido'),
];

Future<_Repo> _pump(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(412, 860),
  double scale = 1.0,
  bool reduce = false,
  List<LibraryIndication>? list,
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
  final repo = _Repo(list ?? _all);
  final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, __) => page)]);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [patientLibraryRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: router,
    ),
  ));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  return repo;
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

  group('prateleiras (builder)', () {
    test('ordem e conteúdo: Continue, Indicados, Filmes, Séries, Já assistidos',
        () {
      final c = buildLibraryContent(_all)!;
      expect(c.rows.map((r) => r.title), [
        'Continue assistindo',
        'Indicados pelo seu psicólogo',
        'Filmes',
        'Séries',
        'Já assistidos',
      ]);
      final byTitle = {for (final r in c.rows) r.title: r};
      expect(byTitle['Filmes']!.items.length, 3);
      // Minissérie conta como série.
      expect(byTitle['Séries']!.items.length, 2);
      expect(byTitle['Já assistidos']!.items.length, 1);
      // Já assistido não volta em "Indicados".
      expect(byTitle['Indicados pelo seu psicólogo']!.items.length, 4);
    });

    test('cada tipo na sua prateleira: Filme em Filmes; Série, Minissérie e '
        'Episódio em Séries; tipo desconhecido em nenhuma das duas', () {
      List<String> titles(LibraryRow r) => [
            for (final i in r.items) i.title,
          ];
      final c = buildLibraryContent([
        _ind(1, 'Filme', 'Indicado'),
        _ind(2, 'Série', 'Indicado'),
        _ind(3, 'Minissérie', 'Indicado'),
        _ind(4, 'Episódio', 'Indicado'),
        _ind(5, 'Documentário', 'Indicado'),
      ])!;
      final by = {for (final r in c.rows) r.title: r};
      expect(titles(by['Filmes']!), ['Obra Exemplo 1']);
      expect(titles(by['Séries']!),
          ['Obra Exemplo 2', 'Obra Exemplo 3', 'Obra Exemplo 4']);
      // O tipo desconhecido continua visível em "Indicados".
      expect(titles(by['Indicados pelo seu psicólogo']!).length, 5);
      expect(titles(by['Indicados pelo seu psicólogo']!),
          contains('Obra Exemplo 5'));
    });

    test('Filmes e Séries só aparecem quando há obras do tipo', () {
      final c = buildLibraryContent([_ind(1, 'Filme', 'Indicado')])!;
      expect(c.rows.map((r) => r.title),
          ['Indicados pelo seu psicólogo', 'Filmes']);
    });
  });

  group('lista (celular)', () {
    testWidgets('destaque, botões, NOVO e cabeçalho que fica sólido ao rolar',
        (tester) async {
      await _pump(tester, const PatientLibraryPage());
      expect(find.text('Assistir').hitTestable(), findsOneWidget);
      expect(find.text('Detalhes').hitTestable(), findsOneWidget);
      expect(find.text('Filmes e séries'), findsOneWidget);
      expect(tester.widget<LibraryCineBar>(find.byType(LibraryCineBar)).solid,
          isFalse);
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<LibraryCineBar>(find.byType(LibraryCineBar)).solid,
          isTrue);
      expect(find.text('NOVO'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('360 com texto 1,3: sem estouro e botões alcançáveis',
        (tester) async {
      await _pump(tester, const PatientLibraryPage(),
          size: const Size(360, 760), scale: 1.3);
      expect(find.text('Assistir').hitTestable(), findsOneWidget);
      expect(find.text('Detalhes').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('com reduzir movimento: capas sem voo (sem Hero)',
        (tester) async {
      await _pump(tester, const PatientLibraryPage(), reduce: true);
      expect(find.byType(Hero), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a mesma obra em várias prateleiras não repete o Hero',
        (tester) async {
      await _pump(tester, const PatientLibraryPage());
      final tags = tester
          .widgetList<Hero>(find.byType(Hero))
          .map((h) => h.tag)
          .toList();
      expect(tags.toSet().length, tags.length);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('lista (web 1280): Continue assistindo à direita do destaque',
      (tester) async {
    await _pump(tester, const PatientLibraryPage(),
        size: const Size(1280, 800));
    final cont = tester.getTopLeft(find.text('Continue assistindo'));
    final watch = tester.getTopLeft(find.text('Assistir'));
    expect(cont.dx, greaterThan(watch.dx + 400));
    // Só uma vez (não repete como prateleira).
    expect(find.text('Continue assistindo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('obra', () {
    const page = PatientLibraryWorkPage(indicationId: 'i1');

    testWidgets('Antes aberto com alerta de intensidade; Depois fechado',
        (tester) async {
      await _pump(tester, page);
      expect(find.textContaining('intensidade alta'), findsOneWidget);
      expect(find.text('Vou assistir'), findsOneWidget);
      expect(find.text('Enviar respostas'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('"Vou assistir" marca em andamento e abre o Durante',
        (tester) async {
      final repo = await _pump(tester, page);
      await _tap(tester, find.text('Vou assistir'));
      expect(repo.updates.first['status'], 'Em andamento');
      expect(find.text('Observe isto (fictício).'), findsOneWidget);
    });

    testWidgets('alerta de intensidade só no Antes', (tester) async {
      await _pump(tester, page);
      await _tap(tester, find.text('Depois'));
      expect(find.textContaining('intensidade alta'), findsNothing);
      expect(find.text('Enviar respostas'), findsOneWidget);
    });

    for (final c in {6: false, 7: true, 9: true}.entries) {
      testWidgets('cuidado depois de assistir com ativação ${c.key}: ${c.value}',
          (tester) async {
        await _pump(tester, page,
            list: [_ind(1, 'Filme', 'Em andamento', activation: c.key)]);
        await _tap(tester, find.text('Depois'));
        expect(find.text('Percebi que mexeu bastante com você'),
            c.value ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('enviar respostas grava como antes (Assistido + ativação)',
        (tester) async {
      final repo = await _pump(tester, page,
          list: [_ind(1, 'Filme', 'Em andamento', activation: 5)]);
      await _tap(tester, find.text('Depois'));
      await tester.enterText(find.byType(TextField).first,
          'Minha resposta fictícia');
      await _tap(tester, find.byType(SwitchListTile));
      await _tap(tester, find.text('Enviar respostas'));
      final u = repo.updates.last;
      expect(u['status'], 'Assistido');
      expect(u['activation'], 5);
      // Como antes: respostas, compartilhar e data de hoje.
      expect(u['responses'], {'q0': 'Minha resposta fictícia'});
      expect(u['share'], isTrue);
      final at = u['watchedAt']! as DateTime;
      expect(DateTime.now().difference(at).inMinutes, lessThan(1));
    });

    for (final s in {
      '360 texto 1,3': (const Size(360, 760), 1.3),
      '412': (const Size(412, 860), 1.0),
      'web 1280': (const Size(1280, 800), 1.0),
    }.entries) {
      testWidgets('sem estouro: ${s.key}', (tester) async {
        await _pump(tester, page, size: s.value.$1, scale: s.value.$2);
        await _tap(tester, find.text('Depois'));
        expect(tester.takeException(), isNull);
        expect(find.text('Obra Exemplo 1'), findsWidgets);
      });
    }

    testWidgets('web: capa e etapas lado a lado (2 colunas)', (tester) async {
      await _pump(tester, page, size: const Size(1280, 800));
      final title = tester.getTopLeft(find.text('Obra Exemplo 1').first);
      final step = tester.getTopLeft(find.text('Antes de assistir'));
      expect(step.dx, greaterThan(title.dx + 400));
    });

    testWidgets('mobile: título no cabeçalho só depois de rolar',
        (tester) async {
      await _pump(tester, page);
      await _tap(tester, find.text('Depois'));
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(600);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<LibraryCineBar>(find.byType(LibraryCineBar)).solid,
          isTrue);
    });

    testWidgets('obra não encontrada mantém a mensagem', (tester) async {
      await _pump(tester, const PatientLibraryWorkPage(indicationId: 'zz'));
      expect(find.text('Obra não encontrada'), findsOneWidget);
    });
  });
}
