// Fluidez da troca de tela (F1): a ficha não é refeita no toque (P1), o
// conteúdo vem depois da troca (P2), nada entra animado junto com a tela (P3)
// e "Demandas" não é refeita a cada dado ou tecla (P5). Dados fictícios.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/healthy_resources/data/healthy_resources_repository.dart';
import 'package:terapia_esquema/features/healthy_resources/domain/healthy_resources.dart';
import 'package:terapia_esquema/features/healthy_resources/presentation/healthy_resources_route_helpers.dart';
import 'package:terapia_esquema/features/healthy_resources/providers/healthy_resources_providers.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/initial_assessment.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/initial_assessment_route_helpers.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/initial_assessment_providers.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/patient_history_providers.dart';
import 'package:terapia_esquema/features/life_story/domain/family_context.dart';
import 'package:terapia_esquema/features/life_story/domain/family_person.dart';
import 'package:terapia_esquema/features/life_story/presentation/genogram_panel_page.dart';
import 'package:terapia_esquema/features/life_story/presentation/life_story_routes.dart';
import 'package:terapia_esquema/features/life_story/providers/life_story_providers.dart';
import 'package:terapia_esquema/features/mental_map/domain/case_conceptualization.dart';
import 'package:terapia_esquema/features/mental_map/domain/demands_text_history.dart';
import 'package:terapia_esquema/features/mental_map/providers/case_conceptualization_providers.dart';
import 'package:terapia_esquema/features/patient_problems/domain/patient_problem.dart';
import 'package:terapia_esquema/features/patient_problems/domain/patient_problem_status.dart';
import 'package:terapia_esquema/features/patient_problems/providers/patient_problems_providers.dart';
import 'package:terapia_esquema/features/patients/presentation/patient_details_page.dart';
import 'package:terapia_esquema/features/patients/presentation/releases/releases_entry_card.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/future_modules_section.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/personality_assessment/providers/personality_assessment_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/questionnaires/providers/questionnaires_providers.dart';
import 'package:terapia_esquema/features/therapy_demands/presentation/therapy_demands_routes.dart';
import 'package:terapia_esquema/features/therapy_resources/providers/therapy_resources_providers.dart';
import 'package:terapia_esquema/shared/widgets/after_route_transition.dart';
import 'package:terapia_esquema/shared/widgets/app_header/app_header.dart';
import 'package:terapia_esquema/shared/widgets/app_motion.dart';
import 'package:terapia_esquema/shared/widgets/async_state_body.dart';
import 'package:terapia_esquema/shared/widgets/brand_loading.dart';
import 'package:terapia_esquema/shared/widgets/module_grid_card.dart';

import 'psychologist_desktop_fixtures.dart';

const _file = '/psychologist/patients/p3';
const _phone = Size(412, 915);

Future<T> _after<T>(int ms, T value) => ms == 0
    ? Future.value(value)
    : Future.delayed(Duration(milliseconds: ms), () => value);

const _assessment = InitialAssessment(patientId: 'p3');

const _case = CaseConceptualization(
  unmetNeeds: [],
  modeSequences: [],
  relationship: TherapeuticRelationship(),
  motivoInitial: 'Motivo fictício',
);

const _history = DemandsTextHistory({
  DemandsTextField.reasonsInitial: [
    TextRevision(
        text: 'Texto antigo fictício', savedAt: '2026-01-01T12:00:00Z'),
  ],
});

