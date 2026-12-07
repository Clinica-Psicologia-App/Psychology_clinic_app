// H1: o cabeçalho único (AppHeader) e as telas que o usam no celular.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_colors.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/presentation/psychologist_home_page.dart';
import 'package:terapia_esquema/features/auth/presentation/role_home_shell.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/patient_invitations/presentation/patient_invitations_page.dart';
import 'package:terapia_esquema/features/patient_timeline/domain/patient_timeline_event.dart';
import 'package:terapia_esquema/features/patient_timeline/presentation/patient_timeline_page.dart';
import 'package:terapia_esquema/features/patient_timeline/providers/patient_timeline_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/presentation/patient_details_page.dart';
import 'package:terapia_esquema/features/patients/presentation/patients_page.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/patient_context_header.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/psychologist_questionnaires_page.dart';
import 'package:terapia_esquema/shared/widgets/app_header/app_header_painters.dart';
import 'package:terapia_esquema/shared/widgets/app_header/app_header_scroll.dart';
import 'package:terapia_esquema/shared/widgets/app_page_header.dart';

import 'psychologist_desktop_fixtures.dart';

const _patient = UserProfile(
  id: 'p3',
  clinicId: 'c1',
  role: ProfileRole.patient,
  fullName: 'Marina Exemplo',
  email: 'usuario3@example.com',
  isActive: true,
);

const _inset = 32.0;
const _phone = Size(412, 915);
const _psi = ProfileRole.psychologist;

final _header = find.byType(AppHeader);
final _panel = find.byKey(const ValueKey('app-header-panel'));

void _view(WidgetTester tester, [Size size = _phone]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.view.padding = const FakeViewPadding(top: _inset);
  tester.view.viewPadding = const FakeViewPadding(top: _inset);
  addTearDown(tester.view.reset);
}

void _reduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Future<void> _settle(WidgetTester tester, [int n = 15]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Widget _app(Widget home) => ProviderScope(
      child: MaterialApp(theme: AppTheme.light, home: home),
    );

Widget _page(AppHeader header) => Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppHeader(header: header),
          const SliverToBoxAdapter(child: SizedBox(height: 1600)),
        ],
      ),
    );

AppHeader _sample(AppHeaderLevel level, {ProfileRole role = _psi}) => AppHeader(
      level: level,
      role: role,
      title: 'Tela fictícia',
      subtitle: 'Marina Exemplo',
      content: switch (level) {
        AppHeaderLevel.home => const AppHeaderGreeting(
            avatar: CircleAvatar(radius: 31),
            name: 'Helena',
            summary: 'Resumo fictício do dia.',
          ),
        AppHeaderLevel.section => const AppHeaderSummary(
            highlight: '5',
            text: ' pacientes ativos hoje',
            chips: [AppHeaderChip('Ativos', value: '5')],
          ),
        AppHeaderLevel.patient => const AppHeaderPerson(
            avatar: CircleAvatar(radius: 27),
            name: 'Marina Exemplo',
            chips: [AppHeaderChip('Ativo', positive: true)],
          ),
        AppHeaderLevel.form => null,
      },
    );

/// Guarda os objetos de desenho que o painter entrega ao canvas.
class _SpyCanvas implements Canvas {
  final paints = Set<Paint>.identity();
  final paths = Set<Path>.identity();
  final shaders = Set<Shader>.identity();
  var draws = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    for (final argument in invocation.positionalArguments) {
      if (argument is Path) paths.add(argument);
      if (argument is Paint) {
        draws++;
        paints.add(argument);
        final shader = argument.shader;
        if (shader != null) shaders.add(shader);
      }
    }
    return null;
  }
}

