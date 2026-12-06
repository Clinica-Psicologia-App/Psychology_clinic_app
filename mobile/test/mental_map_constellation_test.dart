// Mapa mental (laboratório): constelação. Modelo (cores, tamanhos, camadas) e
// a tela da psicóloga/paciente: 9 nós, estados, abertura do nível da árvore, abas = camadas, reduzir movimento, vazio, 360 px e texto 1.3.
// Dados fictícios; sem rede.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/mental_map/presentation/mental_map_node_state.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/constellation/constellation_painter.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/constellation/constellation_stage.dart';
import 'package:terapia_esquema/features/mental_map/presentation/patient_mental_map_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/constellation/constellation_model.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/mental_map_formulation_widgets.dart'
    show MentalMapFormulationTab;
import 'package:terapia_esquema/features/mental_map/presentation/widgets/mental_map_widgets.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';

import 'support_mapa_lab_fixture.dart';

const _ctx = StaffMentalMapContext(
  role: ProfileRole.psychologist,
  patientId: 'pac-1',
);

Widget _app({
  required bool patient,
  bool empty = false,
  double scale = 1.0,
  bool reduceMotion = false,
}) {
  final data = empty ? emptyMapData() : fullMapData();
  final UserProfile profile = patient ? mapPatientProfile : mapPsiProfile;
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith((ref) => FakeMapAuth(profile)),
      patientDetailProvider('pac-1').overrideWith(
        (ref) => const Patient(id: 'pac-1', fullName: 'Marina Silveira'),
      ),
      if (patient) ...[
        myPatientIdProvider.overrideWith((ref) => 'pac-1'),
        myMentalMapProvider.overrideWith(() => FakeMyMap(data)),
      ] else
        staffMentalMapProvider(_ctx).overrideWith((ref) async => data),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      ),
      home: patient
          ? const PatientMentalMapPage()
          : const StaffPatientMentalMapPage(
              role: ProfileRole.psychologist,
              patientId: 'pac-1',
            ),
    ),
  );
}

