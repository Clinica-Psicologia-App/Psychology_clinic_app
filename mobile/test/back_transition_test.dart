// Fluidez do "voltar" (F4): durante a volta as duas telas são movimentadas
// como "foto", sem serem redesenhadas a cada quadro; no avançar e em telas
// largas nada muda; volta cancelada solta a foto quando a animação para.
// Dados fictícios.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/presentation/psychologist_home_page.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/initial_assessment.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/initial_assessment_route_helpers.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/initial_assessment_therapist_page.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/initial_assessment_providers.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/patient_history_providers.dart';
import 'package:terapia_esquema/features/life_story/domain/family_context.dart';
import 'package:terapia_esquema/features/life_story/presentation/genogram_panel_page.dart';
import 'package:terapia_esquema/features/life_story/presentation/life_story_routes.dart';
import 'package:terapia_esquema/features/life_story/providers/life_story_providers.dart';
import 'package:terapia_esquema/features/patient_invitations/presentation/patient_invitations_page.dart';
import 'package:terapia_esquema/features/patient_library/presentation/patient_library_hub_page.dart';
import 'package:terapia_esquema/features/patient_library/presentation/patient_library_routes.dart';
import 'package:terapia_esquema/features/patients/presentation/patient_details_page.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/personality_assessment/providers/personality_assessment_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';
import 'package:terapia_esquema/features/questionnaires/providers/questionnaires_providers.dart';
import 'package:terapia_esquema/features/therapy_resources/providers/therapy_resources_providers.dart';
import 'package:terapia_esquema/shared/widgets/frozen_on_back.dart';

import 'psychologist_desktop_fixtures.dart';

const _file = '/psychologist/patients/p3';
const _phone = Size(412, 915);

class _Setup {
  String occupation = 'Designer';

  List<Override> get overrides => [
        patientDetailProvider
            .overrideWith((ref, id) async => psiMarina(occupation: occupation)),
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
        initialAssessmentProvider.overrideWith(
            (ref, ctx) async => const InitialAssessment(patientId: 'p3')),
        familyForPatientProvider.overrideWith((ref, id) async => const []),
        familyContextForPatientProvider
            .overrideWith((ref, id) async => const FamilyContext()),
      ];
}

Future<GoRouter> _pump(
  WidgetTester tester, {
  _Setup? setup,
  String location = '/psychologist',
  Size size = _phone,
}) async {
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_ficha_paciente': true,
    'coach_seen_tour_home_psicologo': true,
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  const role = ProfileRole.psychologist;
  final router = psiRouter(
    location,
    ficha: (_, state) => PatientDetailsPage(
        patientId: state.pathParameters['patientId']!, role: role),
    patientRoutes: staffPatientInitialAssessmentRoutes(role: role),
    outside: [
      GoRoute(
        path: LifeStoryRoutes.genogramPanelByPath,
        builder: (_, state) =>
            GenogramPanelPage(patientId: state.pathParameters['patientId']!),
      ),
    ],
  );
  await tester
      .pumpWidget(psiApp(router, overrides: (setup ?? _Setup()).overrides));
  await _settle(tester);
  return router;
}

/// O início tem animação contínua: nada de pumpAndSettle.
Future<void> _settle(WidgetTester tester, [int steps = 20]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Telas desenhadas como "foto" neste instante.
int _photos() => find
    .byWidgetPredicate(
        (w) => w is SnapshotWidget && w.controller.allowSnapshotting,
        skipOffstage: false)
    .evaluate()
    .length;

/// Quantas pinturas acontecem dentro das telas [pages] em [n] quadros.
Future<int> _paintsInside(WidgetTester tester, List<Type> pages, int n) async {
  final roots = {
    for (final page in pages)
      tester.renderObject(find.byType(page, skipOffstage: false)),
  };
  var paints = 0;
  debugOnProfilePaint = (object) {
    for (RenderObject? o = object; o != null; o = o.parent) {
      if (roots.contains(o)) {
        paints++;
        break;
      }
    }
  };
  try {
    await _frames(tester, n);
  } finally {
    debugOnProfilePaint = null;
  }
  return paints;
}

Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pump();
}

