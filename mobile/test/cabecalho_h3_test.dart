// H3: o cabeçalho único nas telas que faltavam, sem a faixa abaixo dele e sem
// a linha sob o título dos formulários. Só dados fictícios.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:terapia_esquema/features/auth/presentation/update_password_page.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_data.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_person.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_relationship.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_relationship_type.dart';
import 'package:terapia_esquema/features/genogram/presentation/genogram_person_detail_page.dart';
import 'package:terapia_esquema/features/genogram/presentation/genogram_relationship_detail_page.dart';
import 'package:terapia_esquema/features/genogram/presentation/genogram_relationship_form_page.dart';
import 'package:terapia_esquema/features/genogram/providers/genogram_providers.dart';
import 'package:terapia_esquema/features/life_story/presentation/widgets/flow_ui.dart';
import 'package:terapia_esquema/features/patient_library/presentation/patient_library_page.dart';
import 'package:terapia_esquema/features/patient_library/providers/patient_library_providers.dart';
import 'package:terapia_esquema/features/platform_admin/presentation/platform_admin_home_page.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';
import 'package:terapia_esquema/features/psychoeducation/domain/psychoeducation_module.dart';
import 'package:terapia_esquema/features/psychoeducation/presentation/psychoeducation_journey_page.dart';
import 'package:terapia_esquema/features/psychoeducation/providers/psychoeducation_providers.dart';
import 'package:terapia_esquema/shared/widgets/app_header/app_header_scroll.dart';
import 'package:terapia_esquema/shared/widgets/app_scaffold.dart';

import 'psychologist_desktop_fixtures.dart';

const _inset = 32.0;
const _phone = Size(360, 780);
const _patient = ProfileRole.patient;

const _patientProfile = UserProfile(
  id: 'p3',
  clinicId: 'c1',
  role: _patient,
  fullName: 'Marina Exemplo',
  email: 'usuario3@example.com',
  isActive: true,
);

const _adminProfile = UserProfile(
  id: 'a1',
  clinicId: 'c1',
  role: ProfileRole.platformAdmin,
  fullName: 'Administradora Fictícia de Nome Comprido',
  email: 'usuario9@example.com',
  isActive: true,
);

GenogramPerson _person(String id, String name) => GenogramPerson(
      id: id,
      clinicId: 'c1',
      patientId: 'p3',
      fullName: name,
      isDeceased: false,
      isSensitive: false,
      createdAt: DateTime(2026, 1, 5),
      updatedAt: DateTime(2026, 1, 5),
    );

final _relationship = GenogramRelationship(
  id: 'rel1',
  clinicId: 'c1',
  patientId: 'p3',
  personAId: 'g1',
  personBId: 'g2',
  relationshipType: GenogramRelationshipType.values.first,
  isSensitive: false,
  createdAt: DateTime(2026, 1, 5),
  updatedAt: DateTime(2026, 1, 5),
);

final _family = GenogramData(
  people: [
    _person('g1', 'Pessoa Fictícia Um'),
    _person('g2', 'Pessoa Fictícia Dois'),
  ],
  relationships: [_relationship],
);

/// Módulos bastantes para a jornada rolar numa tela larga.
final _modules = [
  for (var i = 1; i <= 16; i++)
    PsychoeducationModule(
      id: 'm$i',
      number: i,
      stage: PsychoeducationStage.values[(i - 1) % 4].label,
      title: 'Módulo fictício $i',
    ),
];

class _Family extends MyGenogramNotifier {
  @override
  Future<GenogramData> build() async => _family;
}

final _header = find.byType(AppHeader);

void _view(
  WidgetTester tester, {
  Size size = _phone,
  double textScale = 1.3,
}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: _inset);
  tester.view.viewPadding = const FakeViewPadding(top: _inset);
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Abre [screen] sobre uma tela anterior, para o voltar ter histórico.
Future<GoRouter> _open(
  WidgetTester tester,
  Widget screen, {
  UserProfile profile = _patientProfile,
  List<Override> overrides = const [],
}) async {
  final router = GoRouter(routes: [
    GoRoute(
      path: '/',
      builder: (_, __) => const Scaffold(body: Text('ANTERIOR')),
      routes: [GoRoute(path: 'tela', builder: (_, __) => screen)],
    ),
  ]);
  await tester.pumpWidget(psiApp(
    router,
    profile: profile,
    overrides: overrides,
  ));
  unawaited(router.push('/tela'));
  await _settle(tester);
  return router;
}

