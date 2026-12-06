import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_spacing.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/patient_library/data/staff_library_repository.dart';
import 'package:terapia_esquema/features/patient_library/domain/library_work.dart';
import 'package:terapia_esquema/features/patient_library/domain/library_work_full.dart';
import 'package:terapia_esquema/features/patient_library/presentation/staff_library_catalog_page.dart';
import 'package:terapia_esquema/features/patient_library/presentation/staff_library_work_page.dart';
import 'package:terapia_esquema/features/patient_library/providers/staff_library_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/psychoeducation/domain/exercise_definition.dart';
import 'package:terapia_esquema/features/psychoeducation/domain/psychoeducation_module.dart';
import 'package:terapia_esquema/features/psychoeducation/presentation/psychoeducation_exercise_page.dart';
import 'package:terapia_esquema/features/psychoeducation/providers/psychoeducation_providers.dart';

const _pid = 'pat';

LibraryWorkFull _work(int i, {String type = 'Filme'}) => LibraryWorkFull(
      id: 'w$i',
      displayTitle: 'Obra Exemplo $i',
      workType: type,
      year: 2015 + i,
      intensity: 'Alta',
      primarySchema: 'Abandono/Instabilidade',
      synopsis: 'Sinopse fictícia $i.',
      psychologist: const LibraryPsychologistLayer(
        whenToIndicate: ['Quando for relevante (fictício).'],
        objectives: ['Objetivo fictício.'],
        observationFocus: ['Foco fictício.'],
        emotionalMobilizations: ['tristeza'],
        schemaModes: ['Criança Vulnerável'],
        clinicalCautions: ['Cuidado fictício.'],
        sessionInterventions: ['Intervenção fictícia.'],
        sessionQuestions: ['Pergunta fictícia?'],
        clinicalNote: 'Nota clínica fictícia.',
      ),
      patientLayer: const LibraryPatientLayer(
        before: 'Texto fictício antes.',
        after: [LibraryQuestion(question: 'Pergunta?')],
      ),
    );

/// Repositório falso: guarda as indicações e pode falhar em obras escolhidas.
class _Repo implements StaffLibraryRepository {
  _Repo(this.works, {Set<String>? indicated, this.failIds = const {}})
      : indicated = {...?indicated};

  final List<LibraryWorkFull> works;
  final Set<String> indicated;
  Set<String> failIds;

  /// Leitura das indicações: segura até o completer terminar / falha N vezes.
  Completer<void>? gate;
  int failReads = 0;
  int reads = 0;
  final calls = <Map<String, String?>>[];

  @override
  Future<List<LibraryWorkFull>> listWorks(
          {String? schema, String? query}) async =>
      works;

  @override
  Future<List<String>> listSchemas() async => ['Abandono/Instabilidade'];

  @override
  Future<LibraryWorkFull?> getWork(String id) async =>
      works.where((w) => w.id == id).firstOrNull;

  @override
  Future<Set<String>> listIndicatedWorkIds(String patientId) async {
    reads++;
    if (gate != null) await gate!.future;
    if (failReads > 0) {
      failReads--;
      throw Exception('leitura fictícia falhou');
    }
    return {...indicated};
  }

  @override
  Future<void> indicateWork({
    required String patientId,
    required String workId,
    String? objective,
    String? scope,
  }) async {
    calls.add({'work': workId, 'objective': objective, 'scope': scope});
    if (failIds.contains(workId)) throw Exception('falha fictícia');
    indicated.add(workId);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _settle(WidgetTester t, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  required _Repo repo,
  Size size = const Size(412, 860),
  double scale = 1.0,
  bool reduce = false,
  List<Override> extra = const [],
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
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => page),
    GoRoute(
        path: '/psychologist/patients/:pid/library/:wid',
        builder: (_, s) => Scaffold(body: Text('FICHA ${s.pathParameters['wid']}'))),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      staffLibraryRepositoryProvider.overrideWithValue(repo),
      patientDetailProvider(_pid).overrideWith((ref) async =>
          const Patient(id: _pid, fullName: 'Marina Exemplo')),
      patientsDataCompletionProvider.overrideWith((ref) async => const {}),
      ...extra,
    ],
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: router,
    ),
  ));
  await _settle(tester);
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first);
  await _settle(t, 4);
}

const _catalogPage = StaffLibraryCatalogPage(
    role: ProfileRole.psychologist, patientId: _pid);

Finder _sel(String id) => find.byKey(ValueKey('select-$id'));