BoxDecoration _decoration(WidgetTester tester) =>
    tester.widget<DecoratedBox>(_panel).decoration as BoxDecoration;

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

  setUp(() => SharedPreferences.setMockInitialValues({
        for (final id in [
          'tour_esquemas_paciente',
          'tour_esquemas_entrada',
          'tour_ficha_paciente',
          'tour_home_paciente',
          'tour_home_psicologo',
          'tour_linha_do_tempo',
          'tour_pacientes',
        ])
          'coach_seen_$id': true,
      }));

  group('níveis', () {
    for (final (level, height) in const [
      (AppHeaderLevel.home, 228.0),
      (AppHeaderLevel.section, 158.0),
      (AppHeaderLevel.patient, 178.0),
      (AppHeaderLevel.form, 56.0),
    ]) {
      testWidgets('${level.name}: altura aberta soma a barra de status',
          (tester) async {
        _view(tester);
        await tester.pumpWidget(_app(_page(_sample(level))));
        await _settle(tester);
        expect(tester.getSize(_header), Size(412, height + _inset));
        expect(find.byTooltip('Voltar'),
            level == AppHeaderLevel.home ? findsNothing : findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('painel encostado no topo e nas laterais; encolhe para 64',
        (tester) async {
      _view(tester);
      await tester.pumpWidget(_app(_page(_sample(AppHeaderLevel.patient))));
      await _settle(tester);
      var panel = tester.getRect(_panel);
      expect(panel.topLeft, Offset.zero);
      expect(panel.right, 412);
      expect(panel.bottom, 178 + _inset - 16);
      expect(_decoration(tester).borderRadius,
          const BorderRadius.vertical(bottom: Radius.circular(24)));
      expect(find.text('Marina Exemplo'), findsOneWidget);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await _settle(tester);
      panel = tester.getRect(_panel);
      expect(panel, const Rect.fromLTWH(0, 0, 412, 64 + _inset));
      expect(_decoration(tester).borderRadius,
          const BorderRadius.vertical(bottom: Radius.zero));
      // Preso no topo; o nome passa para baixo do título.
      expect(tester.getTopLeft(_header), Offset.zero);
      expect(find.text('Tela fictícia'), findsOneWidget);
      expect(find.text('Marina Exemplo').hitTestable(), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
    });

    testWidgets(
        'corpo com rolagem própria encolhe o cabeçalho e não fica por '
        'baixo dele', (tester) async {
      _view(tester);
      await tester.pumpWidget(_app(Scaffold(
        body: AppHeaderScroll(
          header: _sample(AppHeaderLevel.patient),
          body: Column(children: [
            Expanded(
              child: ListView.builder(
                padding: EdgeInsets.zero,
                itemCount: 40,
                itemBuilder: (_, i) =>
                    SizedBox(height: 60, child: Text('item $i')),
              ),
            ),
            const SizedBox(key: ValueKey('rodape'), height: 50),
          ]),
        ),
      )));
      await _settle(tester);
      expect(tester.getTopLeft(find.text('item 0')).dy, 178 + _inset);
      // O rodapé fica sempre na tela, aberto ou encolhido.
      Rect footer() => tester.getRect(find.byKey(const ValueKey('rodape')));
      expect(footer().bottom, 915);

      await tester.drag(find.text('item 3'), const Offset(0, -700));
      await _settle(tester);
      expect(tester.getSize(_header).height, 64 + _inset);
      expect(footer().bottom, 915);
      expect(find.byType(Scrollable), findsWidgets);

      await tester.drag(find.byType(ListView), const Offset(0, 2000));
      await _settle(tester);
      expect(tester.getSize(_header).height, 178 + _inset);
      expect(tester.getTopLeft(find.text('item 0')).dy, 178 + _inset);
      expect(tester.takeException(), isNull);
    });
  });

  group('voltar', () {
    testWidgets('alvo de 48 px, rótulo "Voltar", no mesmo lugar nos níveis',
        (tester) async {
      _view(tester);
      final semantics = tester.ensureSemantics();
      final places = <Offset>[];
      for (final level in const [
        AppHeaderLevel.section,
        AppHeaderLevel.patient,
      ]) {
        await tester.pumpWidget(_app(_page(_sample(level))));
        await _settle(tester);
        final back = find.byType(AppBackButton);
        expect(tester.getSize(back), const Size(48, 48));
        expect(find.bySemanticsLabel('Voltar'), findsOneWidget);
        expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
        places.add(tester.getTopLeft(back));
      }
      expect(places[0], places[1]);
      semantics.dispose();
    });

    testWidgets('com histórico volta uma tela', (tester) async {
      _view(tester);
      await tester.pumpWidget(_app(Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _page(_sample(AppHeaderLevel.section)),
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      )));
      await tester.tap(find.text('abrir'));
      await _settle(tester);
      await tester.tap(find.byTooltip('Voltar'));
      await _settle(tester);
      expect(find.text('abrir'), findsOneWidget);
      expect(_header, findsNothing);
    });

    for (final (role, home) in const [
      (ProfileRole.psychologist, '/psychologist'),
      (ProfileRole.patient, '/patient'),
      (ProfileRole.platformAdmin, '/platform'),
    ]) {
      testWidgets('sem histórico vai ao início: ${role.name}', (tester) async {
        _view(tester);
        final router = GoRouter(initialLocation: '/solta', routes: [
          GoRoute(
            path: '/solta',
            builder: (_, __) =>
                _page(_sample(AppHeaderLevel.section, role: role)),
          ),
          GoRoute(path: home, builder: (_, __) => Text('início $home')),
        ]);
        await tester.pumpWidget(ProviderScope(
          child: MaterialApp.router(routerConfig: router),
        ));
        await _settle(tester);
        await tester.tap(find.byTooltip('Voltar'));
        await _settle(tester);
        expect(find.text('início $home'), findsOneWidget);
      });
    }

    testWidgets('respeita a tela que segura a saída e o voltar próprio',
        (tester) async {
      _view(tester);
      var blocked = 0;
      var custom = 0;
      final router = GoRouter(initialLocation: '/form', routes: [
        GoRoute(
          path: '/form',
          builder: (_, __) => PopScope(
            canPop: false,
            onPopInvokedWithResult: (_, __) => blocked++,
            child: _page(_sample(AppHeaderLevel.section)),
          ),
        ),
        GoRoute(
          path: '/proprio',
          builder: (_, __) => _page(AppHeader(
            level: AppHeaderLevel.section,
            role: _psi,
            onBack: () => custom++,
          )),
        ),
        GoRoute(
            path: '/psychologist', builder: (_, __) => const Text('início')),
      ]);
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp.router(routerConfig: router),
      ));
      await _settle(tester);
      await tester.tap(find.byTooltip('Voltar'));
      await _settle(tester);
      expect(blocked, 1);
      expect(find.text('início'), findsNothing);
      router.go('/proprio');
      await _settle(tester);
      await tester.tap(find.byTooltip('Voltar'));
      await _settle(tester);
      expect(custom, 1);
      expect(find.text('início'), findsNothing);
    });
  });

  group('movimento', () {
    testWidgets('reduzir movimento: estado final, sem ticker', (tester) async {
      _view(tester);
      _reduceMotion(tester);
      for (final level in AppHeaderLevel.values) {
        await tester.pumpWidget(_app(_page(_sample(level))));
        await tester.pump();
        expect(tester.hasRunningAnimations, isFalse, reason: level.name);
        expect(tester.binding.transientCallbackCount, 0, reason: level.name);
      }
    });

    testWidgets('movimento contínuo só no início aberto', (tester) async {
      _view(tester);
      await tester.pumpWidget(_app(_page(_sample(AppHeaderLevel.section))));
      // Termina: só há a entrada.
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(_page(_sample(AppHeaderLevel.home))));
      await _settle(tester, 20);
      expect(tester.hasRunningAnimations, isTrue);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.getSize(_header).height, 64 + _inset);
    });

    testWidgets('fora da tela nada anima', (tester) async {
      _view(tester);
      await tester.pumpWidget(_app(_page(_sample(AppHeaderLevel.home))));
      await _settle(tester, 20);
      Navigator.of(tester.element(_header)).push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()),
      );
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('cenário sem objetos novos por quadro', () {
    const size = Size(412, 194);
    // Um painter novo por quadro, como quando o cabeçalho se reconstrói.
    void frame(
      _SpyCanvas canvas,
      AppHeaderSceneryCache cache, {
      required double time,
      double collapse = 0,
      Size at = size,
    }) =>
        AppHeaderSceneryPainter(
          cache: cache,
          accent: AppColors.turquoise,
          collapse: collapse,
          entrance: const AlwaysStoppedAnimation(1),
          ambient: AlwaysStoppedAnimation(time),
        ).paint(canvas, at);

    test('parado o tamanho, os mesmos Paint, Path e Shader', () {
      final cache = AppHeaderSceneryCache();
      final canvas = _SpyCanvas();
      frame(canvas, cache, time: 0);
      final builds = cache.builds;
      final draws = canvas.draws;
      final paints = canvas.paints.length;
      expect(draws, greaterThan(20), reason: 'formas, rede, brilho e fio');
      expect(paints, 5);
      expect(canvas.paths, hasLength(1));
      expect(canvas.shaders, hasLength(2), reason: 'máscara e brilho');

      for (var i = 1; i <= 120; i++) {
        frame(canvas, cache, time: i / 120, collapse: (i % 5) / 10);
      }
      expect(canvas.draws, greaterThan(draws * 100));
      expect(cache.builds, builds);
      expect(canvas.paints, hasLength(paints));
      expect(canvas.paths, hasLength(1));
      expect(canvas.shaders, hasLength(2));
    });

    test('muda o tamanho: só o shader do brilho é refeito, uma vez', () {
      final cache = AppHeaderSceneryCache();
      final canvas = _SpyCanvas();
      frame(canvas, cache, time: 0);
      final builds = cache.builds;
      for (var i = 0; i < 20; i++) {
        frame(canvas, cache, time: i / 20, at: const Size(360, 120));
      }
      expect(cache.builds, builds + 1);
      expect(canvas.paints, hasLength(5));
      expect(canvas.shaders, hasLength(3));
    });

    testWidgets('na tela: o início em movimento não cria nada', (tester) async {
      _view(tester);
      await tester.pumpWidget(_app(_page(_sample(AppHeaderLevel.home))));
      await _settle(tester, 20);
      AppHeaderSceneryPainter painter() => tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<AppHeaderSceneryPainter>()
          .single;
      final cache = painter().cache;
      final builds = cache.builds;
      expect(builds, greaterThan(0));
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.hasRunningAnimations, isTrue);
      expect(painter().cache, same(cache));
      expect(cache.builds, builds);
    });
  });

  group('ambiente', () {
    testWidgets('terapeuta e admin em azul, paciente em lilás', (tester) async {
      _view(tester);
      for (final (role, color) in const [
        (ProfileRole.psychologist, AppColors.blue),
        (ProfileRole.platformAdmin, AppColors.blue),
        (ProfileRole.patient, AppColors.purple),
      ]) {
        await tester.pumpWidget(
            _app(_page(_sample(AppHeaderLevel.section, role: role))));
        await _settle(tester);
        final gradient = _decoration(tester).gradient! as LinearGradient;
        expect(gradient.colors.last, Color.lerp(AppColors.navy, color, 0.92),
            reason: role.name);
      }
    });

    testWidgets('a cor não muda com o gênero do paciente', (tester) async {
      final colors = <List<Color>>[];
      for (final gender in ['female', 'male', null]) {
        _view(tester);
        await tester.pumpWidget(ProviderScope(
          key: UniqueKey(),
          overrides: [
            patientDetailProvider.overrideWith((ref, id) async => Patient(
                id: id,
                fullName: 'Pessoa Fictícia',
                gender: gender,
                isActive: true)),
            patientsDataCompletionProvider.overrideWith((ref) async => {}),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(
              body: PatientContextHeader(
                  patientId: 'p', pageTitle: 'Tela', role: _psi),
            ),
          ),
        ));
        await _settle(tester);
        colors.add((_decoration(tester).gradient! as LinearGradient).colors);
      }
      expect(colors[1], colors[0]);
      expect(colors[2], colors[0]);
    });
  });

  testWidgets('duas ações em ícone; as demais em "Mais opções"',
      (tester) async {
    _view(tester);
    final taps = <String>[];
    AppHeaderAction action(String label, {bool inMenu = false}) =>
        AppHeaderAction(
          label: label,
          icon: Icons.star,
          inMenu: inMenu,
          onPressed: () => taps.add(label),
        );
    await tester.pumpWidget(_app(_page(AppHeader(
      level: AppHeaderLevel.section,
      role: _psi,
      title: 'Tela',
      actions: [
        action('Atualizar', inMenu: true),
        action('Uma'),
        action('Duas'),
        action('Três'),
      ],
    ))));
    await _settle(tester);
    expect(find.byTooltip('Uma'), findsOneWidget);
    expect(find.byTooltip('Duas'), findsOneWidget);
    expect(find.byTooltip('Três'), findsNothing);
    await tester.tap(find.byTooltip('Uma'));
    await tester.tap(find.byTooltip('Mais opções'));
    await _settle(tester);
    expect(find.text('Atualizar'), findsOneWidget);
    await tester.tap(find.text('Três'));
    await _settle(tester);
    expect(taps, ['Uma', 'Três']);
  });

  group('cabeçalho do paciente', () {
    Future<void> pump(
      WidgetTester tester, {
      ProfileRole role = _psi,
      Future<Patient?> Function()? patient,
      bool active = true,
    }) async {
      _view(tester);
      await tester.pumpWidget(psiApp(
        GoRouter(routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => Scaffold(
              body: PatientContextHeader(
                  patientId: 'p3', pageTitle: 'Linha do Tempo', role: role),
            ),
          ),
        ]),
        completion: psiCompletion,
        overrides: [
          patientDetailProvider.overrideWith((ref, id) => patient == null
              ? Future.value(psiMarina(active: active))
              : patient()),
        ],
      ));
      await _settle(tester);
    }

    testWidgets('anel com o número da lista só para a psicóloga',
        (tester) async {
      await pump(tester);
      expect(find.text('100'), findsOneWidget);
      const ring = 'Avaliação inicial: 100% preenchida';
      expect(find.byTooltip(ring), findsOneWidget);
      // Leitor de tela: uma frase, sem o número solto.
      final semantics = tester.ensureSemantics();
      await tester.pump();
      expect(find.bySemanticsLabel(ring), findsOneWidget);
      expect(find.bySemanticsLabel('100'), findsNothing);
      semantics.dispose();
      // Um toque no anel mostra a dica.
      expect(find.text(ring), findsNothing);
      await tester.tap(find.byTooltip(ring));
      await _settle(tester, 5);
      expect(find.text(ring), findsOneWidget);
      expect(find.text('Dra. Helena Exemplo'), findsOneWidget);
      for (final role in [ProfileRole.patient, ProfileRole.platformAdmin]) {
        await pump(tester, role: role);
        expect(find.text('100'), findsNothing, reason: role.name);
      }
      await pump(tester, active: false);
      expect(find.text('100'), findsNothing);
      expect(find.text('Paciente inativo'), findsOneWidget);
    });

    testWidgets('carregando e erro mantêm o cabeçalho e o voltar',
        (tester) async {
      for (final patient in <Future<Patient?> Function()>[
        () => Completer<Patient?>().future,
        () async => throw StateError('x'),
        () async => null,
      ]) {
        await pump(tester, patient: patient);
        expect(find.text('Linha do Tempo'), findsOneWidget);
        expect(find.byTooltip('Voltar'), findsOneWidget);
        expect(tester.getSize(_header).height, 178 + _inset);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('carregando e erro ao identificar o paciente', (tester) async {
      _view(tester);
      for (final id in <Future<String> Function()>[
        () => Completer<String>().future,
        () async => throw StateError('x'),
      ]) {
        await tester.pumpWidget(psiApp(
          GoRouter(routes: [
            GoRoute(path: '/', builder: (_, __) => const PatientTimelinePage()),
          ]),
          overrides: [
            myPatientIdProvider.overrideWith((ref) => id()),
            patientTimelineRepositoryProvider
                .overrideWith((ref) => throw StateError('sem rede')),
          ],
        ));
        await _settle(tester);
        expect(_header, findsOneWidget);
        expect(find.text('Linha do Tempo'), findsOneWidget);
        expect(find.byTooltip('Voltar'), findsOneWidget);
        expect(find.byType(AppBar), findsNothing);
      }
    });
  });

  group('telas', () {
    final screens = <String, (Widget, ProfileRole)>{
      'início da psicóloga': (const PsychologistHomePage(), _psi),
      'início do paciente': (
        const RoleHomeShell(
            title: 'EsquemaCore',
            subtitle: 'Sua jornada',
            role: ProfileRole.patient),
        ProfileRole.patient
      ),
      'pacientes': (const PatientsPage(role: _psi), _psi),
      'ficha': (const PatientDetailsPage(role: _psi, patientId: 'p3'), _psi),
      'convites': (const PatientInvitationsPage(role: _psi), _psi),
      'questionários': (const PsychologistQuestionnairesPage(), _psi),
      'linha do tempo': (
        const StaffPatientTimelinePage(role: _psi, patientId: 'p3'),
        _psi
      ),
    };

    Future<void> pump(
        WidgetTester tester, Widget screen, ProfileRole role) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(psiApp(
        GoRouter(routes: [GoRoute(path: '/', builder: (_, __) => screen)]),
        profile: role == ProfileRole.patient ? _patient : psiProfile,
        completion: psiCompletion,
        // Convites suficientes para a lista rolar.
        invitations: () async =>
            [for (var i = 0; i < 8; i++) psiInvitation(id: 'inv-$i')],
        overrides: [
          patientDetailProvider.overrideWith((ref, id) async => psiMarina(
              name: 'Marina Exemplo de Nome Bastante Comprido Fictício')),
          patientVitalsProvider.overrideWith((ref, id) async => psiVitals),
          staffPatientTimelineProvider
              .overrideWith((ref, ctx) async => <PatientTimelineEvent>[]),
        ],
      ));
      await _settle(tester, 20);
    }

    for (final MapEntry(key: name, value: (screen, role)) in screens.entries) {
      testWidgets('$name em 360 px e texto 1,3, aberto e rolado',
          (tester) async {
        _view(tester, const Size(360, 780));
        _reduceMotion(tester);
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pump(tester, screen, role);
        expect(_header, findsOneWidget);
        expect(find.byType(AppBar), findsNothing);
        expect(tester.takeException(), isNull, reason: 'aberto');
        final open = tester.getSize(_header).height;

        await tester.dragFrom(const Offset(180, 600), const Offset(0, -500));
        await _settle(tester);
        expect(tester.takeException(), isNull, reason: 'rolado');
        expect(tester.getTopLeft(_header), Offset.zero);
        expect(tester.getSize(_header).height, lessThan(open));
      });
    }

    // De 768 a 1023: cabeçalho novo onde já valia o do celular (paciente,
    // admin e módulos do paciente); a psicóloga tem as telas de desktop, na
    // casca dela. De 1024 em diante: barras compactas.
    for (final width in const [800.0, 1023.0, 1024.0]) {
      testWidgets('largura ${width.toInt()}', (tester) async {
        _reduceMotion(tester);
        final compact = width >= 1024;

        Future<void> check(String name) async {
          expect(_header, compact ? findsNothing : findsOneWidget,
              reason: name);
          expect(tester.takeException(), isNull, reason: name);
          if (!compact) {
            // Encostado nas bordas da área de conteúdo.
            expect(
                tester.getRect(_panel).topLeft, tester.getRect(_header).topLeft,
                reason: name);
            expect(tester.getRect(_panel).right, tester.getRect(_header).right,
                reason: name);
            expect(tester.getRect(_header).right, width, reason: name);
          }
          await tester.dragFrom(Offset(width / 2, 700), const Offset(0, -500));
          await _settle(tester);
          expect(tester.takeException(), isNull, reason: '$name rolado');
        }

        for (final (name, screen, role) in <(String, Widget, ProfileRole)>[
          (
            'início do paciente',
            screens['início do paciente']!.$1,
            ProfileRole.patient
          ),
          (
            'pacientes (admin)',
            const PatientsPage(role: ProfileRole.platformAdmin),
            ProfileRole.platformAdmin
          ),
          (
            'ficha (admin)',
            const PatientDetailsPage(
                role: ProfileRole.platformAdmin, patientId: 'p3'),
            ProfileRole.platformAdmin
          ),
        ]) {
          _view(tester, Size(width, 900));
          await pump(tester, screen, role);
          await check(name);
        }

        // Psicóloga nas rotas reais, dentro da casca.
        Future<void> open(String location) async {
          _view(tester, Size(width, 900));
          final router = psiRouter(
            location,
            ficha: (_, __) => screens['ficha']!.$1,
            patientRoutes: [
              GoRoute(
                  path: 'timeline',
                  builder: (_, __) => screens['linha do tempo']!.$1),
            ],
          );
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(psiApp(
            router,
            completion: psiCompletion,
            overrides: [
              patientDetailProvider
                  .overrideWith((ref, id) async => psiMarina()),
              patientVitalsProvider.overrideWith((ref, id) async => psiVitals),
              staffPatientTimelineProvider
                  .overrideWith((ref, ctx) async => <PatientTimelineEvent>[]),
            ],
          ));
          await _settle(tester, 20);
        }

        for (final location in const [
          '/psychologist',
          '/psychologist/patients',
          '/psychologist/patients/p3',
          '/psychologist/patient-invitations',
          '/psychologist/questionnaires',
        ]) {
          // Anterior ao H1 e fora dele: em 1023 px as 5 linhas do esqueleto
          // de carregamento da tabela de Pacientes (desktop) estouram. Só
          // esse erro, nessa quantidade, é separado; qualquer outro reprova.
          var skeleton = 0;
          final report = FlutterError.onError!;
          FlutterError.onError = (details) {
            // O texto é lido agora: depois a linha já saiu da árvore.
            final text = '$details';
            final expected = details.library == 'rendering library' &&
                details.exceptionAsString() ==
                    'A RenderFlex overflowed by 89 pixels on the right.' &&
                // O `Row` do `_SkeletonRow`, e nenhum outro.
                text.contains('desktop_patients_view.dart:768:20');
            expected ? skeleton++ : report(details);
          };
          try {
            await open(location);
          } finally {
            FlutterError.onError = report;
          }
          expect(_header, findsNothing, reason: location);
          expect(tester.takeException(), isNull, reason: location);
          expect(
            skeleton,
            width == 1023 && location == '/psychologist/patients' ? 5 : 0,
            reason: location,
          );
        }
        // Módulo do paciente: fora das telas de desktop.
        await open('/psychologist/patients/p3/timeline');
        await check('linha do tempo (psicóloga)');
      });
    }

    testWidgets('telas largas seguem com as barras compactas', (tester) async {
      for (final MapEntry(value: (screen, role)) in screens.entries) {
        _view(tester, const Size(1280, 800));
        await pump(tester, screen, role);
        expect(_header, findsNothing, reason: '$screen');
      }
    });

    testWidgets('linha do tempo: barra, título da linha e botão no celular',
        (tester) async {
      _view(tester);
      await pump(tester, screens['linha do tempo']!.$1, _psi);
      expect(find.text('Linha do Tempo'), findsOneWidget);
      // Protótipo da linha horizontal: título com o sol/lua, sem cartão.
      expect(find.text('Linha do tempo clínica'), findsOneWidget);
      expect(find.text('Novo evento'), findsOneWidget);
      expect(find.byType(AppPageHeader), findsNothing);
    });

    testWidgets('início sem a palavra "carteira" no cabeçalho', (tester) async {
      for (final name in ['início da psicóloga', 'pacientes']) {
        _view(tester);
        await pump(tester, screens[name]!.$1, _psi);
        expect(
          find.descendant(
              of: _header,
              matching: find
                  .textContaining(RegExp('carteira', caseSensitive: false))),
          findsNothing,
          reason: name,
        );
      }
    });
  });
}