Future<void> _pump(
  WidgetTester t, {
  required bool patient,
  bool empty = false,
  double scale = 1.0,
  bool reduceMotion = false,
  double height = 1400,
  double width = 360,
  int settleFrames = 20,
}) async {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(_app(
    patient: patient,
    empty: empty,
    scale: scale,
    reduceMotion: reduceMotion,
  ));
  for (var i = 0; i < settleFrames; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

MentalMapHubNodeData _node(
  String id, {
  int items = 0,
  Color? severity,
  MentalMapNodeVisualState? state,
}) =>
    MentalMapHubNodeData(
      id: id,
      title: id,
      subtitle: 's',
      items: List.generate(items, (i) => 'i$i'),
      emptyLabel: 'e',
      icon: Icons.circle,
      accentColor: Colors.blue,
      severityColor: severity,
      isFilled: items > 0,
      visualState: state ??
          (items == 0
              ? MentalMapNodeVisualState.pending
              : MentalMapNodeVisualState.filled),
    );

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(
        File('assets/fonts/$f').readAsBytesSync(),
        fontFamily: 'Poppins',
      );
    }
  });

  group('modelo da constelação', () {
    test('9 nós distintos em 3 camadas (5 Núcleo, 2 História, 2 Plano)', () {
      expect(kConstellationSlots, hasLength(9));
      expect(kConstellationSlots.map((s) => s.id).toSet(), hasLength(9));
      int n(MentalMapFormulationTab l) =>
          kConstellationSlots.where((s) => s.layer == l).length;
      expect(n(MentalMapFormulationTab.nucleus), 5);
      expect(n(MentalMapFormulationTab.history), 2);
      expect(n(MentalMapFormulationTab.plan), 2);
    });

    test('cor = severidade real; sem dado = cinza; paciente = marca', () {
      const red = Color(0xFFDC2626);
      final filled = _node('schemas', items: 3, severity: red);
      expect(
        constellationNodeStyle(filled, index: 0, patient: false).color,
        red,
      );
      expect(
        constellationNodeStyle(_node('modes'), index: 1, patient: false).color,
        kConstellationIdle,
      );
      // sem severidade: cor de módulo (Demandas)
      expect(
        constellationNodeStyle(_node('problems', items: 2),
                index: 2, patient: false)
            .color,
        kConstellationNeutral['problems'],
      );
      // paciente: cores da marca, nunca a severidade
      final pat = constellationNodeStyle(filled, index: 0, patient: true);
      expect(pat.color, isNot(red));
      expect(kConstellationBrand, contains(pat.color));
      expect(pat.diameter, 50);
    });

    test('tamanho e brilho crescem com os registros; halo mais rápido', () {
      final a = constellationNodeStyle(_node('schemas', items: 1),
          index: 0, patient: false);
      final b = constellationNodeStyle(_node('schemas', items: 3),
          index: 0, patient: false);
      expect(b.diameter, greaterThan(a.diameter));
      expect(b.intensity, greaterThan(a.intensity));
      expect(constellationHaloPeriod(b.intensity),
          lessThan(constellationHaloPeriod(a.intensity)));
      expect(constellationHaloPeriod(0), closeTo(3.2, .001));
      expect(constellationHaloPeriod(1), closeTo(1.6, .001));
    });

    test(
        'contorno: cheio só no Preenchido; parcial/pendente/bloqueado tracejado',
        () {
      bool dashed(MentalMapNodeVisualState s) => constellationNodeStyle(
            _node('x', items: 2, state: s),
            index: 0,
            patient: false,
          ).dashed;
      expect(dashed(MentalMapNodeVisualState.filled), isFalse);
      expect(dashed(MentalMapNodeVisualState.partial), isTrue);
      expect(dashed(MentalMapNodeVisualState.pending), isTrue);
      expect(dashed(MentalMapNodeVisualState.blocked), isTrue);
    });

    test('partículas ∝ registros (máx. 8) e a curva liga o centro ao nó', () {
      expect(
          constellationParticleCount(items: 1, patient: false, hot: false), 2);
      expect(
          constellationParticleCount(items: 2, patient: true, hot: false), 2);
      expect(
          constellationParticleCount(items: 9, patient: false, hot: true), 8);
      const n = Offset(100, -50);
      expect(constellationCurvePoint(n, 0), Offset.zero);
      final end = constellationCurvePoint(n, 1);
      expect((end - n).distance, lessThan(.001));
    });

    test('câmera: zoom inicial e câmeras de camada', () {
      expect(constellationHomeScale(360), 1.0);
      expect(constellationHomeScale(412), 1.08);
      final c =
          constellationLayerCamera(MentalMapFormulationTab.plan, 360, 400);
      expect(c.y, greaterThan(0));
      final h =
          constellationLayerCamera(MentalMapFormulationTab.history, 360, 400);
      expect(h.y, lessThan(0));
    });
  });

  group('tela da psicóloga (360 px)', () {
    testWidgets('9 nós com rótulo e estado por semântica; alvo >= 48 px',
        (t) async {
      final handle = t.ensureSemantics();
      await _pump(t, patient: false);
      expect(t.takeException(), isNull);
      const expected = {
        'Esquemas': 'Preenchido',
        'Modos': 'Preenchido',
        'Enfrentamento': 'Preenchido',
        'Apego': 'Preenchido',
        'Personalidade': 'Pendente',
        'História / Vínculos': 'Preenchido',
        'Estilos parentais': 'Pendente',
        'Objetivos': '2 ativos',
        'Demandas': '2 ativos',
      };
      for (final e in expected.entries) {
        final f = find.bySemanticsLabel('${e.key}: ${e.value}');
        expect(f, findsOneWidget, reason: '${e.key}: ${e.value}');
        final size = t.getSize(f);
        expect(size.shortestSide, greaterThanOrEqualTo(48),
            reason: 'alvo de toque de ${e.key}');
      }
      handle.dispose();
    });

    testWidgets('toque no nó abre o nível da árvore, no lugar da folha',
        (t) async {
      final handle = t.ensureSemantics();
      await _pump(t, patient: false);
      await t.tap(find.bySemanticsLabel('Esquemas: Preenchido'));
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const ValueKey('tree-focus-schemas')), findsOneWidget);
      expect(find.textContaining('Defectividade'), findsWidgets);
      expect(find.text('Origem dos dados'), findsNothing);
      handle.dispose();
    });

    testWidgets('camadas só destacam: a câmera fica parada', (t) async {
      await _pump(t, patient: false);
      MentalMapFormulationTab? layer() => t
          .widget<MentalMapConstellationStage>(
              find.byType(MentalMapConstellationStage))
          .layer;
      final probe = MentalMapConstellationStage.debugProbe!;
      await t.tap(find.text('Linha do tempo'));
      await t.pump(const Duration(milliseconds: 100));
      expect(layer(), MentalMapFormulationTab.history);
      expect(probe.cameraAnimating, isFalse);
      expect(probe.cameraScale, 1.0);
      await t.tap(find.text('Linha do tempo'));
      await t.pump(const Duration(milliseconds: 100));
      expect(layer(), isNull);
      expect(find.text('Esquemas (YSQ)'), findsNothing,
          reason: 'nada abaixo do mapa');
    });

    testWidgets('vazio: 9 nós-convite "Pendente" e "0 áreas ativas"',
        (t) async {
      final handle = t.ensureSemantics();
      await _pump(t, patient: false, empty: true);
      expect(t.takeException(), isNull);
      for (final title in [
        'Esquemas',
        'Modos',
        'Enfrentamento',
        'Apego',
        'Personalidade',
        'Estilos parentais',
        'Demandas',
        'Objetivos',
      ]) {
        expect(find.bySemanticsLabel('$title: Pendente'), findsOneWidget,
            reason: title);
      }
      expect(find.text('Paciente Marina Silveira · 0 áreas ativas'),
          findsOneWidget);
      expect(find.text('Inicial'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('texto 1.3 em 360 px sem estouro', (t) async {
      await _pump(t, patient: false, scale: 1.3);
      expect(t.takeException(), isNull);
    });
  });

  group('tela da paciente', () {
    testWidgets('sem severidade no mapa e sem "Ver resultado" no nível',
        (t) async {
      final handle = t.ensureSemantics();
      await _pump(t, patient: true);
      expect(t.takeException(), isNull);
      // no mapa da paciente só o estado (sem rótulo de severidade)
      expect(find.bySemanticsLabel('Esquemas: Preenchido'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Esquemas: Preenchido'));
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const ValueKey('tree-focus-schemas')), findsOneWidget);
      expect(find.text('Ver resultado'), findsNothing);
      expect(find.textContaining(' de 30'), findsNothing);
      handle.dispose();
    });

    testWidgets('texto 1.3 em 360 px sem estouro', (t) async {
      await _pump(t, patient: true, scale: 1.3);
      expect(t.takeException(), isNull);
    });
  });

  group('movimento', () {
    testWidgets('com movimento ligado há animação em curso', (t) async {
      await _pump(t, patient: false);
      expect(t.hasRunningAnimations, isTrue);
    });

    testWidgets('reduzir movimento: estado final direto, nada em curso',
        (t) async {
      await _pump(t, patient: false, reduceMotion: true);
      expect(t.takeException(), isNull);
      // sem ticker/controller ativo: assenta (senão estouraria o tempo)
      await t.pumpAndSettle(const Duration(milliseconds: 100));
      expect(t.hasRunningAnimations, isFalse);
      // e o mapa está completo, sem esperar a entrada
      final handle = t.ensureSemantics();
      expect(find.bySemanticsLabel('Esquemas: Preenchido'), findsOneWidget);
      handle.dispose();
    });

  });

  // No mapa nada vem depois do palco; o teste o põe numa página mais longa.
  testWidgets('palco rolado para fora: relógio parado; volta, retoma',
      (t) async {
    await _pump(t, patient: false, height: 700);
    final stage = t.widget<MentalMapConstellationStage>(
        find.byType(MentalMapConstellationStage));
    await t.pumpWidget(const SizedBox());
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: ListView(
          controller: scroll,
          padding: EdgeInsets.zero,
          children: [stage, const SizedBox(height: 2000)],
        ),
      ),
    ));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final probe = MentalMapConstellationStage.debugProbe!;
    expect(probe.clockRunning, isTrue, reason: 'palco à vista');

    // só uma faixa mínima do palco sobra na tela
    scroll.jumpTo(t.getSize(find.byType(MentalMapConstellationStage)).height -
        20);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(MentalMapConstellationStage.debugProbe, same(probe));
    expect(probe.clockRunning, isFalse, reason: 'palco fora da tela');
    await t.pumpAndSettle(const Duration(milliseconds: 100));
    expect(t.hasRunningAnimations, isFalse);

    scroll.jumpTo(0);
    await t.pump(const Duration(milliseconds: 100));
    expect(probe.clockRunning, isTrue, reason: 'palco de volta');
    expect(t.hasRunningAnimations, isTrue);
  });

  group('cache de geometria do painter', () {
    List<ConstellationPaintNode> nodesAt(double scale) => [
          for (var i = 0; i < kConstellationSlots.length; i++)
            ConstellationPaintNode(
              id: kConstellationSlots[i].id,
              layer: kConstellationSlots[i].layer,
              offset: kConstellationSlots[i].offset * scale,
              style: constellationNodeStyle(
                _node(kConstellationSlots[i].id,
                    items: i.isEven ? 3 : 0, severity: const Color(0xFFDC2626)),
                index: i,
                patient: false,
              ),
              items: i.isEven ? 3 : 0,
              index: i,
            ),
        ];

    ConstellationPainter painterFor(
      List<ConstellationPaintNode> nodes,
      ConstellationGeometryCache cache,
    ) =>
        ConstellationPainter(
          camera: ValueNotifier(const ConstellationCamera(0, 0, 1.08, 384)),
          clock: ValueNotifier<double>(3.7),
          entrance: const AlwaysStoppedAnimation(1.0),
          ripple: const AlwaysStoppedAnimation(0.0),
          nodes: nodes,
          focusId: null,
          layer: null,
          patient: false,
          dark: true,
          empty: false,
          reduceMotion: false,
          cache: cache,
        );

    void paint(ConstellationPainter p) {
      final rec = ui.PictureRecorder();
      p.paint(Canvas(rec), const Size(412, 724));
      rec.endRecording().dispose();
    }

    test('depois do primeiro quadro nada é reconstruído (mesmo layout)', () {
      final cache = ConstellationGeometryCache();
      final nodes = nodesAt(1);
      paint(painterFor(nodes, cache));
      final builtOnce = cache.builds;
      final layouts = cache.layoutBuilds;
      expect(builtOnce, greaterThan(9), reason: 'ligações + anéis + contornos');
      expect(layouts, 1);

      // 50 quadros seguintes, e um painter novo (foco/camada recriam o
      // painter) com o MESMO layout: o cache é reaproveitado
      final same = painterFor(nodes, cache);
      for (var i = 0; i < 50; i++) {
        paint(same);
      }
      paint(painterFor(nodes, cache));
      expect(cache.builds, builtOnce, reason: 'geometria foi reconstruída');
      expect(cache.layoutBuilds, layouts);
    });

    test('muda o layout: recalcula uma vez e volta a reaproveitar', () {
      final cache = ConstellationGeometryCache();
      paint(painterFor(nodesAt(1), cache));
      final before = cache.builds;
      final moved = nodesAt(1.2);
      paint(painterFor(moved, cache));
      expect(cache.layoutBuilds, 2);
      expect(cache.builds, greaterThan(before));
      final after = cache.builds;
      for (var i = 0; i < 20; i++) {
        paint(painterFor(moved, cache));
      }
      expect(cache.builds, after);
      expect(cache.layoutBuilds, 2);
    });

    testWidgets('na tela: o palco em regime não reconstrói geometria',
        (t) async {
      await _pump(t, patient: false);
      final probe = MentalMapConstellationStage.debugProbe!;
      final builds = probe.cache.builds;
      expect(builds, greaterThan(0));
      for (var i = 0; i < 30; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(probe.cache.builds, builds);
    });
  });

  group('reduzir movimento ligado no meio da animação', () {
    testWidgets('zoom em curso: assenta no destino, sem controller ativo',
        (t) async {
      final handle = t.ensureSemantics();
      await _pump(t, patient: false);
      final probe = MentalMapConstellationStage.debugProbe!;
      expect(probe.clockRunning, isTrue, reason: 'relógio antes');

      await t.tap(find.bySemanticsLabel('Aproximar'));
      await t.pump(const Duration(milliseconds: 80));
      expect(probe.cameraAnimating, isTrue, reason: 'câmera antes');
      final scaleMid = probe.cameraScale;

      // liga a preferência com a câmera no meio do caminho
      await t.pumpWidget(_app(patient: false, reduceMotion: true));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(probe.cameraAnimating, isFalse);
      expect(probe.clockRunning, isFalse, reason: 'relógio/partículas');
      expect(probe.cameraScale, greaterThan(scaleMid),
          reason: 'foi para o destino (zoom 1,12), não ficou no meio');
      expect(probe.cameraScale, closeTo(1.12, .001));
      await t.pumpAndSettle();
      expect(t.hasRunningAnimations, isFalse);
      handle.dispose();
    });

    testWidgets('onda do foco em curso: assenta e não anima mais', (t) async {
      final handle = t.ensureSemantics();
      await _pump(t, patient: false);
      final probe = MentalMapConstellationStage.debugProbe!;
      await t.tap(find.bySemanticsLabel('Esquemas: Preenchido'));
      await t.pump(const Duration(milliseconds: 100));
      expect(probe.rippleAnimating, isTrue, reason: 'onda antes');
      expect(probe.cameraAnimating, isTrue);

      await t.pumpWidget(_app(patient: false, reduceMotion: true));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(probe.rippleAnimating, isFalse);
      expect(probe.cameraAnimating, isFalse);
      expect(probe.clockRunning, isFalse);
      expect(t.takeException(), isNull);
      handle.dispose();
    });
  });

  group('alvos de toque e rótulos', () {
    testWidgets('botões de zoom têm no mínimo 48 x 48', (t) async {
      final handle = t.ensureSemantics();
      await _pump(t, patient: false);
      for (final label in ['Aproximar', 'Afastar', 'Recentralizar', 'Voltar']) {
        final size = t.getSize(find.bySemanticsLabel(label));
        expect(size.width, greaterThanOrEqualTo(48), reason: label);
        expect(size.height, greaterThanOrEqualTo(48), reason: label);
      }
      handle.dispose();
    });

    for (final width in [360.0, 412.0]) {
      testWidgets(
          'rótulo de um nó não toca o halo/orbe de outro em ${width.toInt()} px',
          (t) async {
        final handle = t.ensureSemantics();
        await _pump(t, patient: false, width: width, height: 900);
        expect(t.takeException(), isNull);
        const titles = {
          'schemas': 'Esquemas',
          'modes': 'Modos',
          'coping': 'Enfrentamento',
          'attachment': 'Apego',
          'personality': 'Personalidade',
          'history': 'História / Vínculos',
          'parental': 'Estilos parentais',
          'goals': 'Objetivos',
          'problems': 'Demandas',
        };
        // retângulo real do texto do rótulo (já com a câmera aplicada)
        final labels = <String, Rect>{};
        // centro e raio do orbe+anel de cada nó, pela semântica do nó
        final orbs = <String, Rect>{};
        for (final e in titles.entries) {
          labels[e.key] = t.getRect(find.text(e.value).first);
          final cell =
              t.getRect(find.bySemanticsLabel(RegExp('^${e.value}: ')));
          // célula de toque 64x64 centrada no orbe; escala = lado / 64
          final s = cell.width / 94;
          // orbe de no máx. 58 px + anel de 5 px
          orbs[e.key] = Rect.fromCenter(
            center: cell.center,
            width: (58 + 10) * s,
            height: (58 + 10) * s,
          );
        }
        for (final a in titles.keys) {
          for (final b in titles.keys) {
            if (a == b) continue;
            expect(labels[a]!.overlaps(orbs[b]!), isFalse,
                reason:
                    'rótulo de $a toca o halo de $b em ${width.toInt()} px');
            if (a.compareTo(b) < 0) {
              expect(labels[a]!.overlaps(labels[b]!), isFalse,
                  reason: 'rótulos de $a e $b se sobrepõem');
            }
          }
        }
        handle.dispose();
      });
    }
  });

  group('câmera e desempenho', () {
    testWidgets(
        'botões +/−/centralizar têm rótulo; arrastar o palco só vale com zoom',
        (t) async {
      final handle = t.ensureSemantics();
      // tela baixa: o palco é maior que ela e a página rola
      await _pump(t, patient: false, width: 800, height: 360);
      expect(find.bySemanticsLabel('Aproximar'), findsOneWidget);
      expect(find.bySemanticsLabel('Afastar'), findsOneWidget);
      expect(find.bySemanticsLabel('Recentralizar'), findsOneWidget);
      final scroll = t.state<ScrollableState>(find.byType(Scrollable).first);

      // sem zoom, arrastar o palco rola a página (gesto de rolagem livre)
      await t.drag(
          find.bySemanticsLabel('Esquemas: Preenchido'), const Offset(0, -150),
          warnIfMissed: false);
      await t.pump(const Duration(milliseconds: 100));
      expect(scroll.position.pixels, greaterThan(0));
      scroll.position.jumpTo(0);
      await t.pump();

      // com zoom, o arrasto move a câmera, não a página
      await t.tap(find.bySemanticsLabel('Aproximar'));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      await t.tap(find.bySemanticsLabel('Aproximar'));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      await t.dragFrom(const Offset(180, 300), const Offset(0, -120));
      await t.pump(const Duration(milliseconds: 100));
      expect(scroll.position.pixels, 0);
      expect(t.takeException(), isNull);

      await t.tap(find.bySemanticsLabel('Recentralizar'));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(t.takeException(), isNull);
      handle.dispose();
    });

    test('um quadro da constelação cheia custa pouco (orçamento 60 fps)', () {
      final nodes = <ConstellationPaintNode>[
        for (var i = 0; i < kConstellationSlots.length; i++)
          ConstellationPaintNode(
            id: kConstellationSlots[i].id,
            layer: kConstellationSlots[i].layer,
            offset: kConstellationSlots[i].offset,
            style: constellationNodeStyle(
              _node(kConstellationSlots[i].id,
                  items: 3, severity: const Color(0xFFDC2626)),
              index: i,
              patient: false,
            ),
            items: 3,
            index: i,
          ),
      ];
      final painter = ConstellationPainter(
        camera: ValueNotifier(const ConstellationCamera(0, 0, 1.08, 384)),
        clock: ValueNotifier<double>(3.7),
        entrance: const AlwaysStoppedAnimation(1.0),
        ripple: const AlwaysStoppedAnimation(0.0),
        nodes: nodes,
        focusId: null,
        layer: null,
        patient: false,
        dark: true,
        empty: false,
        reduceMotion: false,
        cache: ConstellationGeometryCache(),
      );
      void frame() {
        final rec = ui.PictureRecorder();
        painter.paint(Canvas(rec), const Size(412, 724));
        rec.endRecording().dispose();
      }

      for (var i = 0; i < 30; i++) {
        frame(); // aquece
      }
      final sw = Stopwatch()..start();
      const n = 200;
      for (var i = 0; i < n; i++) {
        frame();
      }
      sw.stop();
      final perFrameUs = sw.elapsedMicroseconds / n;
      // ignore: avoid_print
      print(
          'constelação: ${perFrameUs.toStringAsFixed(0)} µs por quadro (gravação, VM de teste)');
      // 16,6 ms por quadro a 60 fps; a gravação do painter tem de ficar longe
      // disso (a VM de teste é mais lenta que o aparelho).
      expect(perFrameUs, lessThan(4000));
    });
  });

  group('toques sem atraso', () {
    testWidgets('toque no nó abre o nível na hora (sem esperar o duplo toque)',
        (t) async {
      final handle = t.ensureSemantics();
      await _pump(t, patient: false);
      await t.tap(find.bySemanticsLabel('Esquemas: Preenchido'));
      // bem antes dos 300 ms de um detector de duplo toque ancestral
      await t.pump(const Duration(milliseconds: 40));
      await t.pump(const Duration(milliseconds: 40));
      expect(find.byKey(const ValueKey('tree-focus-schemas')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('duplo toque no fundo aproxima a câmera', (t) async {
      await _pump(t, patient: false);
      final probe = MentalMapConstellationStage.debugProbe!;
      const at = Offset(40, 560); // canto vazio do palco
      await t.tapAt(at);
      await t.pump(const Duration(milliseconds: 60));
      await t.tapAt(at);
      await t.pump(const Duration(milliseconds: 100));
      expect(probe.cameraAnimating, isTrue);
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(probe.cameraScale, greaterThan(1.3));
    });
  });

  testWidgets('falha ao identificar a paciente: texto de sempre, no visual do mapa',
      (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider
              .overrideWith((ref) => FakeMapAuth(mapPatientProfile)),
          myPatientIdProvider.overrideWith((ref) async {
            throw Exception('sem id');
          }),
          myMentalMapProvider.overrideWith(() => FakeMyMap(fullMapData())),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PatientMentalMapPage(),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Não foi possível carregar o Mapa mental.'), findsOneWidget);
    expect(find.text('Tentar novamente'), findsOneWidget);
    expect(find.text('Mapa Mental'), findsNothing,
        reason: 'sem a barra do layout antigo');
  });
}
