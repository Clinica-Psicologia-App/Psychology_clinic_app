// Genograma V2 (Etapa 4 do MARCO_GENOGRAMA_V2): cabeçalho padrão, tema claro
// padrão com escolha da pessoa, ajustar à tela e zoom, folha com parentesco em
// português, vazio com "Nova pessoa", web com painel lateral. Dados fictícios.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/core/theme/mental_map_theme_preference.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_data.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_gender.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_layout_adapter.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_person.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_relationship.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_relationship_type.dart';
import 'package:terapia_esquema/features/genogram/presentation/genogram_bootstrap_page.dart';
import 'package:terapia_esquema/features/genogram/presentation/genogram_person_detail_page.dart';
import 'package:terapia_esquema/features/genogram/presentation/genogram_routes.dart';
import 'package:terapia_esquema/features/genogram/presentation/widgets/genogram_diagram_chrome.dart';
import 'package:terapia_esquema/features/genogram/presentation/widgets/motor_genogram_diagram.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_bootstrap.dart';
import 'package:terapia_esquema/features/genogram/providers/genogram_providers.dart';
import 'package:terapia_esquema/features/life_story/domain/family_person.dart';
import 'package:terapia_esquema/features/life_story/presentation/genogram_diagram_page.dart';
import 'package:terapia_esquema/features/life_story/providers/life_story_providers.dart';
import 'package:terapia_esquema/features/patient_timeline/providers/patient_timeline_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/shared/widgets/app_header/app_header.dart';

final _t = DateTime(2024);
const _pid = 'pat';

GenogramPerson _p(String id, String name, String rel, GenogramGender g,
        {int? birth, int? death, bool sensitive = false}) =>
    GenogramPerson(
      id: id,
      clinicId: 'c',
      patientId: _pid,
      fullName: name,
      relationshipToPatient: rel,
      gender: g,
      birthYear: birth,
      deathYear: death,
      isDeceased: death != null,
      isSensitive: sensitive,
      createdAt: _t,
      updatedAt: _t,
    );

GenogramRelationship _r(String a, String b, GenogramRelationshipType type) =>
    GenogramRelationship(
      id: '$a-$b',
      clinicId: 'c',
      patientId: _pid,
      personAId: a,
      personBId: b,
      relationshipType: type,
      isSensitive: false,
      createdAt: _t,
      updatedAt: _t,
    );

const _f = GenogramGender.female;
const _m = GenogramGender.male;
const _pc = GenogramRelationshipType.parentChild;

/// Parentesco como o formulário grava: a CHAVE (mother, father...), não o texto.
final _data = GenogramData(
  people: [
    _p('P', 'Marina', 'Paciente', _f, birth: 1990),
    _p('Fa', 'João', 'father', _m, birth: 1962, death: 2019, sensitive: true),
    _p('Mo', 'Carla', 'mother', _f, birth: 1964),
    _p('I1', 'Lucas', 'brother', _m, birth: 1986),
    _p('AvP', 'Antônio', 'grandfather', _m, birth: 1935, death: 2010),
    _p('AoP', 'Rosa', 'grandmother', _f, birth: 1938),
    _p('F1', 'Davi', 'son', _m, birth: 2016),
  ],
  relationships: [
    _r('AvP', 'Fa', _pc),
    _r('AoP', 'Fa', _pc),
    _r('Fa', 'Mo', GenogramRelationshipType.spouse),
    _r('Fa', 'P', _pc),
    _r('Mo', 'P', _pc),
    _r('Fa', 'I1', _pc),
    _r('Mo', 'I1', _pc),
    _r('P', 'F1', _pc),
    _r('P', 'Mo', GenogramRelationshipType.conflict),
    _r('I1', 'Mo', GenogramRelationshipType.distant),
  ],
);

const _empty = GenogramData(people: [], relationships: []);

/// Escolha de tema da conta, sem disco: guarda o que a tela escolheu.
class _Pref extends VisualThemeController {
  _Pref(this.initial, this.chosen);
  final Brightness? initial;
  final List<Brightness> chosen;
  @override
  Brightness? build() => initial;
  @override
  Future<void> choose(Brightness brightness) async {
    chosen.add(brightness);
    state = brightness;
  }
}

String _where(GoRouter r) =>
    r.routerDelegate.currentConfiguration.last.matchedLocation;

