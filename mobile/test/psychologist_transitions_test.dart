// Desempenho das trocas de tela da psicóloga no celular: a ficha não monta
// duas vezes quando o resumo chega (e o tour continua esperando por ele), e o
// menu inferior sai e volta sem mudar o tamanho de nenhuma tela.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/patient_invitations/domain/patient_invitation.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/domain/patient_vitals.dart';
import 'package:terapia_esquema/features/patients/presentation/patient_details_page.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/future_modules_section.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/shared/widgets/psychologist_mobile/app_bottom_menu.dart';

import 'psychologist_desktop_fixtures.dart';

const _phone = Size(390, 844);
const _home = '/psychologist';
const _patients = '/psychologist/patients';
const _invitations = '/psychologist/patient-invitations';
const _file = '/psychologist/patients/p3';
const _tour = 'Esta é a ficha completa do paciente.';

final _menu = find.byType(AppBottomMenu);
final _fileTour = find.textContaining(_tour);

late GoRouter _router;

Future<T> _after<T>(int ms, T value) =>
    Future.delayed(Duration(milliseconds: ms), () => value);

Future<void> _settle(WidgetTester tester, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester tester, {
  String location = _home,
  Size size = _phone,
  bool tourSeen = true,
  int? patientMs,
  int? vitalsMs,
  bool vitalsFail = false,
  ProfileRole role = ProfileRole.psychologist,
  Future<List<PatientInvitation>> Function()? invitations,
  bool settle = true,
}) async {
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_home_psicologo': true,
    'coach_seen_tour_pacientes': true,
    if (tourSeen) 'coach_seen_tour_ficha_paciente': true,
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _router = psiRouter(
    location,
    ficha: (_, state) => PatientDetailsPage(
        patientId: state.pathParameters['patientId']!, role: role),
  );
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(psiApp(
    _router,
    invitations: invitations,
    overrides: [
      patientDetailProvider.overrideWith((ref, id) => patientMs == null
          ? Future<Patient?>.value(psiMarinaCompleta())
          : _after<Patient?>(patientMs, psiMarinaCompleta())),
      patientVitalsProvider.overrideWith((ref, id) async {
        if (vitalsMs != null) {
          await Future<void>.delayed(Duration(milliseconds: vitalsMs));
        }
        if (vitalsFail) throw StateError('x');
        return psiVitals as PatientVitals?;
      }),
    ],
  ));
  if (settle) await _settle(tester);
}

/// Tamanho da área de cada tela (o Scaffold dela), inclusive escondida.
List<double> _heights(String type) => [
      for (final element in find
          .descendant(
            of: find.byWidgetPredicate((w) => '${w.runtimeType}' == type,
                skipOffstage: false),
            matching: find.byType(Scaffold, skipOffstage: false),
            skipOffstage: false,
          )
          .evaluate())
        (element.renderObject! as RenderBox).size.height,
    ];

double _menuOpacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
        find.ancestor(of: _menu, matching: find.byType(FadeTransition)).first)
    .opacity
    .value;