final _problem = PatientProblem(
  id: 'pr1',
  clinicId: 'c1',
  patientId: 'p3',
  title: 'Demanda fictícia',
  status: PatientProblemStatus.active,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class _Resources implements HealthyResourcesRepository {
  _Resources([this.delayMs = 0]);
  final int delayMs;
  HealthyResources? saved;

  @override
  Future<HealthyResources> fetch({required String patientId}) =>
      _after(delayMs, saved ?? HealthyResources.empty());

  @override
  Future<void> save({
    required String patientId,
    required HealthyResources data,
  }) async =>
      saved = data;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Setup {
  int patientLoads = 0;
  String occupation = 'Designer';
  int assessmentMs = 0;
  int assessmentFailures = 0;
  int assessmentLoads = 0;
  int familyMs = 0;
  int historyMs = 0;
  int problemsMs = 0;
  _Resources resources = _Resources();

  List<Override> get overrides => [
        patientDetailProvider.overrideWith((ref, id) async {
          patientLoads++;
          return psiMarina(occupation: occupation);
        }),
        patientVitalsProvider.overrideWith((ref, id) async => psiVitals),
        questionnairesListProvider
            .overrideWith((ref, ctx) async => psiCatalog()),
        patientAssignmentIdsProvider.overrideWith((ref, id) async => {'q1'}),
        questionnairePatientStatusProvider.overrideWith((ref, id) async => {}),
        staffTherapyBundleProvider
            .overrideWith((ref, ctx) => Completer<Never>().future),
        patientHistoryProvider
            .overrideWith((ref, ctx) => Completer<Never>().future),
        personalityAssessmentsProvider
            .overrideWith((ref, id) => Completer<Never>().future),
        initialAssessmentProvider.overrideWith((ref, ctx) async {
          assessmentLoads++;
          await _after(assessmentMs, null);
          if (assessmentFailures > 0) {
            assessmentFailures--;
            throw Exception('falha fictícia');
          }
          return _assessment;
        }),
        caseConceptualizationProvider.overrideWith((ref, id) async => _case),
        demandsTextHistoryProvider
            .overrideWith((ref, id) => _after(historyMs, _history)),
        staffPatientProblemsProvider
            .overrideWith((ref, ctx) => _after(problemsMs, [_problem])),
        familyForPatientProvider.overrideWith((ref, id) => _after(
            familyMs, const [FamilyPerson(id: 'f1', fullName: 'Pessoa F')])),
        familyContextForPatientProvider.overrideWith((ref, id) => _after(
            familyMs == 0 ? 0 : familyMs + 100,
            const FamilyContext(climateNote: 'Clima fictício'))),
        healthyResourcesRepositoryProvider.overrideWithValue(resources),
      ];
}

Future<GoRouter> _pump(
  WidgetTester tester,
  _Setup setup, {
  String location = _file,
  Size size = _phone,
  bool tourSeen = true,
}) async {
  SharedPreferences.setMockInitialValues({
    for (final id in const ['tour_ficha_paciente', 'tour_home_psicologo'])
      if (tourSeen) 'coach_seen_$id': true,
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  const role = ProfileRole.psychologist;
  final router = psiRouter(
    location,
    ficha: (_, state) => PatientDetailsPage(
        patientId: state.pathParameters['patientId']!, role: role),
    patientRoutes: [
      ...staffPatientInitialAssessmentRoutes(role: role),
      ...staffTherapyDemandsRoutes(role: role),
      ...staffHealthyResourcesRoutes(role: role),
      GoRoute(
        path: 'releases',
        builder: (_, __) => const Scaffold(body: Text('Tela de liberações')),
      ),
    ],
    outside: [
      GoRoute(
        path: LifeStoryRoutes.genogramPanelByPath,
        builder: (_, state) =>
            GenogramPanelPage(patientId: state.pathParameters['patientId']!),
      ),
    ],
  );
  await tester.pumpWidget(psiApp(router, overrides: setup.overrides));
  await _settle(tester);
  return router;
}

/// O início tem animação contínua: nada de pumpAndSettle.
Future<void> _settle(WidgetTester tester, [int steps = 20]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Os primeiros quadros de uma troca, parando no meio dela.
Future<void> _midway(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 7; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Os widgets reconstruídos enquanto [action] roda (o tipo é lido na hora:
/// o elemento pode sair da árvore depois).
Future<List<({String type, Element element})>> _rebuilds(
    Future<void> Function() action) async {
  final built = <({String type, Element element})>[];
  debugOnRebuildDirtyWidget = (element, _) =>
      built.add((type: '${element.widget.runtimeType}', element: element));
  try {
    await action();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return built;
}

Iterable<String> _types(List<({String type, Element element})> built) =>
    built.map((b) => b.type);

Finder _card(String title) => find.widgetWithText(ModuleGridCard, title);

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await _settle(tester, 5);
}

void main() {
  // A fonte padrão de teste é bem mais larga que a do app.
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      final file = File('assets/fonts/$f');
      if (file.existsSync()) {
        await ui.loadFontFromList(file.readAsBytesSync(),
            fontFamily: 'Poppins');
      }
    }
  });

  group('P1: a ficha não é refeita no toque', () {
    testWidgets('abrir um módulo e voltar não reconstrói a grade',
        (tester) async {
      final router = await _pump(tester, _Setup());
      await _reveal(tester, _card('Dados Iniciais'));
      const grid = {
        '_PatientDetailsBody',
        'FutureModulesSection',
        'ModuleGridCard'
      };

      final open = await _rebuilds(() async {
        await tester.tap(_card('Dados Iniciais'));
        await _settle(tester, 8);
      });
      expect(find.text('Salvar conceitualização'), findsOneWidget);
      expect(_types(open).toSet().intersection(grid), isEmpty);

      final back = await _rebuilds(() async {
        router.pop();
        await _settle(tester, 8);
      });
      expect(find.byType(FutureModulesSection), findsOneWidget);
      expect(_types(back).toSet().intersection(grid), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('abrir Liberações e voltar não reconstrói a ficha',
        (tester) async {
      final router = await _pump(tester, _Setup());
      final entry = find.byType(ReleasesEntryCard);
      await _reveal(tester, entry);
      final built = await _rebuilds(() async {
        await tester.tap(entry);
        await _settle(tester, 8);
        router.pop();
        await _settle(tester, 8);
      });
      expect(
        _types(built).toSet().intersection(
            const {'_PatientDetailsBody', 'FutureModulesSection'}),
        isEmpty,
      );
      expect(find.byType(FutureModulesSection), findsOneWidget);
    });

    testWidgets('os cartões não piscam desligados durante a troca',
        (tester) async {
      await _pump(tester, _Setup());
      await _reveal(tester, _card('Dados Iniciais'));
      await tester.tap(_card('Dados Iniciais'));
      await _midway(tester);
      expect(
        tester
            .widgetList<ModuleGridCard>(
                find.byType(ModuleGridCard, skipOffstage: false))
            .where((c) => !c.enabled),
        isEmpty,
      );
      await _settle(tester);
    });

    testWidgets('toque duplo abre uma vez, e o cartão volta a funcionar',
        (tester) async {
      final router = await _pump(tester, _Setup());
      await _reveal(tester, _card('Dados Iniciais'));
      final open =
          tester.widget<ModuleGridCard>(_card('Dados Iniciais')).onTap!;
      open();
      open();
      await _settle(tester, 8);
      router.pop();
      await _settle(tester, 8);
      // Um "voltar" bastou: só uma tela tinha sido aberta.
      expect(find.text('Salvar conceitualização'), findsNothing);
      await tester.tap(_card('Dados Iniciais'));
      await _settle(tester, 8);
      expect(find.text('Salvar conceitualização'), findsOneWidget);
    });

    testWidgets('a ficha guardada se atualiza quando o paciente muda',
        (tester) async {
      final setup = _Setup();
      await _pump(tester, setup);
      expect(find.textContaining('Designer'), findsWidgets);
      setup.occupation = 'Ocupação nova';
      ProviderScope.containerOf(tester.element(find.byType(PatientDetailsPage)))
          .invalidate(patientDetailProvider('p3'));
      await _settle(tester, 5);
      expect(setup.patientLoads, 2);
      final patient = tester
          .widget<FutureModulesSection>(find.byType(FutureModulesSection));
      expect(patient.patientId, 'p3');
      expect(find.textContaining('Designer'), findsNothing);
    });
  });

  group('P2: o conteúdo vem depois da troca', () {
    testWidgets('ficha: cabeçalho e esqueleto na troca, módulos depois',
        (tester) async {
      final router = await _pump(tester, _Setup(), location: '/psychologist');
      unawaited(router.push(_file));
      await _midway(tester);
      expect(find.byType(ScreenSkeleton), findsOneWidget);
      expect(
          find.byType(FutureModulesSection, skipOffstage: false), findsNothing);
      expect(find.text('Ficha do paciente'), findsOneWidget);
      final header = tester.element(find.text('Ficha do paciente'));
      await _settle(tester, 8);
      expect(find.byType(ScreenSkeleton), findsNothing);
      expect(find.byType(FutureModulesSection), findsOneWidget);
      expect(tester.element(find.text('Ficha do paciente')), same(header));
    });

    testWidgets('ficha: o tour só aparece com o conteúdo na tela',
        (tester) async {
      final router = await _pump(tester, _Setup(),
          location: '/psychologist', tourSeen: false);
      // Fecha o tour do início, se houver.
      if (find.text('Pular').evaluate().isNotEmpty) {
        await tester.tap(find.text('Pular'));
        await _settle(tester, 5);
      }
      unawaited(router.push(_file));
      await _midway(tester);
      expect(find.textContaining('ficha completa'), findsNothing);
      await _settle(tester, 10);
      expect(find.textContaining('ficha completa'), findsOneWidget);
      expect(find.byType(FutureModulesSection), findsOneWidget);
      await tester.tap(find.text('Pular'));
      await _settle(tester, 5);
    });

    testWidgets('módulo: sem carregador nem conteúdo no meio da troca',
        (tester) async {
      final router = await _pump(tester, _Setup()..assessmentMs = 60);
      unawaited(router.push('$_file/initial-assessment'));
      await _midway(tester);
      expect(find.byType(ScreenSkeleton), findsOneWidget);
      expect(find.byType(BrandLoader), findsNothing);
      expect(find.text('Salvar conceitualização'), findsNothing);
      await _settle(tester, 8);
      expect(find.text('Salvar conceitualização'), findsOneWidget);
      expect(find.byType(ScreenSkeleton), findsNothing);
    });

    testWidgets('módulo: o erro da troca aparece ao fim dela e dá para repetir',
        (tester) async {
      final setup = _Setup()
        ..assessmentMs = 60
        ..assessmentFailures = 1;
      final router = await _pump(tester, setup);
      unawaited(router.push('$_file/initial-assessment'));
      await _midway(tester);
      // A falha já chegou, com a tela ainda entrando.
      final loading =
          ProviderScope.containerOf(tester.element(find.byType(ScreenSkeleton)))
              .read(initialAssessmentProvider(const InitialAssessmentContext(
                  role: ProfileRole.psychologist, patientId: 'p3')));
      expect(loading.hasError, isTrue);
      expect(find.byType(ScreenSkeleton), findsOneWidget);
      expect(find.byType(ErrorStatePanel), findsNothing);

      await _settle(tester, 8);
      expect(find.byType(ScreenSkeleton), findsNothing);
      expect(find.byType(ErrorStatePanel), findsOneWidget);
      expect(find.text('Salvar conceitualização'), findsNothing);
      expect(setup.assessmentLoads, 1);

      await tester.tap(find.text('Tentar novamente'));
      await _settle(tester, 8);
      expect(setup.assessmentLoads, 2);
      expect(find.byType(ErrorStatePanel), findsNothing);
      expect(find.text('Salvar conceitualização'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('módulo com rede lenta: depois da troca vem o carregador',
        (tester) async {
      final router = await _pump(tester, _Setup()..assessmentMs = 1500);
      unawaited(router.push('$_file/initial-assessment'));
      await _settle(tester, 6);
      expect(find.byType(BrandLoader), findsOneWidget);
      expect(find.byType(ScreenSkeleton), findsNothing);
      await _settle(tester, 15);
      expect(find.text('Salvar conceitualização'), findsOneWidget);
    });

    testWidgets('com "remover animações" o conteúdo aparece na hora',
        (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final router = await _pump(tester, _Setup());
      unawaited(router.push('$_file/initial-assessment'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(ScreenSkeleton), findsNothing);
      expect(find.text('Salvar conceitualização', skipOffstage: false),
          findsOneWidget);
      await _settle(tester);
    });

    testWidgets('no computador o conteúdo aparece na hora', (tester) async {
      final router = await _pump(tester, _Setup(), size: const Size(1280, 900));
      unawaited(router.push('$_file/initial-assessment'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(ScreenSkeleton), findsNothing);
      await _settle(tester);
    });

    testWidgets('voltar no meio da troca não deixa erro', (tester) async {
      final router = await _pump(tester, _Setup());
      unawaited(router.push('$_file/initial-assessment'));
      await _midway(tester);
      router.pop();
      await _settle(tester);
      expect(find.byType(FutureModulesSection), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('genograma: monta uma vez, mesmo com o clima chegando depois',
        (tester) async {
      final router = await _pump(tester, _Setup()..familyMs = 600);
      final built = await _rebuilds(() async {
        unawaited(router.push(LifeStoryRoutes.genogramPanelFor('p3')));
        await _settle(tester, 12);
      });
      expect(
          _types(built).where((t) => t == '_GenogramHeroCard'), hasLength(1));
      final note = find.textContaining('Clima fictício');
      await tester.scrollUntilVisible(note, 300,
          scrollable: find
              .descendant(
                  of: find.byType(ListView), matching: find.byType(Scrollable))
              .first);
      expect(note, findsOneWidget);
    });

    testWidgets('genograma: nada montado no meio da troca', (tester) async {
      final router = await _pump(tester, _Setup());
      unawaited(router.push(LifeStoryRoutes.genogramPanelFor('p3')));
      await _midway(tester);
      expect(find.byType(ScreenSkeleton), findsOneWidget);
      expect(find.text('Síntese Desenvolvimental'), findsNothing);
      await _settle(tester, 8);
      expect(find.text('Síntese Desenvolvimental'), findsOneWidget);
    });

    testWidgets('recursos saudáveis: um cabeçalho e uma montagem',
        (tester) async {
      final router = await _pump(tester, _Setup()..resources = _Resources(700));
      unawaited(router.push('$_file/healthy-resources'));
      await _midway(tester);
      expect(find.byType(ScreenSkeleton), findsOneWidget);
      await _settle(tester, 4);
      expect(find.byType(BrandLoader), findsOneWidget);
      final header = tester.element(find.byType(AppHeader));
      final built = await _rebuilds(() => _settle(tester, 8));
      expect(
          find.byWidgetPredicate((w) => '${w.runtimeType}' == '_CategoryCard'),
          findsWidgets);
      expect(tester.element(find.byType(AppHeader)), same(header));
      final cards = [
        for (final b in built)
          if (b.type == '_CategoryCard') b.element
      ];
      expect(cards, isNotEmpty);
      expect(cards.toSet(), hasLength(cards.length));
    });

    testWidgets('recursos saudáveis: marcar e salvar continua funcionando',
        (tester) async {
      final setup = _Setup();
      final router = await _pump(tester, setup);
      unawaited(router.push('$_file/healthy-resources'));
      await _settle(tester, 8);
      expect(find.text('Salvar recursos'), findsNothing);
      await tester.scrollUntilVisible(find.text('Observações clínicas'), 300,
          scrollable: find.byType(Scrollable).last);
      await tester.enterText(find.byType(TextField).last, 'Nota fictícia');
      await _settle(tester, 3);
      await tester.tap(find.text('Salvar recursos'));
      await _settle(tester, 8);
      expect(setup.resources.saved?.observations, 'Nota fictícia');
      expect(find.text('Recursos salvos com sucesso.'), findsOneWidget);
    });
  });

  group('P3: nada entra animado junto com a tela', () {
    double opacity(WidgetTester tester, String text) => tester
        .widget<FadeTransition>(find
            .ancestor(
                of: find.text(text, skipOffstage: false),
                matching: find.byType(FadeTransition, skipOffstage: false))
            .first)
        .opacity
        .value;

    Future<NavigatorState> host(WidgetTester tester) async {
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light, home: const Scaffold(body: Text('base'))));
      return tester.state<NavigatorState>(find.byType(Navigator));
    }

    testWidgets('o que está na tela que entra aparece pronto', (tester) async {
      final navigator = await host(tester);
      unawaited(navigator.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(
          body: MotionReveal(
              delay: Duration(milliseconds: 45), child: Text('bloco')),
        ),
      )));
      await _midway(tester);
      expect(opacity(tester, 'bloco'), 1);
      await tester.pumpAndSettle();
    });

    testWidgets('o conteúdo que esperou a troca também aparece pronto',
        (tester) async {
      final navigator = await host(tester);
      unawaited(navigator.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(
          body: AfterRouteTransition(
            child: MotionReveal(child: Text('depois')),
          ),
        ),
      )));
      await _midway(tester);
      expect(find.text('depois'), findsNothing);
      for (var i = 0; i < 40 && find.text('depois').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(opacity(tester, 'depois'), 1);
      await tester.pumpAndSettle();
    });

    testWidgets('o que surge com a tela parada continua animando',
        (tester) async {
      var show = false;
      late StateSetter update;
      final navigator = await host(tester);
      unawaited(navigator.push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: AfterRouteTransition(
            child: StatefulBuilder(builder: (context, setState) {
              update = setState;
              return show
                  ? const MotionReveal(child: Text('novo'))
                  : const Text('parado');
            }),
          ),
        ),
      )));
      await tester.pumpAndSettle();
      expect(find.text('parado'), findsOneWidget);
      update(() => show = true);
      await tester.pump();
      expect(opacity(tester, 'novo'), lessThan(1));
      await tester.pumpAndSettle();
      expect(opacity(tester, 'novo'), 1);
    });

    testWidgets('folha e diálogo não esperam', (tester) async {
      final navigator = await host(tester);
      unawaited(showDialog<void>(
        context: navigator.context,
        builder: (_) => const Dialog(
          child: AfterRouteTransition(child: Text('no diálogo')),
        ),
      ));
      await tester.pump();
      expect(find.text('no diálogo'), findsOneWidget);
      await tester.pumpAndSettle();
    });
  });

  group('P5: Demandas não é refeita à toa', () {
    const demands = '$_file/demands';

    testWidgets('histórico e demandas chegando não refazem a página',
        (tester) async {
      final setup = _Setup()
        ..historyMs = 2500
        ..problemsMs = 2700;
      final router = await _pump(tester, setup);
      unawaited(router.push(demands));
      await _settle(tester, 8);
      expect(find.byKey(const Key('demands_reasons_initial')), findsOneWidget);
      expect(find.textContaining('Versões anteriores'), findsNothing);
      final built = await _rebuilds(() => _settle(tester, 25));
      expect(_types(built), isNot(contains('TherapyDemandsPage')));
      expect(find.text('Versões anteriores (1)'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Registros anteriores'), 300,
          scrollable: find
              .ancestor(
                  of: find.byKey(const Key('demands_reasons_initial')),
                  matching: find.byType(Scrollable))
              .first);
      expect(find.text('Registros anteriores'), findsOneWidget);
    });

    testWidgets('digitar só redesenha a página quando o estado muda',
        (tester) async {
      await _pump(tester, _Setup(), location: demands);
      final field = find.byKey(const Key('demands_reasons_initial'));
      bool saveEnabled() =>
          tester
              .widget<ButtonStyleButton>(
                  find.byKey(const Key('demands_save_reasons')))
              .onPressed !=
          null;

      expect(saveEnabled(), isFalse);
      await tester.enterText(field, 'Motivo fictício a');
      await tester.pump();
      expect(saveEnabled(), isTrue);

      final built = await _rebuilds(() async {
        await tester.enterText(field, 'Motivo fictício ab');
        await tester.pump();
      });
      expect(_types(built), isNot(contains('TherapyDemandsPage')));
      expect(saveEnabled(), isTrue);

      await tester.enterText(field, 'Motivo fictício');
      await tester.pump();
      expect(saveEnabled(), isFalse);
    });

    testWidgets('a contagem de registros acompanha a digitação',
        (tester) async {
      await _pump(tester, _Setup(), location: demands);
      await tester.ensureVisible(find.text('Perspectiva diagnóstica'));
      await _settle(tester, 5);
      await tester.tap(find.text('Perspectiva diagnóstica'));
      await _settle(tester, 8);
      final list = find
          .ancestor(
              of: find.byKey(const Key('demands_dx_state')),
              matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
          find.byKey(const Key('demands_add_dx')), 200,
          scrollable: list);
      await tester.tap(find.byKey(const Key('demands_add_dx')));
      await _settle(tester, 3);
      await tester.enterText(
          find.byKey(const Key('demands_dx_name_0')), 'Hipótese fictícia');
      await tester.pump();
      expect(
          tester
              .widget<Text>(find.byKey(const Key('demands_dx_state'),
                  skipOffstage: false))
              .data,
          '1 registro.');
    });
  });
}
