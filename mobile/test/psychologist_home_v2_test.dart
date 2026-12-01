// H2/H4: início da psicóloga V2 no celular — menu inferior (Início e
// Convites), "Novo paciente", pacientes em destaque, a seção e a tela
// Biblioteca.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/router/app_router.dart';
import 'package:terapia_esquema/core/router/route_access.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/presentation/psychologist_library_page.dart';
import 'package:terapia_esquema/features/auth/presentation/widgets/home_library_section.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/legal/providers/legal_consent_providers.dart';
import 'package:terapia_esquema/features/patient_invitations/domain/patient_invitation.dart';
import 'package:terapia_esquema/features/patient_invitations/domain/patient_invitation_status.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/domain/psychologist_alert.dart';
import 'package:terapia_esquema/features/patients/presentation/patient_highlights.dart';
import 'package:terapia_esquema/features/patients/presentation/patient_routes.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/home_patients_section.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/shared/widgets/app_header/app_header.dart';
import 'package:terapia_esquema/shared/widgets/loading_skeleton.dart';
import 'package:terapia_esquema/shared/widgets/psychologist_mobile/app_bottom_menu.dart';

import 'psychologist_desktop_fixtures.dart';

const _phone = Size(390, 844);
const _home = '/psychologist';
const _patients = '/psychologist/patients';
const _invitations = '/psychologist/patient-invitations';
const _library = PsychologistLibraryPage.location;
const _file = '/psychologist/patients/p3';
const _create = '/psychologist/patients/new';

late GoRouter _router;

final _bar = find.byType(AppBottomMenu);
final _shortcuts = find.byType(HomeLibrarySection);
final _fab = find.byType(FloatingActionButton);
final _section = find.byType(HomePatientsSection);

Finder _inBar(String text) =>
    find.descendant(of: _bar, matching: find.text(text));
Finder _inSection(String text) =>
    find.descendant(of: _section, matching: find.text(text));
Finder _shortcut(String text) =>
    find.descendant(of: _shortcuts, matching: find.text(text));
final _badge = find.byKey(const ValueKey('app-bottom-menu-badge'));
FontWeight? _weight(WidgetTester tester, String label) =>
    tester.widget<Text>(_inBar(label)).style?.fontWeight;

String _location() =>
    _router.routerDelegate.currentConfiguration.last.matchedLocation;

Object? _extra() => _router.routerDelegate.currentConfiguration.last
    .buildState(
        _router.configuration, _router.routerDelegate.currentConfiguration)
    .extra;

/// Quantos halos o menu está desenhando: a respiração da troca.
int _halos(WidgetTester tester) {
  final paint = find.descendant(
      of: _bar,
      matching:
          find.byWidgetPredicate((w) => w is CustomPaint && w.painter != null));
  final canvas = TestRecordingCanvas();
  tester
      .widget<CustomPaint>(paint)
      .painter!
      .paint(canvas, tester.getSize(paint));
  return canvas.invocations
      .map((recorded) => recorded.invocation)
      .where((call) =>
          call.memberName == #drawCircle &&
          (call.positionalArguments[2] as Paint).shader != null)
      .length;
}

int _selected(WidgetTester tester) =>
    tester.widget<AppBottomMenu>(_bar).selected;

Future<void> _settle(WidgetTester tester, [int n = 15]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester tester, {
  Size size = _phone,
  String location = _home,
  bool dark = false,
  bool tourSeen = true,
  Future<List<Patient>> Function()? patients,
  Future<List<PsychologistAlert>> Function()? alerts,
  Future<List<PatientInvitation>> Function()? invitations,
  Set<String> pendingRelease = const {'p5'},
}) async {
  SharedPreferences.setMockInitialValues({
    if (tourSeen) 'coach_seen_tour_home_psicologo': true,
    'coach_seen_tour_pacientes': true,
    'coach_seen_tour_ficha_paciente': true,
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  _router = psiRouter(location);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(psiApp(
    _router,
    dark: dark,
    patients: patients,
    alerts: alerts,
    invitations: invitations,
    completion: psiCompletion,
    pendingRelease: pendingRelease,
  ));
  await _settle(tester, 20);
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await _settle(tester, 3);
  await tester.tap(target);
  await _settle(tester, 12);
}

/// O app com o roteador de verdade e a psicóloga logada.
Future<GoRouter> _pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = _phone;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(
      {'coach_seen_tour_home_psicologo': true});
  late GoRouter router;
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authControllerProvider.overrideWith((ref) => _Auth()),
      // Já aceitou os Termos: o portão não entra neste teste.
      legalConsentProvider.overrideWith((ref, id) => true),
    ],
    child: Consumer(
      builder: (context, ref, _) {
        router = ref.watch(appRouterProvider);
        return MaterialApp.router(
          theme: AppTheme.light,
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          routerConfig: router,
        );
      },
    ),
  ));
  await _settle(tester);
  return router;
}