Future<GoRouter> _pump(
  WidgetTester t, {
  GenogramData? dataIn,
  Size size = const Size(360, 760),
  double scale = 1.0,
  ProfileRole role = ProfileRole.psychologist,
  Brightness? pref,
  List<Brightness>? chosen,
  bool reduce = false,
  bool darkApp = false,
  List<FamilyPerson> family = const [],
}) async {
  final data = dataIn ?? _data;
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  if (reduce) {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  final router = GoRouter(
    initialLocation: '/diagrama',
    routes: [
      GoRoute(
        path: '/diagrama',
        builder: (_, __) => GenogramDiagramPage(patientId: _pid, role: role),
      ),
      for (final d in [
        GenogramRoutes.personEditFor(_pid, 'Mo'),
        GenogramRoutes.personDetailFor(_pid, 'Mo'),
        GenogramRoutes.personCreateFor(_pid),
        GenogramRoutes.patientPersonEdit('Mo'),
      ])
        GoRoute(
          path: d,
          builder: (_, __) => Scaffold(body: Text('destino:$d')),
        ),
    ],
  );
  addTearDown(router.dispose);
  await t.pumpWidget(ProviderScope(
    overrides: [
      genogramDataForPatientProvider(_pid).overrideWith((ref) async => data),
      familyForPatientProvider(_pid).overrideWith((ref) async => family),
      genogramRelationshipsForPatientProvider(_pid)
          .overrideWith((ref) async => data.relationships),
      patientDetailProvider(_pid).overrideWith((ref) async =>
          const Patient(id: _pid, fullName: 'Marina Exemplo')),
      patientsDataCompletionProvider.overrideWith((ref) async => const {}),
      visualThemeProvider.overrideWith(() => _Pref(pref, chosen ?? [])),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      theme: darkApp ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      ),
    ),
  ));
  await _settle(t);
  return router;
}