/// Volta uma tela e devolve o máximo de "fotos" visto em cada quadro dela.
Future<int> _mostPhotosGoingBack(WidgetTester tester) async {
  await _systemBack(tester);
  var most = _photos();
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    if (_photos() > most) most = _photos();
  }
  return most;
}

/// O paciente abre a Biblioteca por cima do início dele.
Future<GoRouter> _pumpPatient(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/patient',
    routes: [
      GoRoute(
        path: '/patient',
        builder: (_, __) => const Scaffold(body: Text('início do paciente')),
        routes: patientLibraryRoutes(),
      ),
    ],
  );
  await tester.pumpWidget(psiApp(router,
      profile: const UserProfile(
        id: 'pac-1',
        clinicId: 'c1',
        role: ProfileRole.patient,
        fullName: 'Marina Exemplo',
        email: 'usuario3@example.com',
        isActive: true,
      )));
  await _settle(tester);
  unawaited(router.push(PatientLibraryRoutes.hub));
  await _settle(tester);
  expect(find.byType(PatientLibraryHubPage), findsOneWidget);
  return router;
}

/// Acompanha as imagens do tamanho de uma tela ainda não liberadas.
({Set<ui.Image> alive, List<ui.Image> created, VoidCallback stop})
    _trackImages() {
  final alive = <ui.Image>{};
  final created = <ui.Image>[];
  final onCreate = ui.Image.onCreate;
  final onDispose = ui.Image.onDispose;
  ui.Image.onCreate = (image) {
    onCreate?.call(image);
    if (image.width < 300 || image.height < 300) return;
    alive.add(image);
    created.add(image);
  };
  ui.Image.onDispose = (image) {
    onDispose?.call(image);
    alive.remove(image);
  };
  return (
    alive: alive,
    created: created,
    stop: () {
      ui.Image.onCreate = onCreate;
      ui.Image.onDispose = onDispose;
    },
  );
}

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      final file = File('assets/fonts/$f');
      if (file.existsSync()) {
        await ui.loadFontFromList(file.readAsBytesSync(),
            fontFamily: 'Poppins');
      }
    }
  });

  group('voltar: as duas telas viram foto', () {
    testWidgets('ficha → início: sem redesenhar as telas durante a volta',
        (tester) async {
      final router = await _pump(tester);
      unawaited(router.push(_file));
      await _settle(tester);
      await _systemBack(tester);
      await _frames(tester, 2);
      expect(_photos(), 2);
      expect(
        await _paintsInside(
            tester, [PsychologistHomePage, PatientDetailsPage], 10),
        0,
      );
      await _settle(tester);
      expect(find.byType(PatientDetailsPage), findsNothing);
      expect(_photos(), 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('módulo → ficha', (tester) async {
      final router = await _pump(tester, location: _file);
      unawaited(router.push('$_file/initial-assessment'));
      await _settle(tester);
      await _systemBack(tester);
      await _frames(tester, 2);
      expect(_photos(), 2);
      expect(
        await _paintsInside(
            tester, [PatientDetailsPage, InitialAssessmentTherapistPage], 10),
        0,
      );
      await _settle(tester);
      expect(_photos(), 0);
    });

    testWidgets('Convites → início, pelo voltar do Android', (tester) async {
      final router = await _pump(tester);
      router.go('/psychologist/patient-invitations');
      await _settle(tester);
      await _systemBack(tester);
      await _frames(tester, 2);
      expect(find.byType(PatientInvitationsPage), findsOneWidget);
      expect(_photos(), 2);
      await _settle(tester);
      expect(find.byType(PatientInvitationsPage), findsNothing);
      expect(_photos(), 0);
    });

    testWidgets('tela de fora da casca (genograma) → ficha', (tester) async {
      final router = await _pump(tester, location: _file);
      unawaited(router.push(LifeStoryRoutes.genogramPanelFor('p3')));
      await _settle(tester);
      await _systemBack(tester);
      await _frames(tester, 2);
      expect(_photos(), greaterThanOrEqualTo(2));
      await _settle(tester);
      expect(_photos(), 0);
    });

    testWidgets('depois da volta a tela está viva e atualiza', (tester) async {
      final setup = _Setup();
      final router = await _pump(tester, setup: setup, location: _file);
      unawaited(router.push('$_file/initial-assessment'));
      await _settle(tester);
      await _systemBack(tester);
      await _settle(tester);
      setup.occupation = 'Ocupação nova';
      ProviderScope.containerOf(tester.element(find.byType(PatientDetailsPage)))
          .invalidate(patientDetailProvider('p3'));
      await _settle(tester, 5);
      expect(find.textContaining('Ocupação nova'), findsWidgets);
    });

    testWidgets('avançar de novo no meio da volta solta a foto',
        (tester) async {
      final router = await _pump(tester);
      unawaited(router.push(_file));
      await _settle(tester);
      await _systemBack(tester);
      await _frames(tester, 6);
      unawaited(router.push(_file));
      await tester.pump();
      await _frames(tester, 2);
      // A tela que acaba de entrar é desenhada ao vivo (a de baixo pode seguir
      // como foto até a animação parar).
      final fresh = find.byType(PatientDetailsPage, skipOffstage: false).last;
      final holder = tester.widget<SnapshotWidget>(find
          .ancestor(of: fresh, matching: find.byType(SnapshotWidget))
          .first);
      expect(holder.controller.allowSnapshotting, isFalse);
      await _settle(tester);
      expect(_photos(), 0);
      expect(find.byType(PatientDetailsPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('nada muda fora do voltar', () {
    testWidgets('avançar não vira foto', (tester) async {
      final router = await _pump(tester);
      unawaited(router.push(_file));
      await tester.pump();
      for (var i = 0; i < 20; i++) {
        expect(_photos(), 0, reason: 'quadro $i');
        await tester.pump(const Duration(milliseconds: 16));
      }
      await _settle(tester);
    });

    testWidgets('com "remover animações" não há foto', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final router = await _pump(tester);
      unawaited(router.push(_file));
      await _settle(tester);
      await _systemBack(tester);
      await _frames(tester, 2);
      expect(_photos(), 0);
      await _settle(tester);
    });

    testWidgets('no computador não há foto na casca da psicóloga',
        (tester) async {
      final router = await _pump(tester, size: const Size(1280, 900));
      unawaited(router.push(_file));
      await _settle(tester);
      expect(await _mostPhotosGoingBack(tester), 0);
      await _settle(tester);
    });

    testWidgets('no computador não há foto na tela cheia fora da casca',
        (tester) async {
      final router =
          await _pump(tester, location: _file, size: const Size(1280, 900));
      unawaited(router.push(LifeStoryRoutes.genogramPanelFor('p3')));
      await _settle(tester);
      expect(find.byType(GenogramPanelPage), findsOneWidget);
      expect(await _mostPhotosGoingBack(tester), 0);
      await _settle(tester);
      expect(find.byType(GenogramPanelPage), findsNothing);
    });

    for (final (width, photos) in const [
      (1280.0, 0),
      (768.0, 0),
      (767.0, 2),
      (412.0, 2),
    ]) {
      testWidgets(
          'tela do paciente a ${width.toInt()} px: '
          '${photos == 0 ? 'sem foto' : 'com foto'} ao voltar', (tester) async {
        await _pumpPatient(tester, Size(width, 900));
        expect(await _mostPhotosGoingBack(tester), photos);
        await _settle(tester);
        expect(find.byType(PatientLibraryHubPage), findsNothing);
        expect(_photos(), 0);
      });
    }

    testWidgets('rota que não admite foto é desenhada normalmente',
        (tester) async {
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final animation = AnimationController(
          vsync: tester, duration: const Duration(milliseconds: 300));
      addTearDown(animation.dispose);
      Widget host(bool enabled) => Directionality(
            textDirection: TextDirection.ltr,
            child: FrozenOnBack(
              animation: animation,
              secondaryAnimation: kAlwaysDismissedAnimation,
              enabled: enabled,
              child: const Text('tela'),
            ),
          );
      await tester.pumpWidget(host(false));
      animation.value = 1;
      unawaited(animation.reverse());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(_photos(), 0);
      await tester.pumpWidget(host(true));
      expect(_photos(), 1);
      await tester.pumpAndSettle();
      expect(_photos(), 0);
    });
  });

  group('volta cancelada ou interrompida', () {
    for (final above in [false, true]) {
      final who = above ? 'a tela de baixo' : 'a própria tela';
      testWidgets('$who segue como foto até a animação parar', (tester) async {
        tester.view.physicalSize = _phone;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final animation = AnimationController(
            vsync: tester, duration: const Duration(milliseconds: 300));
        addTearDown(animation.dispose);
        animation.forward();
        await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: FrozenOnBack(
            animation: above ? kAlwaysCompleteAnimation : animation,
            secondaryAnimation: above ? animation : kAlwaysDismissedAnimation,
            child:
                const ColoredBox(color: Color(0xFF123456), child: Text('tela')),
          ),
        ));
        await tester.pumpAndSettle();
        expect(_photos(), 0);
        final images = _trackImages();

        unawaited(animation.reverse());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(_photos(), 1);
        expect(images.alive, hasLength(1));

        // Cancelada: a animação inverte e volta para onde começou.
        unawaited(animation.forward());
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(animation.status, AnimationStatus.forward);
          expect(_photos(), 1, reason: 'quadro $i');
        }
        // A mesma imagem do começo: nada foi desenhado de novo no caminho.
        expect(images.created, hasLength(1));

        await tester.pumpAndSettle();
        expect(animation.value, 1);
        expect(_photos(), 0);
        expect(images.alive, isEmpty);
        images.stop();
      });
    }

    testWidgets('volta cancelada entre duas telas reais', (tester) async {
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var taps = 0;
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        navigatorKey: navigator,
        home: const Scaffold(body: Text('base')),
      ));
      Route<void> page(String text) => MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              body: TextButton(onPressed: () => taps++, child: Text(text)),
            ),
          );
      unawaited(navigator.currentState!.push(page('do meio')));
      await tester.pumpAndSettle();
      final top = page('de cima') as MaterialPageRoute<void>;
      unawaited(navigator.currentState!.push(top));
      await tester.pumpAndSettle();
      final images = _trackImages();

      // A volta começa, anda um trecho e é cancelada.
      top.handleStartBackGesture(progress: 1);
      // ignore: invalid_use_of_protected_member
      unawaited(top.controller!.reverse());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(_photos(), 2);
      top.handleCancelBackGesture();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      expect(top.animation!.status, AnimationStatus.forward);
      expect(_photos(), 2);

      await tester.pumpAndSettle();
      expect(top.isCurrent, isTrue);
      expect(top.animation!.status, AnimationStatus.completed);
      expect(_photos(), 0);
      expect(images.alive, isEmpty);
      expect(images.created, hasLength(2));
      await tester.tap(find.text('de cima'));
      expect(taps, 1);
      images.stop();
    });

    testWidgets('gesto arrastado e cancelado não vira foto', (tester) async {
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        navigatorKey: navigator,
        home: const Scaffold(body: Text('base')),
      ));
      final top = MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('de cima')));
      unawaited(navigator.currentState!.push(top));
      await tester.pumpAndSettle();

      // O gesto preditivo do Android leva a animação pela mão, sem "reverse".
      top.handleStartBackGesture(progress: 1);
      top.handleUpdateBackGestureProgress(progress: 0.6);
      await tester.pump();
      expect(_photos(), 0);
      top.handleCancelBackGesture();
      await tester.pumpAndSettle();
      expect(_photos(), 0);
      expect(top.isCurrent, isTrue);
      expect(find.text('de cima'), findsOneWidget);
    });
  });
}
