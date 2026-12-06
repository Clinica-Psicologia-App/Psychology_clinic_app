// Pendências do Início da psicóloga: filtro Atenção vazio, Biblioteca no
// celular e as paradas do tour (Notificações e Biblioteca). Dados fictícios.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/auth/presentation/widgets/home_library_section.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/domain/psychologist_alert.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/home_patient_card.dart';

import 'psychologist_desktop_fixtures.dart';

late GoRouter _router;

final _attention = find.byKey(const ValueKey('home-filter-attention'));
final _all = find.byKey(const ValueKey('home-filter-all'));
final _cards = find.byType(HomePatientCard);
final _library = find.byType(HomeLibrarySection);

const _noAttention = 'Nenhum paciente em atenção.';

Future<void> _settle(WidgetTester t, [int n = 15]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester t, {
  Size size = const Size(412, 915),
  double scale = 1,
  bool tourSeen = true,
  List<Patient>? patients,
  List<PsychologistAlert>? alerts,
}) async {
  SharedPreferences.setMockInitialValues({
    if (tourSeen) 'coach_seen_tour_home_psicologo': true,
  });
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  _router = psiRouter('/psychologist');
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(psiApp(
    _router,
    completion: psiCompletion,
    pendingRelease: const {},
    patients: patients == null ? null : () async => patients,
    alerts: alerts == null ? null : () async => alerts,
  ));
  await _settle(t, 20);
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await _settle(t, 3);
  await t.tap(f.first);
  await _settle(t, 10);
}

const _two = [
  Patient(id: 'x1', fullName: 'Fictício Um'),
  Patient(id: 'x2', fullName: 'Fictício Dois'),
];

const _oneAlert = [
  PsychologistAlert(
      kind: PsychologistAlertKind.missingCheckin,
      patientName: 'Fictício Um',
      daysCount: 20,
      patientId: 'x1'),
];

void main() {
  group('filtro Atenção sem pacientes', () {
    testWidgets('mostra o texto aprovado e Todos volta à lista',
        (tester) async {
      await _pump(tester, patients: _two, alerts: const []);
      expect(_cards, findsNWidgets(2));
      expect(find.text(_noAttention), findsNothing);

      await _tap(tester, _attention);
      expect(_cards, findsNothing);
      expect(find.text(_noAttention), findsOneWidget);

      await _tap(tester, _all);
      expect(find.text(_noAttention), findsNothing);
      expect(_cards, findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('com alguém em atenção, o filtro lista só essa pessoa',
        (tester) async {
      await _pump(tester, patients: _two, alerts: _oneAlert);
      await _tap(tester, _attention);
      expect(find.text(_noAttention), findsNothing);
      expect(_cards, findsOneWidget);
    });

    testWidgets('sem estouro em 360 × 1,3', (tester) async {
      await _pump(tester,
          size: const Size(360, 780),
          scale: 1.3,
          patients: _two,
          alerts: const []);
      await _tap(tester, _attention);
      expect(find.text(_noAttention), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Biblioteca no celular', () {
    testWidgets('fica no fim do Início, com os três atalhos de antes',
        (tester) async {
      await _pump(tester, patients: _two, alerts: const []);
      await tester.ensureVisible(_library);
      await _settle(tester, 3);
      expect(_library, findsOneWidget);
      expect(find.text('Biblioteca'), findsWidgets);
      for (final t in const [
        'Questionários',
        'Recursos terapêuticos',
        'Resultados dos questionários',
      ]) {
        expect(
            find.descendant(of: _library, matching: find.text(t)), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('um atalho abre a tela da Biblioteca', (tester) async {
      await _pump(tester, patients: _two, alerts: const []);
      await _tap(tester,
          find.descendant(of: _library, matching: find.text('Questionários')));
      expect(
          _router.routerDelegate.currentConfiguration.last.matchedLocation,
          isNot('/psychologist'));
    });

    testWidgets('sem estouro em 360 × 1,3', (tester) async {
      await _pump(tester,
          size: const Size(360, 780),
          scale: 1.3,
          patients: _two,
          alerts: _oneAlert);
      await tester.dragUntilVisible(
          _library, find.byType(CustomScrollView).first, const Offset(0, -300));
      await _settle(tester, 3);
      expect(_library, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('tour do Início', () {
    testWidgets('celular: Notificações, Pacientes, Biblioteca e barra',
        (tester) async {
      await _pump(tester,
          tourSeen: false, patients: _two, alerts: _oneAlert);
      expect(find.textContaining('Aqui no topo ficam as notificações'),
          findsOneWidget);
      await _tap(tester, find.text('Próximo'));
      expect(find.textContaining('Em Meus pacientes, toque em um'),
          findsOneWidget);
      await _tap(tester, find.text('Próximo'));
      expect(
          find.textContaining(
              'Na Biblioteca ficam os questionários, os recursos terapêuticos '
              'e os resultados dos questionários.'),
          findsOneWidget);
      await _tap(tester, find.text('Próximo'));
      expect(
          find.textContaining(
              'Na barra de baixo ficam o Início e os Convites. A Biblioteca, '
              'com os questionários e os recursos terapêuticos, está no fim '
              'do Início. Para cadastrar, toque em Novo paciente.'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('celular sem notificações: a parada fala sem destacar nada',
        (tester) async {
      await _pump(tester,
          tourSeen: false, patients: _two, alerts: const []);
      expect(find.textContaining('Aqui no topo ficam as notificações'),
          findsOneWidget);
      await _tap(tester, find.text('Próximo'));
      expect(find.textContaining('Em Meus pacientes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('web 1280: Notificações, Pacientes e Biblioteca (3 paradas)',
        (tester) async {
      await _pump(tester,
          size: const Size(1280, 800),
          tourSeen: false,
          patients: _two,
          alerts: _oneAlert);
      expect(find.textContaining('Aqui no topo ficam as notificações'),
          findsOneWidget);
      await _tap(tester, find.text('Próximo'));
      expect(find.textContaining('Em Meus pacientes ficam a lista'),
          findsOneWidget);
      await _tap(tester, find.text('Próximo'));
      expect(find.textContaining('Na Biblioteca ficam os questionários'),
          findsOneWidget);
      expect(find.textContaining('Na barra de baixo'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