void main() {
  setUpAll(() async {
    for (final f in ['Regular', 'Bold']) {
      await ui.loadFontFromList(
          File('assets/fonts/Poppins-$f.ttf').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  group('catálogo: seleção e indicação em lote', () {
    final works = [for (var i = 1; i <= 4; i++) _work(i)];

    testWidgets('obra já indicada mostra "Indicado" e não pode ser marcada',
        (tester) async {
      final repo = _Repo(works, indicated: {'w2'});
      await _pump(tester, _catalogPage, repo: repo);
      expect(find.text('Indicado'), findsOneWidget);
      await _tap(tester, _sel('w2'));
      expect(find.textContaining('selecionada'), findsNothing);
      await _tap(tester, _sel('w1'));
      expect(find.text('1 selecionada'), findsOneWidget);
    });

    testWidgets('indicar várias: uma chamada por obra, marca e limpa a seleção',
        (tester) async {
      final repo = _Repo(works);
      await _pump(tester, _catalogPage, repo: repo);
      await _tap(tester, _sel('w1'));
      await _tap(tester, _sel('w3'));
      expect(find.text('2 selecionadas'), findsOneWidget);
      await _tap(tester, find.text('Indicar ao paciente'));
      expect(find.text('Indicar 2 obras'), findsOneWidget);
      await _tap(tester, find.text('Confirmar indicação'));
      expect(repo.calls.map((c) => c['work']), ['w1', 'w3']);
      expect(repo.calls.every((c) => c['scope'] == 'Filme completo'), isTrue);
      expect(find.text('Indicado'), findsNWidgets(2));
      expect(find.textContaining('selecionada'), findsNothing);
      expect(find.text('2 obras indicadas ao paciente.'), findsOneWidget);
    });

    testWidgets('falha em uma: diz qual, não marca, e tenta de novo só ela',
        (tester) async {
      final repo = _Repo(works, failIds: {'w3'});
      await _pump(tester, _catalogPage, repo: repo);
      await _tap(tester, _sel('w1'));
      await _tap(tester, _sel('w3'));
      await _tap(tester, find.text('Indicar ao paciente'));
      await _tap(tester, find.text('Confirmar indicação'));
      expect(find.textContaining('Não foi possível indicar: Obra Exemplo 3'),
          findsOneWidget);
      expect(find.text('Tentar novamente (1)'), findsOneWidget);
      // Só a que deu certo está indicada; a que falhou segue sem a marca.
      expect(find.text('Indicado'), findsOneWidget);
      expect(repo.indicated, {'w1'});

      repo.failIds = {};
      await _tap(tester, find.text('Tentar novamente (1)'));
      expect(repo.calls.map((c) => c['work']), ['w1', 'w3', 'w3']);
      expect(repo.indicated, {'w1', 'w3'});
      expect(find.text('Indicado'), findsNWidgets(2));
    });

    testWidgets('carregando as indicações: lista visível, caixas desabilitadas',
        (tester) async {
      final repo = _Repo(works)..gate = Completer<void>();
      await _pump(tester, _catalogPage, repo: repo);
      expect(find.text('Obra Exemplo 1'), findsOneWidget);
      await _tap(tester, _sel('w1'));
      expect(find.textContaining('selecionada'), findsNothing);
      expect(find.text('Indicar ao paciente'), findsNothing);
      expect(find.text('Não foi possível conferir as indicações'), findsNothing);

      repo.gate!.complete();
      await _settle(tester);
      await _tap(tester, _sel('w1'));
      expect(find.text('1 selecionada'), findsOneWidget);
    });

    testWidgets('leitura falhou: aviso, seleção desabilitada e tentar de novo',
        (tester) async {
      final repo = _Repo(works, indicated: {'w2'})..failReads = 1;
      await _pump(tester, _catalogPage, repo: repo);
      expect(find.text('Não foi possível conferir as indicações'),
          findsOneWidget);
      expect(find.text('Obra Exemplo 1'), findsOneWidget);
      await _tap(tester, _sel('w1'));
      expect(find.textContaining('selecionada'), findsNothing);
      expect(find.text('Indicado'), findsNothing);

      await _tap(tester, find.text('Tentar novamente'));
      expect(repo.reads, 2);
      expect(find.text('Não foi possível conferir as indicações'),
          findsNothing);
      expect(find.text('Indicado'), findsOneWidget);
      await _tap(tester, _sel('w1'));
      expect(find.text('1 selecionada'), findsOneWidget);
    });

    testWidgets('web 1280: com a leitura falhando, o painel não indica',
        (tester) async {
      final repo = _Repo(works)..failReads = 1;
      await _pump(tester, _catalogPage,
          repo: repo, size: const Size(1280, 800));
      expect(find.text('Não foi possível conferir as indicações'),
          findsOneWidget);
      await _tap(tester, _sel('w1'));
      expect(find.text('Nenhuma obra selecionada'), findsOneWidget);
      final btn = tester.widget<FilledButton>(find.ancestor(
          of: find.text('Indicar ao paciente'),
          matching: find.byType(FilledButton)));
      expect(btn.onPressed, isNull);
    });

    testWidgets('toque na obra abre a ficha (celular)', (tester) async {
      await _pump(tester, _catalogPage, repo: _Repo(works));
      await _tap(tester, find.text('Obra Exemplo 2'));
      expect(find.text('FICHA w2'), findsOneWidget);
    });

    testWidgets('web 1280: painel da obra, contagem e botão de indicar',
        (tester) async {
      final repo = _Repo(works);
      await _pump(tester, _catalogPage,
          repo: repo, size: const Size(1280, 800));
      expect(find.text('Ver ficha da obra'), findsOneWidget);
      expect(find.text('Nenhuma obra selecionada'), findsOneWidget);
      await _tap(tester, find.text('Obra Exemplo 3'));
      expect(find.text('Sinopse fictícia 3.'), findsWidgets);
      await _tap(tester, _sel('w3'));
      expect(find.text('1 selecionada'), findsOneWidget);
      await _tap(tester, find.text('Indicar ao paciente'));
      expect(find.text('Indicar 1 obra'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final c in {
      '360 × 1,3': (const Size(360, 780), 1.3),
      '412': (const Size(412, 860), 1.0),
      'web 1280': (const Size(1280, 800), 1.0),
    }.entries) {
      testWidgets('sem estouro em ${c.key}', (tester) async {
        await _pump(tester, _catalogPage,
            repo: _Repo(works, indicated: {'w2'}),
            size: c.value.$1,
            scale: c.value.$2);
        await _tap(tester, _sel('w1'));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('ficha da obra', () {
    final repo = _Repo([_work(1)]);
    const page = StaffLibraryWorkPage(
        role: ProfileRole.psychologist, patientId: _pid, workId: 'w1');

    testWidgets('alerta no topo e seções recolhíveis com os blocos de hoje',
        (tester) async {
      await _pump(tester, page, repo: repo);
      expect(find.text('Cuidados clínicos e alertas'), findsOneWidget);
      expect(find.text('Cuidado fictício.'), findsOneWidget);
      // Indicação aberta; as outras recolhidas.
      expect(find.text('Sinopse clínica'), findsOneWidget);
      expect(find.text('Quando indicar'), findsOneWidget);
      expect(find.text('Objetivos terapêuticos'), findsOneWidget);
      expect(find.text('Focos de observação'), findsNothing);
      expect(find.text('Intervenções sugeridas'), findsNothing);

      await _tap(tester, find.text('O que observar'));
      expect(find.text('Focos de observação'), findsOneWidget);
      expect(find.text('Mobilizações emocionais'), findsOneWidget);
      expect(find.text('Modos ativados'), findsOneWidget);
      await _tap(tester, find.text('Em sessão'));
      expect(find.text('Intervenções sugeridas'), findsOneWidget);
      expect(find.text('Perguntas para sessão'), findsOneWidget);
      expect(find.text('Observação clínica'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await _settle(tester, 2);
      await _tap(tester, find.text('O que o paciente verá'));
      expect(find.text('Antes de assistir'), findsOneWidget);
      // Recolhe de novo.
      await tester.drag(find.byType(ListView), const Offset(0, 2000));
      await _settle(tester, 2);
      await _tap(tester, find.text('Indicação'));
      expect(find.text('Quando indicar'), findsNothing);
      expect(find.text('Indicar ao paciente'), findsOneWidget);
    });

    testWidgets('sem alerta quando não há cuidados', (tester) async {
      final r = _Repo([
        const LibraryWorkFull(
            id: 'w1', displayTitle: 'Sem cuidados', workType: 'Filme'),
      ]);
      await _pump(tester, page, repo: r);
      expect(find.text('Cuidados clínicos e alertas'), findsNothing);
    });

    for (final c in {
      '360 × 1,3 (reduzir movimento)': (const Size(360, 780), 1.3, true),
      '412': (const Size(412, 860), 1.0, false),
      'web 1280': (const Size(1280, 800), 1.0, false),
    }.entries) {
      testWidgets('sem estouro em ${c.key}', (tester) async {
        await _pump(tester, page,
            repo: repo,
            size: c.value.$1,
            scale: c.value.$2,
            reduce: c.value.$3);
        await _tap(tester, find.text('O que observar'));
        await _tap(tester, find.text('Em sessão'));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('exercício: uma etapa por página', () {
    final module = PsychoeducationModule(
        id: 'm13', number: 13, stage: 'Praticar', title: 'Módulo fictício');
    Widget page() => PsychoeducationExercisePage(module: module);
    final cap = _CapSave();

    List<Override> over() => [
          exerciseSaveProvider.overrideWith(() => cap),
        ];

    testWidgets('etapas, resposta preservada ao voltar e salvar como hoje',
        (tester) async {
      cap.saved.clear();
      await _pump(tester, page(), repo: _Repo(const []), extra: over());
      expect(find.text('Etapa 1 de 4'), findsOneWidget);
      expect(find.bySemanticsLabel('Página 1 de 5'), findsOneWidget);
      expect(find.text('Salvar exercício'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'minha resposta');
      await tester.pump();
      // Marca uma opção de múltipla escolha (alvo de 48 px).
      final tile = find.text('Família');
      await _tap(tester, tile);
      expect(tester.getSize(find.ancestor(of: tile, matching: find.byType(InkWell)).first).height,
          greaterThanOrEqualTo(48));

      await _tap(tester, find.text('Avançar'));
      expect(find.text('Etapa 2 de 4'), findsOneWidget);
      expect(find.text('minha resposta'), findsNothing);
      await _tap(tester, find.text('Voltar'));
      expect(find.text('Etapa 1 de 4'), findsOneWidget);
      expect(find.text('minha resposta'), findsOneWidget);

      for (var i = 0; i < 4; i++) {
        await _tap(tester, find.text('Avançar'));
      }
      expect(find.text('Fechamento'), findsOneWidget);
      expect(find.text('Como foi realizar este exercício?'), findsOneWidget);
      await _tap(tester, find.text('Sim'));
      await _tap(tester, find.text('Salvar exercício'));

      expect(cap.saved, hasLength(1));
      final s = cap.saved.single;
      expect(s.responses['s1_situation'], 'minha resposta');
      expect(s.responses['s1_areas'], ['Família']);
      expect(s.wantsToTalk, true);
      expect(find.text('Exercício salvo!'), findsOneWidget);
    });

    testWidgets('web: a barra inferior tem a largura exata da coluna central',
        (tester) async {
      await _pump(tester, page(),
          repo: _Repo(const []), size: const Size(1280, 800), extra: over());
      // Coluna dos cards: o campo de texto está a AppSpacing.lg (recuo do card) dentro
      // dela; a barra deve ir de borda a borda da mesma coluna.
      final field = tester.getRect(find.byType(TextField).first);
      final label = tester.getRect(find.text('Etapa 1 de 4'));
      final button = tester.getRect(find.byType(FilledButton).first);
      expect(label.left, closeTo(field.left - AppSpacing.lg, 0.5));
      expect(button.right, closeTo(field.right + AppSpacing.lg, 0.5));
    });

    for (final c in {
      '360 × 1,3': (const Size(360, 780), 1.3),
      '412': (const Size(412, 860), 1.0),
      'web 1280': (const Size(1280, 800), 1.0),
    }.entries) {
      testWidgets('sem estouro em ${c.key} (todas as etapas)', (tester) async {
        await _pump(tester, page(),
            repo: _Repo(const []),
            size: c.value.$1,
            scale: c.value.$2,
            extra: over());
        for (var i = 0; i < 4; i++) {
          expect(tester.takeException(), isNull);
          await _tap(tester, find.text('Avançar'));
        }
        expect(tester.takeException(), isNull);
        expect(find.text('Salvar exercício'), findsOneWidget);
      });
    }
  });
}

class _Saved {
  _Saved(this.responses, this.difficultyScale, this.wantsToTalk);
  final Map<String, dynamic> responses;
  final String? difficultyScale;
  final bool? wantsToTalk;
}

class _CapSave extends ExerciseSaveNotifier {
  final saved = <_Saved>[];

  @override
  Future<ExerciseResponse?> build(String arg) async => null;

  @override
  Future<void> save({
    required Map<String, dynamic> responses,
    String? difficultyScale,
    bool? wantsToTalk,
  }) async {
    saved.add(_Saved(responses, difficultyScale, wantsToTalk));
  }
}