/// Avança uma troca quadro a quadro, juntando as alturas das telas.
Future<Map<String, Set<double>>> _watch(WidgetTester tester) async {
  final seen = <String, Set<double>>{};
  for (var i = 0; i < 30; i++) {
    await tester.pump(Duration(milliseconds: i == 0 ? 0 : 16));
    for (final type in [
      'PsychologistHomePage',
      'PatientDetailsPage',
      'PatientInvitationsPage',
    ]) {
      seen.putIfAbsent(type, () => {}).addAll(_heights(type));
    }
  }
  return seen;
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

  group('ficha: o resumo não remonta a tela', () {
    testWidgets('quando o resumo chega, a grade de módulos não reconstrói',
        (tester) async {
      await _pump(tester,
          location: _file, patientMs: 100, vitalsMs: 300, settle: false);
      await tester.pump(const Duration(milliseconds: 110));
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.byType(FutureModulesSection), findsOneWidget);
      expect(find.text('Último check-in'), findsNothing);

      final rebuilt = <String>[];
      debugOnRebuildDirtyWidget =
          (element, _) => rebuilt.add('${element.widget.runtimeType}');
      // O resumo chega aos 300 ms, com a ficha já montada.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      debugOnRebuildDirtyWidget = null;
      expect(find.text('Último check-in'), findsOneWidget);
      for (final type in [
        'PatientDetailsPage',
        '_PatientDetailsBody',
        'FutureModulesSection',
        'ModuleGridCard',
      ]) {
        expect(rebuilt, isNot(contains(type)), reason: type);
      }
      await _settle(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('o tour espera o resumo e aparece uma vez', (tester) async {
      await _pump(tester,
          location: _file,
          tourSeen: false,
          patientMs: 100,
          vitalsMs: 900,
          settle: false);
      await _settle(tester, 6);
      expect(find.byType(FutureModulesSection), findsOneWidget);
      expect(_fileTour, findsNothing);
      await _settle(tester, 10);
      expect(_fileTour, findsOneWidget);
      await tester.tap(find.text('Pular'));
      await _settle(tester);
      expect(_fileTour, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('resumo antes do paciente: o tour sai quando o paciente chega',
        (tester) async {
      await _pump(tester,
          location: _file,
          tourSeen: false,
          patientMs: 700,
          vitalsMs: 50,
          settle: false);
      await _settle(tester, 4);
      expect(_fileTour, findsNothing);
      await _settle(tester, 10);
      expect(_fileTour, findsOneWidget);
    });

    testWidgets('resumo já carregado ao abrir: o tour sai', (tester) async {
      await _pump(tester, location: _file, tourSeen: false);
      expect(_fileTour, findsOneWidget);
    });

    testWidgets('resumo com erro, ou quem não é psicóloga: sem tour',
        (tester) async {
      await _pump(tester, location: _file, tourSeen: false, vitalsFail: true);
      expect(find.byType(FutureModulesSection), findsOneWidget);
      expect(_fileTour, findsNothing);
      await _pump(tester,
          location: _file, tourSeen: false, role: ProfileRole.platformAdmin);
      expect(_fileTour, findsNothing);
    });
  });

  group('menu inferior sai e volta junto com a tela', () {
    testWidgets('abrir a ficha e voltar: nenhuma tela muda de tamanho',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester);
      final menuHeight = tester.getSize(_menu).height;
      final page = _phone.height - menuHeight;
      expect(_heights('PsychologistHomePage'), [page]);

      _router.push(_file);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      // Saindo: ainda desenhado, apagando e indo um pouco para a esquerda,
      // sem toque nem leitor de tela.
      expect(_menu, findsOneWidget);
      expect(_menuOpacity(tester), inExclusiveRange(0, 1));
      expect(tester.getTopLeft(_menu).dx, lessThan(0));
      expect(tester.getSize(_menu).height, menuHeight);
      expect(find.semantics.byLabel('Início'), findsNothing);
      expect(find.byTooltip('Convites').hitTestable(), findsNothing);

      var seen = await _watch(tester);
      expect(seen['PsychologistHomePage'], {page});
      expect(seen['PatientDetailsPage'], {_phone.height});
      expect(_menu, findsNothing);

      _router.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_menu, findsOneWidget);
      expect(_menuOpacity(tester), inExclusiveRange(0, 1));
      seen = await _watch(tester);
      expect(seen['PsychologistHomePage'], {page});
      // A ficha sai do tamanho que tinha.
      expect(seen['PatientDetailsPage'], {_phone.height});
      expect(_menuOpacity(tester), 1);
      expect(tester.getTopLeft(_menu).dx, 0);
      expect(find.semantics.byLabel('Início'), findsOne);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('"Ver todos" e voltar: o início não muda de tamanho',
        (tester) async {
      await _pump(tester);
      final page = _phone.height - tester.getSize(_menu).height;
      await tester.ensureVisible(find.text('Ver todos'));
      await _settle(tester, 3);
      await tester.tap(find.text('Ver todos'));
      var seen = await _watch(tester);
      expect(seen['PsychologistHomePage'], {page});
      await _settle(tester);
      expect(_menu, findsNothing);
      await tester.tap(find.byTooltip('Voltar'));
      seen = await _watch(tester);
      expect(seen['PsychologistHomePage'], {page});
      expect(_menu, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('entre Início e Convites o menu fica parado e inteiro',
        (tester) async {
      await _pump(tester);
      final page = _phone.height - tester.getSize(_menu).height;
      final rect = tester.getRect(_menu);
      final state = tester.state(_menu);
      _router.go(_invitations);
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getRect(_menu), rect);
        expect(_menuOpacity(tester), 1);
        expect(_heights('PatientInvitationsPage'), [page]);
      }
      expect(tester.state(_menu), same(state));
    });

    testWidgets('toque no meio da volta já funciona', (tester) async {
      await _pump(tester);
      _router.push(_file);
      await _settle(tester);
      _router.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.byTooltip('Convites'));
      await _settle(tester);
      expect(_router.routerDelegate.currentConfiguration.last.matchedLocation,
          _invitations);
    });

    testWidgets('reduzir movimento: sai e volta sem animação', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await _pump(tester);
      _router.push(_file);
      await tester.pump();
      await tester.pump();
      expect(_menu, findsNothing);
      _router.pop();
      await tester.pump();
      await tester.pump();
      expect(_menuOpacity(tester), 1);
      expect(tester.getTopLeft(_menu).dx, 0);
      await _settle(tester);
    });

    testWidgets('começando fora do primeiro nível, ele entra ao ir ao início',
        (tester) async {
      await _pump(tester, location: _patients);
      expect(_menu, findsNothing);
      _router.go(_home);
      await _settle(tester);
      expect(_menuOpacity(tester), 1);
      expect(_heights('PsychologistHomePage'),
          [_phone.height - tester.getSize(_menu).height]);
    });

    testWidgets('teclado: o menu sai e a tela usa a altura toda',
        (tester) async {
      await _pump(tester, location: _invitations);
      final page = _phone.height - tester.getSize(_menu).height;
      expect(_heights('PatientInvitationsPage'), [page]);
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await _settle(tester, 3);
      expect(_menu, findsNothing);
      expect(_heights('PatientInvitationsPage'), [_phone.height]);
      tester.view.viewInsets = FakeViewPadding.zero;
      await _settle(tester, 3);
      expect(_heights('PatientInvitationsPage'), [page]);
      expect(_menu, findsOneWidget);
    });

    testWidgets('o menu ⋯ de um convite abre por cima do menu inferior',
        (tester) async {
      await _pump(tester,
          location: _invitations,
          size: const Size(390, 640),
          invitations: () async => [
                for (var i = 0; i < 6; i++) psiInvitation(id: 'inv-$i'),
              ]);
      final menuTop = tester.getTopLeft(_menu).dy;
      final dots = find.byIcon(Icons.more_horiz, skipOffstage: false);
      // Leva um ⋯ para logo acima do menu inferior.
      final target = menuTop - 16;
      final below = dots
          .evaluate()
          .map((e) =>
              (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy)
          .firstWhere((y) => y > target);
      final position = Scrollable.of(tester.element(dots.first)).position;
      position.jumpTo(position.pixels + below - target + 10);
      await _settle(tester, 5);
      final visible = find.byIcon(Icons.more_horiz);
      var low = visible.first;
      for (var i = 0; i < visible.evaluate().length; i++) {
        final y = tester.getCenter(visible.at(i)).dy;
        if (y < menuTop && y > tester.getCenter(low).dy) low = visible.at(i);
      }
      expect(tester.getCenter(low).dy, inInclusiveRange(menuTop - 40, menuTop));
      await tester.tap(low);
      await _settle(tester, 5);
      final items = find.byWidgetPredicate((w) => w is PopupMenuItem);
      final last = tester.getRect(items.last);
      // O último item cai sobre a área do menu inferior e é tocável nela.
      expect(last.bottom, greaterThan(menuTop + 4));
      await tester.tapAt(Offset(last.center.dx, last.bottom - 3));
      await _settle(tester, 5);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