Future<void> _settle(WidgetTester t, [int n = 14]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

Future<void> _tapPerson(WidgetTester t, String id) async {
  t.widget<MotorGenogramDiagram>(find.byType(MotorGenogramDiagram))
      .onTapPerson!(id);
  await _settle(t, 8);
}

double _scaleOf(WidgetTester t) => t
    .widget<InteractiveViewer>(find.byType(InteractiveViewer))
    .transformationController!
    .value
    .storage[0];

void main() {
  // Fonte do app: sem ela o teste mede o texto com a fonte padrão (larga).
  setUpAll(() async {
    for (final f in ['Regular', 'Bold']) {
      await ui.loadFontFromList(
          File('assets/fonts/Poppins-$f.ttf').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  group('cabeçalho padrão', () {
    testWidgets('psicóloga: cabeçalho do app com o nome do paciente',
        (t) async {
      await _pump(t);
      final header = t.widget<AppHeader>(find.byType(AppHeader));
      expect(header.role, ProfileRole.psychologist);
      expect(header.title, 'Genograma');
      expect(find.text('Marina Exemplo'), findsWidgets);
      expect(t.takeException(), isNull);
    });

    testWidgets('paciente: o mesmo cabeçalho no lado paciente (violeta)',
        (t) async {
      await _pump(t, role: ProfileRole.patient);
      final header = t.widget<AppHeader>(find.byType(AppHeader));
      expect(header.role, ProfileRole.patient);
      expect(t.takeException(), isNull);
    });

    testWidgets('vazio também usa o cabeçalho padrão', (t) async {
      await _pump(t, dataIn: _empty);
      expect(find.byType(AppHeader), findsOneWidget);
      expect(find.text('Ainda não há pessoas registradas para desenhar o '
          'genograma.'), findsOneWidget);
    });
  });

  group('tema', () {
    testWidgets('claro por padrão, mesmo com o app no escuro; botão sol/lua '
        'guarda a escolha', (t) async {
      final chosen = <Brightness>[];
      await _pump(t, darkApp: true, chosen: chosen);
      expect(Theme.of(t.element(find.byType(MotorGenogramDiagram))).brightness,
          Brightness.light);
      final toggle = find.byKey(GenogramChromeKeys.themeToggle);
      expect(find.byTooltip('Usar tema escuro'), findsOneWidget);
      await t.tap(toggle);
      await _settle(t, 6);
      expect(chosen, [Brightness.dark]);
      expect(Theme.of(t.element(find.byType(MotorGenogramDiagram))).brightness,
          Brightness.dark);
      expect(find.byTooltip('Usar tema claro'), findsOneWidget);
      await t.tap(toggle);
      await _settle(t, 6);
      expect(chosen, [Brightness.dark, Brightness.light]);
    });

    testWidgets('a escolha da conta (escuro) vale ao abrir', (t) async {
      await _pump(t, pref: Brightness.dark);
      expect(Theme.of(t.element(find.byType(MotorGenogramDiagram))).brightness,
          Brightness.dark);
    });
  });

  group('enquadrar e zoom', () {
    testWidgets('abre enquadrado e Ajustar à tela volta ao enquadramento',
        (t) async {
      await _pump(t);
      final fit = _scaleOf(t);
      expect(fit, inInclusiveRange(0.2, 2.5));
      await t.tap(find.byKey(GenogramChromeKeys.zoomIn));
      await _settle(t, 4);
      expect(_scaleOf(t), greaterThan(fit * 1.3));
      await t.tap(find.byKey(GenogramChromeKeys.fit));
      await _settle(t, 4);
      expect(_scaleOf(t), closeTo(fit, 0.01));
    });

    testWidgets('zoom vai de 0,4 a 2,5', (t) async {
      await _pump(t);
      for (var i = 0; i < 8; i++) {
        await t.tap(find.byKey(GenogramChromeKeys.zoomIn));
        await _settle(t, 3);
      }
      expect(_scaleOf(t), closeTo(2.5, 0.001));
      for (var i = 0; i < 12; i++) {
        await t.tap(find.byKey(GenogramChromeKeys.zoomOut));
        await _settle(t, 3);
      }
      final viewer = t.widget<InteractiveViewer>(find.byType(InteractiveViewer));
      expect(_scaleOf(t), closeTo(viewer.minScale, 0.001));
      expect(viewer.minScale, lessThanOrEqualTo(0.4));
      expect(viewer.maxScale, 2.5);
    });

    testWidgets('movimento reduzido: já abre enquadrado, sem animar',
        (t) async {
      await _pump(t, reduce: true);
      final fit = _scaleOf(t);
      await t.pump();
      expect(_scaleOf(t), fit);
      await t.tap(find.byKey(GenogramChromeKeys.zoomIn));
      await t.pump();
      expect(_scaleOf(t), greaterThan(fit * 1.3)); // salta direto
    });

    testWidgets('nada em loop: o desenho assenta e para', (t) async {
      t.view.physicalSize = const Size(900, 700);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MotorGenogramDiagram(data: _data, showEmotional: true),
        ),
      ));
      await _settle(t, 16);
      expect(t.hasRunningAnimations, isFalse);
    });
  });

  group('controles', () {
    testWidgets('360 px, texto 1,0: Relações, + Pessoa e + Vínculo numa linha',
        (t) async {
      await _pump(t, scale: 1.0);
      final ys = [
        GenogramDiagramPageKeys.relations,
        GenogramDiagramPageKeys.addPerson,
        GenogramDiagramPageKeys.addBond,
      ].map((k) => t.getCenter(find.byKey(k)).dy).toList();
      expect(ys[1], closeTo(ys[0], 0.5));
      expect(ys[2], closeTo(ys[0], 0.5));
    });

    testWidgets(
        '360 px, texto 1,3: os controles podem quebrar de linha, sem estouro '
        'e sem sair da tela', (t) async {
      await _pump(t, scale: 1.3);
      for (final k in [
        GenogramDiagramPageKeys.relations,
        GenogramDiagramPageKeys.addPerson,
        GenogramDiagramPageKeys.addBond,
      ]) {
        final r = t.getRect(find.byKey(k));
        expect(r.left, greaterThanOrEqualTo(0));
        expect(r.right, lessThanOrEqualTo(360));
        expect(r.width, greaterThanOrEqualTo(48));
        expect(r.height, greaterThanOrEqualTo(48));
      }
      expect(t.takeException(), isNull);
    });

    testWidgets('legenda acompanha as relações', (t) async {
      await _pump(t);
      expect(find.text('Conflito (ziguezague)'), findsNothing);
      await t.tap(find.byKey(GenogramDiagramPageKeys.relations));
      await _settle(t, 6);
      expect(find.text('Próxima/afeto (linha dupla)'), findsOneWidget);
      expect(find.text('Conflito (ziguezague)'), findsOneWidget);
      expect(find.text('Distante (tracejada)'), findsOneWidget);
      expect(find.text('Rompimento (com traços)'), findsOneWidget);
    });

    testWidgets('botões de zoom: alvo >= 48 e nome para o leitor de tela',
        (t) async {
      final handle = t.ensureSemantics();
      await _pump(t);
      for (final (key, nome) in [
        (GenogramChromeKeys.themeToggle, 'Usar tema escuro'),
        (GenogramChromeKeys.zoomIn, 'Aproximar'),
        (GenogramChromeKeys.zoomOut, 'Afastar'),
        (GenogramChromeKeys.fit, 'Ajustar à tela'),
      ]) {
        final f = find.byKey(key);
        expect(f, findsOneWidget, reason: nome);
        final size = t.getSize(f);
        expect(size.width, greaterThanOrEqualTo(48), reason: nome);
        expect(size.height, greaterThanOrEqualTo(48), reason: nome);
        final node = t.getSemantics(f);
        expect('${node.label} ${node.tooltip}', contains(nome));
        expect(node.flagsCollection.isButton, isTrue, reason: nome);
      }
      handle.dispose();
    });
  });

  group('folha da pessoa', () {
    testWidgets('parentesco em português, nunca a chave gravada',
        (t) async {
      await _pump(t);
      await _tapPerson(t, 'Mo');
      expect(find.text('Mãe · 1964'), findsOneWidget);
      expect(find.textContaining('mother'), findsNothing);
      await t.tapAt(const Offset(180, 40)); // fecha
      await _settle(t, 6);
      await _tapPerson(t, 'Fa');
      expect(find.text('Pai · 1962 - 2019'), findsOneWidget);
      expect(find.textContaining('father'), findsNothing);
    });

    testWidgets('mostra as linhas emocionais da pessoa e as duas ações',
        (t) async {
      await _pump(t);
      await _tapPerson(t, 'Mo');
      expect(find.textContaining('tem relação conflituosa com'),
          findsOneWidget);
      expect(find.textContaining('tem relação distante com'), findsOneWidget);
      expect(find.byKey(GenogramDiagramPageKeys.editPerson), findsOneWidget);
      expect(find.byKey(GenogramDiagramPageKeys.personDetail), findsOneWidget);
    });

    testWidgets('aviso de dado sensível só para a psicóloga', (t) async {
      await _pump(t);
      await _tapPerson(t, 'Fa');
      expect(find.text('Dados sensíveis'), findsOneWidget);
    });

    testWidgets('o resto do desenho esmaece com a folha aberta', (t) async {
      await _pump(t);
      expect(
          t.widget<MotorGenogramDiagram>(find.byType(MotorGenogramDiagram))
              .focusPersonId,
          isNull);
      await _tapPerson(t, 'Mo');
      expect(
          t.widget<MotorGenogramDiagram>(find.byType(MotorGenogramDiagram))
              .focusPersonId,
          'Mo');
    });
  });

  group('desenho por inferência (sem vínculos): também segue o tema', () {
    const ana = FamilyPerson(id: 'x', fullName: 'Ana Modelo');

    testWidgets('claro por padrão, com o botão sol/lua', (t) async {
      await _pump(t, dataIn: _empty, family: [ana]);
      expect(find.byType(MotorGenogramDiagram), findsNothing);
      expect(find.text('Sugerir vínculos'), findsOneWidget);
      expect(Theme.of(t.element(find.text('Mostrar relações'))).brightness,
          Brightness.light);
      expect(find.byTooltip('Usar tema escuro'), findsOneWidget);
    });

    testWidgets('a escolha da conta (escuro) vale também aqui', (t) async {
      await _pump(t, dataIn: _empty, family: [ana], pref: Brightness.dark);
      expect(Theme.of(t.element(find.text('Mostrar relações'))).brightness,
          Brightness.dark);
      expect(find.byTooltip('Usar tema claro'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('o botão alterna e guarda a escolha, com a legenda no tema',
        (t) async {
      final chosen = <Brightness>[];
      await _pump(t, dataIn: _empty, family: [ana], chosen: chosen);
      await t.tap(find.byKey(GenogramChromeKeys.themeToggle));
      await _settle(t, 6);
      expect(chosen, [Brightness.dark]);
      expect(Theme.of(t.element(find.text('Mostrar relações'))).brightness,
          Brightness.dark);
      await t.tap(find.text('Mostrar relações'));
      await _settle(t, 4);
      expect(find.text('Conflito (ziguezague)'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('sem estouro com texto 1,3, claro e escuro', (t) async {
      for (final pref in [null, Brightness.dark]) {
        await _pump(t,
            dataIn: _empty, family: [ana], pref: pref, scale: 1.3);
        expect(t.takeException(), isNull);
      }
    });
  });

  group('vazio', () {
    testWidgets('botão Nova pessoa abre o mesmo cadastro do + Pessoa',
        (t) async {
      final r = await _pump(t, dataIn: _empty);
      expect(find.byType(MotorGenogramDiagram), findsNothing);
      await t.tap(find.byKey(GenogramChromeKeys.emptyAdd));
      await _settle(t, 6);
      expect(_where(r), GenogramRoutes.personCreateFor(_pid));
    });
  });

  group('web (>= 1024)', () {
    testWidgets('desenho emoldurado com painel lateral: legenda e pessoas '
        'por geração', (t) async {
      await _pump(t, size: const Size(1280, 800));
      final panel = find.byKey(GenogramChromeKeys.sidePanel);
      expect(panel, findsOneWidget);
      expect(find.descendant(of: panel, matching: find.text('Pessoas')),
          findsOneWidget);
      for (final g in ['AVÓS', 'PAIS', 'PACIENTE E IRMÃOS', 'FILHOS']) {
        expect(find.descendant(of: panel, matching: find.text(g)),
            findsOneWidget,
            reason: g);
      }
      expect(find.text('7 pessoa(s)'), findsOneWidget);
      expect(find.text('Legenda dos símbolos'), findsOneWidget);
      expect(find.text('Ajustar à tela'), findsWidgets); // com texto no web
      expect(t.takeException(), isNull);
    });

    testWidgets('clicar na pessoa troca o painel, sem folha; fechar volta',
        (t) async {
      await _pump(t, size: const Size(1280, 800));
      await _tapPerson(t, 'Mo');
      expect(find.byKey(GenogramChromeKeys.personSheet), findsNothing);
      expect(find.text('Mãe · 1964'), findsOneWidget);
      expect(find.text('Legenda dos símbolos'), findsNothing);
      await t.tap(find.byKey(GenogramChromeKeys.panelClose));
      await _settle(t, 6);
      expect(find.text('Legenda dos símbolos'), findsOneWidget);
    });

    testWidgets('o painel rola até a última pessoa (não corta embaixo)',
        (t) async {
      await _pump(t, size: const Size(1280, 520));
      final ultima = find.descendant(
          of: find.byKey(GenogramChromeKeys.sidePanel),
          matching: find.text('Davi'));
      await t.ensureVisible(ultima);
      await _settle(t, 3);
      final box = t.getRect(ultima);
      expect(box.bottom, lessThanOrEqualTo(520));
    });

    testWidgets('sem estouro com texto 1,3, claro e escuro', (t) async {
      for (final pref in [null, Brightness.dark]) {
        await _pump(t, size: const Size(1280, 800), scale: 1.3, pref: pref);
        await _tapPerson(t, 'Fa');
        expect(t.takeException(), isNull);
      }
    });
  });

  group('sem estouro no celular', () {
    for (final size in const [Size(360, 740), Size(412, 915)]) {
      for (final pref in [null, Brightness.dark]) {
        testWidgets(
            '${size.width.toInt()} px, texto 1,3, '
            '${pref == null ? 'claro' : 'escuro'}: relações e folha',
            (t) async {
          await _pump(t, size: size, scale: 1.3, pref: pref);
          await t.tap(find.byKey(GenogramDiagramPageKeys.relations));
          await _settle(t, 6);
          expect(t.takeException(), isNull);
          await _tapPerson(t, 'Mo');
          expect(t.takeException(), isNull);
          expect(find.text('Editar pessoa'), findsOneWidget);
        });
      }
    }
  });

  group('pessoa falecida: o X não cobre a idade', () {
    testWidgets('a plaquinha cobre o X no centro do símbolo', (t) async {
      t.view.physicalSize = const Size(900, 700);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final key = GlobalKey();
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: RepaintBoundary(
          key: key,
          child: Scaffold(
            body: MotorGenogramDiagram(
              data: _data,
              showEmotional: false,
              fitPadding: EdgeInsets.zero,
            ),
          ),
        ),
      ));
      await _settle(t);
      final diagram = buildGenogramDiagram(
          people: _data.people, relationships: _data.relationships)!;
      final father = diagram.byId('Fa')!;
      final viewer = t.widget<InteractiveViewer>(find.byType(InteractiveViewer));
      final m = viewer.transformationController!.value;
      final s = m.storage[0];
      final center = MatrixUtils.transformPoint(m, Offset(father.x, father.y));
      final boundary =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      late ByteData bytes;
      late int width;
      await t.runAsync(() async {
        final img = await boundary.toImage();
        width = img.width;
        bytes = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      });
      // Menor brilho numa vizinhança 5x5 (o traço fino cai entre pixels).
      int lum(Offset p) {
        var low = 255;
        for (var dy = -2; dy <= 2; dy++) {
          for (var dx = -2; dx <= 2; dx++) {
            final i = ((p.dy.round() + dy) * width + p.dx.round() + dx) * 4;
            final v = (bytes.getUint8(i) +
                    bytes.getUint8(i + 1) +
                    bytes.getUint8(i + 2)) ~/
                3;
            if (v < low) low = v;
          }
        }
        return low;
      }

      // Na diagonal do X, dentro da plaquinha (11 px do centro): fundo claro.
      final under = center + Offset(-9 * s, -9 * s);
      expect(lum(under), greaterThan(200),
          reason: 'o X passou por cima da idade');
      // Mais longe, ainda no símbolo, o X aparece (traço escuro).
      final onX = center + Offset(-17 * s, -17 * s);
      expect(lum(onX), lessThan(160), reason: 'o X sumiu');
    });
  });

  group('sensível só para a equipe', () {
    testWidgets('painel web da psicóloga mostra a contagem', (t) async {
      await _pump(t, size: const Size(1280, 800));
      expect(find.text('1 sensível(is)'), findsOneWidget);
    });

    testWidgets('painel web da paciente não mostra a contagem', (t) async {
      await _pump(t, size: const Size(1280, 800), role: ProfileRole.patient);
      expect(find.byKey(GenogramChromeKeys.sidePanel), findsOneWidget);
      expect(find.textContaining('sensível'), findsNothing);
    });

    testWidgets('folha da paciente não traz o aviso de dado sensível',
        (t) async {
      await _pump(t, role: ProfileRole.patient);
      await _tapPerson(t, 'Fa');
      expect(find.text('Dados sensíveis'), findsNothing);
      expect(find.textContaining('sensível'), findsNothing);
    });
  });

  group('Sugerir vínculos: cabeçalho padrão', () {
    testWidgets('usa o cabeçalho do app com o título da tela', (t) async {
      t.view.physicalSize = const Size(360, 760);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
          genogramBootstrapProvider(_pid).overrideWith((ref) async =>
              const GBootstrapData([], GSidePlan([], null, null), 'c', _pid)),
          patientDetailProvider(_pid).overrideWith((ref) async =>
              const Patient(id: _pid, fullName: 'Marina Exemplo')),
          patientsDataCompletionProvider.overrideWith((ref) async => const {}),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const GenogramBootstrapPage(patientId: _pid),
        ),
      ));
      await _settle(t);
      final header = t.widget<AppHeader>(find.byType(AppHeader));
      expect(header.title, 'Sugerir vínculos');
      expect(header.role, ProfileRole.psychologist);
      expect(find.text('Nada a sugerir'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('detalhe da pessoa: plural', () {
    testWidgets('"8 relações vinculadas" (sem "relaçãoões")', (t) async {
      t.view.physicalSize = const Size(360, 900);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final router = GoRouter(
        initialLocation: '/p',
        routes: [
          GoRoute(
            path: '/p',
            builder: (_, __) => const GenogramPersonDetailPage(
                role: ProfileRole.psychologist, personId: 'Fa', patientId: _pid),
          ),
        ],
      );
      addTearDown(router.dispose);
      await t.pumpWidget(ProviderScope(
        overrides: [
          staffGenogramProvider(const StaffGenogramContext(
                  role: ProfileRole.psychologist, patientId: _pid))
              .overrideWith((ref) async => _data),
          genogramDataForPatientProvider(_pid)
              .overrideWith((ref) async => _data),
          genogramPersonDetailProvider('Fa').overrideWith(
              (ref) async => _data.people.firstWhere((p) => p.id == 'Fa')),
          timelineEventsForPersonProvider(
                  const TimelineEventsForPersonContext(
                      patientId: _pid, personId: 'Fa'))
              .overrideWith((ref) async => const []),
          patientDetailProvider(_pid).overrideWith((ref) async =>
              const Patient(id: _pid, fullName: 'Marina Exemplo')),
          patientsDataCompletionProvider.overrideWith((ref) async => const {}),
        ],
        child: MaterialApp.router(routerConfig: router, theme: AppTheme.light),
      ));
      await _settle(t);
      expect(find.textContaining('relaçãoões'), findsNothing);
      expect(find.textContaining('RELAÇÕES VINCULADAS'), findsOneWidget);
    });
  });
}