Future<void> _back(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Voltar'));
  await _settle(tester);
  expect(find.text('ANTERIOR'), findsOneWidget);
}

/// O texto inteiro aparece: nada cortado por limite de linhas.
void _whole(WidgetTester tester, String text) {
  final finder = find.textContaining(text, findRichText: true);
  expect(finder, findsOneWidget, reason: text);
  final paragraph = tester.renderObject<RenderParagraph>(
    find
            .descendant(of: finder, matching: find.byType(RichText))
            .evaluate()
            .isEmpty
        ? finder
        : find.descendant(of: finder, matching: find.byType(RichText)),
  );
  expect(paragraph.didExceedMaxLines, isFalse, reason: 'cortado: $text');
}

void main() {
  setUpAll(() async {
    // Letras reais: sem isto o teste mede com a fonte quadrada.
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      final file = File('assets/fonts/$f');
      if (file.existsSync()) {
        await ui.loadFontFromList(file.readAsBytesSync(),
            fontFamily: 'Poppins');
      }
    }
  });

  group('sem faixa abaixo do cabeçalho', () {
    const background = Color(0xFFEAEEF8);

    // O início tem sol ou lua conforme a hora: cada período é um caso, com e
    // sem saudação (carregando/erro, o cabeçalho baixo).
    for (final (level, role, hour, greeting) in const [
      (AppHeaderLevel.home, ProfileRole.psychologist, 9, false),
      (AppHeaderLevel.home, ProfileRole.psychologist, 14, false),
      (AppHeaderLevel.home, ProfileRole.psychologist, 21, false),
      (AppHeaderLevel.home, ProfileRole.psychologist, 9, true),
      (AppHeaderLevel.home, ProfileRole.psychologist, 14, true),
      (AppHeaderLevel.home, ProfileRole.psychologist, 21, true),
      (AppHeaderLevel.section, ProfileRole.psychologist, 14, false),
      (AppHeaderLevel.patient, ProfileRole.patient, 14, false),
    ]) {
      final when = level == AppHeaderLevel.home
          ? ' às $hour h${greeting ? ' com saudação' : ''}'
          : '';
      testWidgets('${level.name}$when: abaixo do painel só o fundo da tela',
          (tester) async {
        final now = DateTime(2026, 1, 5, hour);
        // Sombras desenhadas como no aparelho.
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = true);
        _view(tester, size: const Size(412, 600), textScale: 1);
        await tester.pumpWidget(RepaintBoundary(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Material(
              color: background,
              child: Column(
                children: [
                  AppHeader(
                    level: level,
                    role: role,
                    title: 'Convites',
                    now: now,
                    content: greeting
                        ? AppHeaderGreeting(
                            avatar: const CircleAvatar(radius: 31),
                            name: 'Helena',
                            summary: 'Resumo fictício do dia.',
                            now: now,
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ));
        await _settle(tester);
        final panel =
            tester.getRect(find.byKey(const ValueKey('app-header-panel')));
        final top = panel.bottom.ceil() + 1;
        final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byType(RepaintBoundary).first);
        late Uint8List pixels;
        await tester.runAsync(() async {
          final image = await boundary.toImage();
          final data =
              await image.toByteData(format: ui.ImageByteFormat.rawRgba);
          pixels = data!.buffer.asUint8List();
          image.dispose();
        });
        // Do fim do painel até bem depois do fim do cabeçalho.
        for (var y = top; y < top + 40; y++) {
          for (var x = 0; x < 412; x += 2) {
            final i = (y * 412 + x) * 4;
            expect(
              (pixels[i], pixels[i + 1], pixels[i + 2]),
              (0xEA, 0xEE, 0xF8),
              reason: 'pixel $x,$y',
            );
          }
        }
        if (level == AppHeaderLevel.home) {
          // O céu da hora pedida está mesmo na tela.
          expect(
            find.byKey(
                ValueKey('app-header-sky-${AppHeaderPeriod.of(now).name}')),
            findsOneWidget,
          );
        }
        debugDisableShadows = true;
      });
    }
  });

  group('formulários', () {
    const screen = AppScaffold(
      title: 'Novo paciente',
      subtitle: 'Dados fictícios',
      accent: Colors.blue,
      body: Text('CORPO'),
    );

    testWidgets('barra de 56 px, sem linha sob o título, com o voltar único',
        (tester) async {
      _view(tester);
      await _open(tester, screen);
      final bar = tester.widget<AppBar>(find.byType(AppBar));
      expect(bar.bottom, isNull);
      expect(bar.shadowColor, isNull);
      expect(tester.getSize(find.byType(AppBar)).height, 56 + _inset);
      expect(find.byType(AppFormBar), findsOneWidget);
      expect(find.byType(AppBackButton), findsOneWidget);
      expect(find.text('Novo paciente'), findsOneWidget);
      expect(find.text('Dados fictícios'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _back(tester);
    });

    testWidgets('telas largas: barra de antes, também sem a linha',
        (tester) async {
      _view(tester, size: const Size(1280, 800), textScale: 1);
      await _open(tester, screen);
      expect(find.byType(AppFormBar), findsNothing);
      expect(tester.widget<AppBar>(find.byType(AppBar)).bottom, isNull);
    });

    testWidgets('sem histórico, o voltar leva à entrada do app',
        (tester) async {
      _view(tester);
      final router = GoRouter(initialLocation: '/solta', routes: [
        GoRoute(
            path: '/',
            builder: (_, __) => const Scaffold(body: Text('ENTRADA'))),
        GoRoute(path: '/solta', builder: (_, __) => screen),
      ]);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await _settle(tester);
      await tester.tap(find.byTooltip('Voltar'));
      await _settle(tester);
      expect(find.text('ENTRADA'), findsOneWidget);
    });
  });

  testWidgets('troca de senha sem histórico: sem botão que não faz nada',
      (tester) async {
    _view(tester);
    await tester.pumpWidget(const ProviderScope(
      child: MaterialApp(home: UpdatePasswordPage()),
    ));
    await _settle(tester);
    expect(find.text('Criar nova senha'), findsWidgets);
    expect(find.byType(AppBackButton), findsNothing);
  });

  group('seções do admin', () {
    late List<String> taps;

    Widget screen({Widget? bottom}) => AppSectionScaffold(
          title: 'Catálogo de questionários',
          subtitle:
              'Quem acessa a plataforma, por clínica ou consultório individual.',
          stats: const [
            AppSectionStat(value: '12', label: 'Ativos'),
            AppSectionStat(value: '3', label: 'Individuais'),
            AppSectionStat(value: '15', label: 'Total'),
          ],
          primaryActionLabel: 'Novo acesso',
          primaryActionIcon: Icons.person_add_alt_1_outlined,
          onPrimaryAction: () => taps.add('novo'),
          actions: [
            AppHeaderAction(
              label: 'Atualizar',
              icon: Icons.refresh,
              inMenu: true,
              onPressed: () => taps.add('atualizar'),
            ),
          ],
          bottom: bottom,
          body: ListView(
            children: [
              for (var i = 0; i < 30; i++) ListTile(title: Text('Linha $i')),
            ],
          ),
        );

    testWidgets('cabeçalho único: texto inteiro, ações e rolagem',
        (tester) async {
      taps = [];
      _view(tester);
      await _open(tester, screen(), profile: _adminProfile);
      expect(tester.takeException(), isNull);
      expect(_header, findsOneWidget);
      _whole(tester, 'consultório individual.');
      for (final text in ['Ativos', 'Individuais', 'Total']) {
        expect(find.textContaining(text, findRichText: true), findsOneWidget);
      }
      await tester.tap(find.byTooltip('Novo acesso'));
      await tester.tap(find.byTooltip('Mais opções'));
      await _settle(tester);
      await tester.tap(find.text('Atualizar'));
      await _settle(tester);
      expect(taps, ['novo', 'atualizar']);

      final open = tester.getSize(_header).height;
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await _settle(tester);
      expect(tester.getSize(_header).height, 64 + _inset);
      expect(open, greaterThan(64 + _inset));
      expect(tester.takeException(), isNull);
      await _back(tester);
    });

    testWidgets('com abas, o cabeçalho fica acima delas', (tester) async {
      taps = [];
      _view(tester);
      await _open(
        tester,
        DefaultTabController(
          length: 2,
          child: screen(
            bottom: const TabBar(
              tabs: [Tab(text: 'Catálogo'), Tab(text: 'Permissões')],
            ),
          ),
        ),
        profile: _adminProfile,
      );
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.byType(TabBar)).dy,
          tester.getBottomLeft(_header).dy);
      await tester.tap(find.text('Permissões'));
      await _settle(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('telas largas: barra compacta com os mesmos botões',
        (tester) async {
      taps = [];
      _view(tester, size: const Size(1280, 800), textScale: 1);
      await _open(tester, screen(), profile: _adminProfile);
      expect(_header, findsNothing);
      await tester.tap(find.text('Novo acesso'));
      await tester.tap(find.byTooltip('Atualizar'));
      expect(taps, ['novo', 'atualizar']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('início do admin em 360 px e texto 1,3', (tester) async {
      _view(tester);
      await _open(tester, const PlatformAdminHomePage(),
          profile: _adminProfile);
      expect(_header, findsOneWidget);
      expect(find.text('Plataforma'), findsOneWidget);
      expect(find.text('Administradora'), findsOneWidget);
      _whole(tester, 'Administrador da plataforma');
      expect(find.byTooltip('Voltar'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('telas largas (1280): o cabeçalho não sai da tela ao rolar', () {
    for (final staff in [false, true]) {
      testWidgets(
        'psicoeducação (${staff ? 'equipe' : 'paciente'})',
        (tester) async {
          _view(tester, size: const Size(1280, 800), textScale: 1);
          await _open(
            tester,
            PsychoeducationJourneyPage(
              moduleRouteBuilder: (id) => '/m/$id',
              staffView: staff,
            ),
            overrides: [
              psychoeducationJourneyProvider
                  .overrideWith((ref) async => _modules),
            ],
          );
          final start = tester.getRect(_header);
          expect(start.top, 0);
          final list = find.byType(SingleChildScrollView).first;
          final first = tester.getTopLeft(find.text('Conhecer')).dy;
          // Roda do mouse sobre o cabeçalho e sobre a lista, e arrasto.
          for (final at in [start.center, tester.getCenter(list)]) {
            for (var i = 0; i < 3; i++) {
              await tester.sendEventToBinding(PointerScrollEvent(
                position: at,
                scrollDelta: const Offset(0, 500),
              ));
              await _settle(tester);
            }
          }
          await tester.dragFrom(start.center, const Offset(0, -600));
          await _settle(tester);
          await tester.drag(list, const Offset(0, -600));
          await _settle(tester);
          expect(tester.getRect(_header), start);
          expect(find.byTooltip('Voltar').hitTestable(), findsOneWidget);
          // A lista rolou de verdade.
          final heading = find.text('Conhecer');
          expect(
            heading.evaluate().isEmpty || tester.getTopLeft(heading).dy < first,
            isTrue,
          );
          expect(tester.takeException(), isNull);
          await _back(tester);
        },
        variant: const TargetPlatformVariant(
            {TargetPlatform.android, TargetPlatform.windows}),
      );
    }
  });

  group('genograma (lado do paciente)', () {
    final overrides = <Override>[
      myGenogramProvider.overrideWith(_Family.new),
      genogramRelationshipDetailProvider
          .overrideWith((ref, id) async => _relationship),
      genogramPersonDetailProvider
          .overrideWith((ref, id) async => _family.people.first),
    ];

    testWidgets('relação: título, pessoas, editar e voltar', (tester) async {
      _view(tester);
      await _open(
        tester,
        const GenogramRelationshipDetailPage(
            role: _patient, relationshipId: 'rel1'),
        overrides: overrides,
      );
      expect(tester.takeException(), isNull);
      expect(_header, findsOneWidget);
      expect(find.text('Genograma'), findsOneWidget);
      for (final text in [
        'Relação do genograma',
        'Pessoa Fictícia Um',
        'Pessoa Fictícia Dois',
      ]) {
        expect(
          find.descendant(
              of: _header,
              matching: find.textContaining(text, findRichText: true)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(find.byTooltip('Editar'), findsOneWidget);
      await _back(tester);
    });

    testWidgets('carregando mantém o cabeçalho e o voltar', (tester) async {
      _view(tester);
      await _open(
        tester,
        const GenogramRelationshipDetailPage(
            role: _patient, relationshipId: 'rel1'),
        overrides: [
          myGenogramProvider.overrideWith(_Family.new),
          genogramRelationshipDetailProvider.overrideWith(
              (ref, id) => Completer<GenogramRelationship?>().future),
        ],
      );
      expect(find.text('Genograma'), findsOneWidget);
      await _back(tester);
    });

    testWidgets('nova relação: cabeçalho do formulário', (tester) async {
      _view(tester);
      await _open(
        tester,
        const GenogramRelationshipFormPage(role: _patient),
        overrides: overrides,
      );
      expect(tester.takeException(), isNull);
      expect(find.descendant(of: _header, matching: find.text('Nova relação')),
          findsOneWidget);
      await _back(tester);
    });

    testWidgets('pessoa: nome e etiquetas no cabeçalho', (tester) async {
      _view(tester);
      await _open(
        tester,
        const GenogramPersonDetailPage(role: _patient, personId: 'g1'),
        overrides: [
          ...overrides,
          // A linha do tempo da pessoa fica carregando.
        ],
      );
      expect(
        find.descendant(
            of: _header,
            matching:
                find.textContaining('Pessoa no genograma', findRichText: true)),
        findsOneWidget,
      );
      expect(find.byTooltip('Editar'), findsOneWidget);
      await _back(tester);
    });
  });

  group('bibliotecas e fluxos', () {
    for (final staff in [false, true]) {
      testWidgets(
          'psicoeducação (${staff ? 'equipe' : 'paciente'}): textos inteiros e '
          'voltar', (tester) async {
        _view(tester);
        await _open(
          tester,
          PsychoeducationJourneyPage(
            moduleRouteBuilder: (id) => '/m/$id',
            staffView: staff,
          ),
          overrides: [
            psychoeducationJourneyProvider
                .overrideWith((ref) async => _modules),
          ],
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Biblioteca'), findsOneWidget);
        _whole(
          tester,
          staff
              ? 'Módulos publicados para os pacientes'
              : '16 módulos organizados para guiar sua transformação',
        );
        for (final text in ['16 módulos', '4 etapas']) {
          expect(find.textContaining(text, findRichText: true), findsWidgets);
        }
        await _back(tester);
      });
    }

    testWidgets('biblioteca do paciente: o voltar no lugar de sempre',
        (tester) async {
      _view(tester);
      await _open(
        tester,
        const AppHeader(
            level: AppHeaderLevel.patient, role: _patient, title: 'x'),
      );
      final usual = tester.getCenter(find.byType(AppBackButton));
      await tester.pumpWidget(const SizedBox());
      await _open(
        tester,
        const PatientLibraryPage(),
        overrides: [
          myLibraryContentProvider.overrideWith((ref) async => null),
        ],
      );
      expect(find.byType(AppBackButton), findsOneWidget);
      expect(tester.getCenter(find.byType(AppBackButton)), usual);
      await _back(tester);
    });

    testWidgets('fluxo em etapas: voltar único, título longo sem estouro',
        (tester) async {
      _view(tester);
      var backs = 0;
      await _open(
        tester,
        Material(
          child: Column(
            children: [
              FlowHeader(
                title: 'O clima da minha família',
                step: 1,
                stepCount: 5,
                onBack: () => backs++,
              ),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(IconButton)), const Size(48, 48));
      await tester.tap(find.byTooltip('Voltar'));
      expect(backs, 1);
    });
  });
}