Patient _p(String id, String name, {bool active = true}) =>
    Patient(id: id, fullName: name, isActive: active);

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

  group('regra dos destaques', () {
    final people = [
      _p('a', 'Ana'),
      _p('b', 'Bia'),
      _p('c', 'Caio'),
      _p('d', 'Duda'),
      _p('e', 'Enzo', active: false),
    ];
    List<String> ids(List<PatientHighlight> list) =>
        [for (final h in list) h.patient.id];

    test('alerta primeiro; depois o check-in mais recente; nome no empate', () {
      // c e d com alerta (d fez check-in há menos tempo); b sem alerta com
      // check-in conhecido; a sem informação.
      final result = highlightedPatients(
        patients: people,
        checkinMissingDays: const {'c': 12, 'd': 6},
        checkinHours: const {'c': 288, 'd': 144, 'b': 2},
        limit: 4,
      );
      expect(ids(result), ['d', 'c', 'b', 'a']);
      expect(result.first.attention, isNotNull);
      expect(result[2].attention, isNull);
    });

    test('check-in recente (horas) e parado (dias) na mesma escala', () {
      final hours = checkinHoursFrom(const [
        PsychologistAlert(
            kind: PsychologistAlertKind.missingCheckin,
            patientName: 'Ana',
            daysCount: 8,
            patientId: 'a'),
        PsychologistAlert(
            kind: PsychologistAlertKind.recentCheckin,
            patientName: 'Duda',
            daysCount: 23,
            patientId: 'd'),
        PsychologistAlert(
            kind: PsychologistAlertKind.recentCheckin,
            patientName: 'Caio',
            daysCount: 0,
            patientId: 'c'),
        // Nunca fez: sem informação, não "999 dias".
        PsychologistAlert(
            kind: PsychologistAlertKind.missingCheckin,
            patientName: 'Bia',
            daysCount: 999,
            patientId: 'b'),
        // Outros avisos não dizem quando foi o check-in.
        PsychologistAlert(
            kind: PsychologistAlertKind.staleQuestionnaire,
            patientName: 'Bia',
            daysCount: 1,
            patientId: 'b'),
        PsychologistAlert(
            kind: PsychologistAlertKind.expiringInvitation,
            patientName: 'Sem ficha',
            daysCount: 1),
      ]);
      expect(hours, {'a': 192, 'd': 23, 'c': 0});
      // Recente antes de parado, e quem não tem informação por último.
      expect(
          ids(highlightedPatients(
              patients: people, checkinHours: hours, limit: 4)),
          ['c', 'd', 'a', 'b']);
    });

    test('dois avisos do mesmo paciente: vale o mais recente', () {
      const alerts = [
        PsychologistAlert(
            kind: PsychologistAlertKind.recentCheckin,
            patientName: 'Ana',
            daysCount: 5,
            patientId: 'a'),
        PsychologistAlert(
            kind: PsychologistAlertKind.missingCheckin,
            patientName: 'Ana',
            daysCount: 9,
            patientId: 'a'),
      ];
      expect(checkinHoursFrom(alerts), {'a': 5});
      expect(checkinHoursFrom(alerts.reversed), {'a': 5});
    });

    test('sem informação (ou nunca fez): só então o nome', () {
      expect(ids(highlightedPatients(patients: people.reversed, limit: 4)),
          ['a', 'b', 'c', 'd']);
      // Alerta sem check-in conhecido continua na frente de quem está em dia.
      expect(
          ids(highlightedPatients(
              patients: people,
              checkinHours: const {'a': 1},
              pendingReleaseIds: const {'d', 'b'})),
          ['b', 'd', 'a']);
    });

    test('resultado a liberar conta como alerta; no máximo 3; só ativos', () {
      final result = highlightedPatients(
        patients: people,
        pendingReleaseIds: const {'d', 'e'},
      );
      expect(ids(result), ['d', 'a', 'b']);
      expect(highlightedPatients(patients: const []), isEmpty);
    });

    test('dias sem check-in vêm só das notificações de check-in', () {
      expect(checkinMissingDaysFrom(psiAlerts), {'p2': 40});
      expect(checkinHoursFrom(psiAlerts), {'p2': 960, 'p3': 3});
    });
  });

  group('início no celular', () {
    testWidgets('notificações, 3 destaques na ordem, sem o card antigo',
        (tester) async {
      await _pump(tester);
      expect(find.text('Notificações'), findsOneWidget);
      expect(_inSection('Meus pacientes'), findsOneWidget);
      expect(_inSection('5 pacientes · 1 convite'), findsOneWidget);
      expect(find.text('Avaliação e recursos'), findsNothing);
      expect(find.textContaining('questionários liberados'), findsNothing);

      // Clara (40 dias) e Tiago (resultado a liberar) têm alerta; depois,
      // Marina, que fez check-in há 3 h.
      final names = ['Clara Teste', 'Tiago Fictício', 'Marina Exemplo'];
      final tops = [
        for (final name in names) tester.getTopLeft(_inSection(name)).dy,
      ];
      expect(tops, [...tops]..sort());
      expect(_inSection('Beatriz Amostra'), findsNothing);
      expect(_inSection('Sofia Simulada'), findsNothing);
      expect(_inSection('40 dias sem check-in'), findsOneWidget);
      expect(_inSection('Resultado a liberar'), findsOneWidget);
      // Marina fez check-in há 3 h.
      expect(_inSection('Check-in hoje'), findsOneWidget);
      expect(_inSection('Sem check-ins ainda'), findsNothing);
      expect(_inSection('Atenção'), findsNWidgets(2));
      expect(_inSection('Em dia'), findsOneWidget);
      // O número do anel é o da lista.
      expect(_inSection('17'), findsOneWidget);
      expect(_inSection('100'), findsOneWidget);
      expect(
          find.descendant(
              of: _section,
              matching: find.byTooltip('Avaliação inicial: 17% preenchida')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('check-in recente: "Check-in hoje" só nos destaques',
        (tester) async {
      PsychologistAlert recent(String id, int hours) => PsychologistAlert(
          kind: PsychologistAlertKind.recentCheckin,
          patientName: 'Fictício',
          daysCount: hours,
          patientId: id);
      await _pump(
        tester,
        pendingRelease: const {'c'},
        patients: () async => const [
          // Agora, no limite arredondado, sem aviso, com motivo e sem app.
          Patient(id: 'a', fullName: 'Ana Fictícia', isActive: true),
          Patient(id: 'b', fullName: 'Bia Fictícia', isActive: true),
          Patient(id: 'c', fullName: 'Caio Fictício', isActive: true),
        ],
        alerts: () async => [recent('a', 0), recent('b', 24), recent('c', 2)],
      );
      expect(_inSection('Check-in hoje'), findsNWidgets(2));
      expect(_inSection('Sem check-ins ainda'), findsNothing);
      // O motivo de atenção continua valendo.
      expect(_inSection('Resultado a liberar'), findsOneWidget);

      await _pump(
        tester,
        pendingRelease: const {},
        patients: () async => const [
          Patient(
              id: 'a',
              fullName: 'Ana Fictícia',
              accessStatus: PatientAccessStatus.noAppAccess,
              isActive: true),
          Patient(id: 'b', fullName: 'Bia Fictícia', isActive: true),
        ],
        alerts: () async => [recent('a', 1)],
      );
      // A mesma função da lista: sem acesso ao app vem antes.
      expect(_inSection('Sem acesso ao app'), findsOneWidget);
      expect(_inSection('Sem check-ins ainda'), findsOneWidget);
      expect(_inSection('Check-in hoje'), findsNothing);

      // A lista usa a mesma regra: das notificações padrão, só a Marina fez
      // check-in recente.
      await _pump(tester, location: _patients);
      expect(find.text('Check-in hoje'), findsOneWidget);
      expect(find.text('Sem check-ins ainda'), findsWidgets);
    });

    testWidgets('destaque abre a ficha; "Ver todos" abre a lista',
        (tester) async {
      await _pump(tester);
      await _tap(tester, _inSection('Clara Teste'));
      expect(_location(), '/psychologist/patients/p2');
      _router.pop();
      await _settle(tester);
      await _tap(tester, find.text('Ver todos'));
      expect(_location(), _patients);
      expect(_bar, findsNothing);
      await _tap(tester, find.byTooltip('Voltar'));
      expect(_location(), _home);
    });

    testWidgets('o fim da lista não fica sob o botão', (tester) async {
      await _pump(tester, size: const Size(360, 640));
      await tester.drag(
          find.byType(CustomScrollView).first, const Offset(0, -3000));
      await _settle(tester);
      expect(tester.getRect(_shortcuts).bottom,
          lessThanOrEqualTo(tester.getRect(_fab).top));
    });

    testWidgets('carregando, vazio e erro mantêm cabeçalho e navegação',
        (tester) async {
      final never = Completer<List<Patient>>();
      await _pump(tester, patients: () => never.future);
      expect(find.byType(AppHeader), findsOneWidget);
      expect(find.byType(LoadingSkeleton), findsWidgets);
      expect(_bar, findsOneWidget);

      await _pump(tester, patients: () async => []);
      expect(_inSection('Nenhum paciente'), findsOneWidget);
      expect(
          find.text('Nenhum paciente encontrado.\n'
              'Toque em Novo paciente para cadastrar o primeiro.'),
          findsOneWidget);
      expect(find.textContaining('Toque em +'), findsNothing);
      expect(_fab, findsOneWidget);

      var fail = true;
      await _pump(tester, patients: () async {
        if (fail) throw StateError('x');
        return [_p('z', 'Zeca Fictício')];
      });
      expect(find.text('Não conseguimos carregar. Pode tentar de novo?'),
          findsOneWidget);
      fail = false;
      await _tap(
          tester,
          find.descendant(
              of: _section,
              matching: find.byWidgetPredicate((w) => w is FilledButton)));
      expect(_inSection('Zeca Fictício'), findsOneWidget);
    });

    testWidgets('botão "Novo paciente" abre o cadastro', (tester) async {
      await _pump(tester);
      expect(find.widgetWithText(FloatingActionButton, 'Novo paciente'),
          findsOneWidget);
      await _tap(tester, _fab);
      expect(_location(), _create);
      expect(_fab, findsNothing);
      expect(_bar, findsNothing);
      _router.pop();
      await _settle(tester);
      expect(_bar, findsOneWidget);
      expect(_fab, findsOneWidget);
    });
  });

  group('menu inferior', () {
    testWidgets('dois destinos, navegação e marcação', (tester) async {
      await _pump(tester);
      for (final label in ['Início', 'Convites']) {
        expect(_inBar(label), findsOneWidget, reason: label);
      }
      for (final label in ['Pacientes', 'Biblioteca']) {
        expect(_inBar(label), findsNothing, reason: label);
      }
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.widget<AppBottomMenu>(_bar).items, hasLength(2));
      expect(_selected(tester), 0);
      for (final (label, location, index) in const [
        ('Convites', _invitations, 1),
        ('Início', _home, 0),
      ]) {
        await _tap(tester, _inBar(label));
        expect(_location(), location);
        expect(_selected(tester), index, reason: label);
        expect(_weight(tester, label), FontWeight.w700);
        expect(_fab, index == 0 ? findsOneWidget : findsNothing);
        expect(tester.takeException(), isNull, reason: label);
      }
    });

    testWidgets('a troca é animada dentro da casca, também ao voltar',
        (tester) async {
      await _pump(tester);
      final state = tester.state(_bar);
      await tester.tap(_inBar('Convites'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      // O rótulo já trocou; a respiração está no meio.
      expect(_weight(tester, 'Início'), FontWeight.w600);
      expect(_weight(tester, 'Convites'), FontWeight.w700);
      expect(_halos(tester), 1);
      expect(tester.state(_bar), same(state));
      await _settle(tester);
      expect(_halos(tester), 0);

      await tester.tap(find.byTooltip('Voltar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(_weight(tester, 'Convites'), FontWeight.w600);
      expect(_weight(tester, 'Início'), FontWeight.w700);
      expect(_halos(tester), 1);
      await _settle(tester);
      expect(_halos(tester), 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('voltar dos convites vai ao início', (tester) async {
      await _pump(tester);
      await _tap(tester, _inBar('Convites'));
      await _tap(tester, find.byTooltip('Voltar'));
      expect(_location(), _home);
      expect(_selected(tester), 0);
    });

    testWidgets('selo e leitor de tela: só os convites aguardando aceite',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester,
          invitations: () async => [
                psiInvitation(),
                psiInvitation(id: 'inv-2'),
                psiInvitation(
                    id: 'inv-3', status: PatientInvitationStatus.accepted),
              ]);
      expect(find.descendant(of: _badge, matching: find.text('2')),
          findsOneWidget);
      expect(find.bySemanticsLabel('Convites, 2 pendentes'), findsOneWidget);
      await _pump(tester, invitations: () async => [psiInvitation()]);
      expect(find.bySemanticsLabel('Convites, 1 pendente'), findsOneWidget);
      await _pump(tester, invitations: () async => []);
      expect(_badge, findsNothing);
      expect(
          find.descendant(
              of: _bar, matching: find.bySemanticsLabel('Convites')),
          findsOneWidget);
      semantics.dispose();
    });

    testWidgets('some na ficha, na escolha de paciente e a partir de 768 px',
        (tester) async {
      for (final location in [
        _file,
        _create,
        '$_invitations/new',
        _patients,
        _library,
      ]) {
        await _pump(tester, location: location);
        expect(_bar, findsNothing, reason: location);
        expect(_fab, findsNothing, reason: location);
      }
      await _pump(tester);
      _router.push(_patients, extra: PatientSelectionIntent.results);
      await _settle(tester);
      expect(_bar, findsNothing);
      _router.go(_patients, extra: PatientSelectionIntent.questionnaires);
      await _settle(tester);
      expect(_bar, findsNothing);

      for (final width in const [767.0]) {
        await _pump(tester, size: Size(width, 900));
        expect(_bar, findsOneWidget, reason: '$width');
        expect(tester.takeException(), isNull);
      }
      for (final width in const [768.0, 1366.0]) {
        await _pump(tester, size: Size(width, 900));
        expect(_bar, findsNothing, reason: '$width');
        expect(_section, findsNothing, reason: '$width');
        expect(_fab, findsNothing, reason: '$width');
        // O desktop segue com os dois blocos.
        expect(find.text('Avaliação e recursos'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      // Cruzando os 768 px nos dois sentidos.
      await _pump(tester);
      tester.view.physicalSize = const Size(1366, 768);
      await _settle(tester);
      expect(_bar, findsNothing);
      tester.view.physicalSize = _phone;
      await _settle(tester);
      expect(_bar, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a barra só soma o recuo de baixo do aparelho', (tester) async {
    await _pump(tester);
    final plain = tester.getSize(_bar).height;
    tester.view.padding = const FakeViewPadding(top: 40, bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 40, bottom: 24);
    addTearDown(tester.view.reset);
    await _settle(tester);
    expect(tester.getSize(_bar).height, plain + 24);
    expect(tester.getRect(_bar).bottom, _phone.height);
    // O botão continua acima da barra, sem folga dobrada.
    expect(tester.getRect(_bar).top - tester.getRect(_fab).bottom, 16);
  });

  group('Biblioteca no fim do início', () {
    testWidgets('título, três atalhos e os destinos de sempre',
        (tester) async {
      await _pump(tester);
      expect(_shortcut('Biblioteca'), findsOneWidget);
      expect(_shortcut('Questionários e recursos'), findsOneWidget);
      // Depois dos pacientes.
      expect(tester.getTopLeft(_shortcuts).dy,
          greaterThan(tester.getBottomLeft(_section).dy));

      await _tap(tester, _shortcut('Resultados dos questionários'));
      expect(_location(), _patients);
      expect(_extra(), PatientSelectionIntent.results);
      expect(_bar, findsNothing);
      _router.pop();
      await _settle(tester);
      expect(_location(), _home);

      await _tap(tester, _shortcut('Questionários'));
      expect(_location(), '/psychologist/questionnaires');
      _router.pop();
      await _settle(tester);

      await _tap(tester, _shortcut('Recursos terapêuticos'));
      expect(_location(), _patients);
      expect(_extra(), PatientSelectionIntent.therapyResources);
      _router.pop();
      await _settle(tester);
      expect(_bar, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('lado a lado quando cabe; um por linha com letra grande',
        (tester) async {
      const titles = [
        'Questionários',
        'Recursos terapêuticos',
        'Resultados dos questionários',
      ];
      List<Offset> corners() => [
            for (final title in titles) tester.getTopLeft(_shortcut(title)),
          ];

      for (final size in const [Size(412, 915), Size(360, 800)]) {
        await _pump(tester, size: size);
        final side = corners();
        expect(side.map((o) => o.dy).toSet(), hasLength(1), reason: '$size');
        expect(side.map((o) => o.dx).toSet(), hasLength(3), reason: '$size');
        // Nenhuma palavra é partida no meio.
        for (final word in ['Questionários', 'Resultados dos questionários']) {
          final text = tester.renderObject<RenderParagraph>(_shortcut(word));
          expect(text.size.width,
              greaterThanOrEqualTo(text.getMinIntrinsicWidth(double.infinity)),
              reason: '$word $size');
        }
        expect(tester.takeException(), isNull);
      }

      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(tester, size: const Size(360, 800));
      final stacked = corners();
      expect(stacked.map((o) => o.dx).toSet(), hasLength(1));
      expect(stacked.map((o) => o.dy).toSet(), hasLength(3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('não aparece no desktop', (tester) async {
      await _pump(tester, size: const Size(768, 900));
      expect(_shortcuts, findsNothing);
    });
  });

  group('página Biblioteca (a rota continua)', () {
    testWidgets('três entradas para as telas de hoje', (tester) async {
      await _pump(tester, location: _library);
      expect(find.byType(AppHeader), findsOneWidget);
      expect(find.text('Questionários e recursos'), findsOneWidget);
      expect(find.text('Instrumentos e liberação'), findsOneWidget);
      expect(find.text('Materiais e exercícios'), findsOneWidget);
      expect(find.text('Respostas e revisão'), findsOneWidget);
      expect(_bar, findsNothing);

      // O mesmo destino do antigo atalho "Resultados".
      await _tap(tester, find.text('Resultados dos questionários'));
      expect(_location(), _patients);
      expect(_extra(), PatientSelectionIntent.results);
      _router.pop();
      await _settle(tester);
      expect(_location(), _library);

      await _tap(tester, find.text('Questionários'));
      expect(_location(), '/psychologist/questionnaires');
      _router.pop();
      await _settle(tester);

      await _tap(tester, find.text('Recursos terapêuticos'));
      expect(_location(), _patients);
      expect(_extra(), PatientSelectionIntent.therapyResources);
    });

    test('só a psicóloga entra', () {
      expect(RouteAccess.isAllowed(_library, ProfileRole.psychologist), isTrue);
      for (final role in [ProfileRole.patient, ProfileRole.platformAdmin]) {
        expect(RouteAccess.isAllowed(_library, role), isFalse);
      }
    });

    testWidgets('a rota existe no roteador do app', (tester) async {
      final router = await _pumpApp(tester);
      router.go(_library);
      await _settle(tester);
      expect(find.byType(PsychologistLibraryPage), findsOneWidget);
      expect(_bar, findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  });

  testWidgets('voltar do Android em cada tela vai ao início; no início, sai',
      (tester) async {
    final exits = <String>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') exits.add(call.method);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    final router = await _pumpApp(tester);
    String location() =>
        router.routerDelegate.currentConfiguration.last.matchedLocation;
    expect(location(), _home);

    for (final target in [_invitations, _patients, _library]) {
      for (final system in [true, false]) {
        router.go(target);
        await _settle(tester);
        if (system) {
          await tester.binding.handlePopRoute();
        } else {
          // O voltar do roteador faz o mesmo.
          expect(await router.routerDelegate.popRoute(), isTrue);
        }
        await _settle(tester);
        expect(location(), _home, reason: '$target $system');
        expect(_selected(tester), 0);
        expect(exits, isEmpty, reason: target);
      }
    }
    // No início não há para onde voltar: o sistema fecha o app.
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(exits, ['SystemNavigator.pop']);
    expect(location(), _home);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('anel: dica e leitor de tela na lista e nos destaques',
      (tester) async {
    const label = 'Avaliação inicial: 17% preenchida';
    for (final location in [_home, _patients]) {
      await _pump(tester, location: location);
      final ring = find.byTooltip(label);
      expect(ring, findsOneWidget, reason: location);
      final semantics = tester.ensureSemantics();
      await tester.pump();
      // O cartão inteiro é lido de uma vez; a frase está nele.
      expect(find.bySemanticsLabel(RegExp(label)), findsWidgets,
          reason: location);
      semantics.dispose();
      // Segurar mostra a dica...
      await tester.ensureVisible(ring);
      await _settle(tester, 3);
      await tester.longPress(ring);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(label), findsOneWidget, reason: location);
      await _settle(tester, 30);
      // ...e tocar no anel continua abrindo a ficha.
      await _tap(tester, ring);
      expect(_location(), '/psychologist/patients/p2', reason: location);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('teclado aberto esconde a barra; aviso não cobre o botão',
      (tester) async {
    await _pump(tester, location: _invitations);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await _settle(tester);
    expect(_bar, findsNothing);
    tester.view.viewInsets = FakeViewPadding.zero;
    await _settle(tester);
    expect(_bar, findsOneWidget);
    expect(tester.takeException(), isNull);

    await _pump(tester);
    ScaffoldMessenger.of(tester.element(_section))
        .showSnackBar(const SnackBar(content: Text('Aviso fictício')));
    await _settle(tester);
    // O aviso flutua acima do botão, e o botão acima da barra.
    expect(tester.getRect(find.byType(SnackBar)).bottom,
        lessThanOrEqualTo(tester.getRect(_fab).top));
    expect(tester.getRect(_fab).bottom,
        lessThanOrEqualTo(tester.getRect(_bar).top));
  });

  testWidgets('tutorial do celular fala dos pacientes, da barra e da Biblioteca',
      (tester) async {
    await _pump(tester, tourSeen: false);
    expect(find.textContaining('Aqui no topo ficam as notificações'),
        findsOneWidget);
    await _tap(tester, find.text('Próximo'));
    expect(find.textContaining('aparecem até três'), findsOneWidget);
    expect(find.textContaining('carteira'), findsNothing);
    await _tap(tester, find.text('Próximo'));
    expect(
        find.textContaining(
            'Na barra de baixo ficam o Início e os Convites. A Biblioteca'),
        findsOneWidget);
    expect(find.textContaining('ficam Pacientes'), findsNothing);
    expect(find.textContaining('Avaliação e recursos'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('360 px com texto 1,3 e tema escuro sem estouro', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final dark in [false, true]) {
      for (final location in const [
        _home,
        _patients,
        _invitations,
        _library,
      ]) {
        await _pump(tester,
            size: const Size(360, 640), location: location, dark: dark);
        expect(
            _bar,
            location == _home || location == _invitations
                ? findsOneWidget
                : findsNothing,
            reason: location);
        expect(tester.takeException(), isNull, reason: '$location $dark');
        await tester.dragFrom(const Offset(180, 450), const Offset(0, -400));
        await _settle(tester);
        expect(tester.takeException(), isNull, reason: 'rolado $location');
      }
    }
  });
}

class _Auth extends AuthController {
  _Auth() : super(_DummyRef()) {
    state = const AsyncValue.data(psiProfile);
  }

  @override
  Future<void> loadProfile() async {}
}

class _DummyRef implements Ref {
  @override
  ProviderSubscription<T> listen<T>(
    ProviderListenable<T> provider,
    void Function(T? previous, T next) listener, {
    void Function(Object error, StackTrace stackTrace)? onError,
    bool? fireImmediately,
  }) =>
      _DummySub<T>();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DummySub<T> implements ProviderSubscription<T> {
  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
