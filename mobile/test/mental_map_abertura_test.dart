// Mapa mental (psicóloga): ao abrir, o palco escuro ocupa a tela toda e nada
// da seção clara aparece; setinha "Ver mais conteúdo" (48 x 48, acima da barra
// de gestos) rola até a seção clara; ícones da barra de status legíveis.
// Dados fictícios.
import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/mental_map/presentation/patient_mental_map_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/constellation/constellation_stage.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/glass/map_night.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

import 'support_mapa_lab_fixture.dart';

const _ctx = StaffMentalMapContext(
  role: ProfileRole.psychologist,
  patientId: 'pac-1',
);

Future<void> _pump(
  WidgetTester t, {
  required Size size,
  double scale = 1.0,
  double inset = 0,
  bool patient = false,
  bool dark = false,
  bool reduce = false,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.view.padding = FakeViewPadding(top: 24, bottom: inset);
  t.view.viewPadding = FakeViewPadding(top: 24, bottom: inset);
  addTearDown(t.view.reset);
  final profile = patient ? mapPatientProfile : mapPsiProfile;
  await t.pumpWidget(ProviderScope(
    overrides: [
      authControllerProvider.overrideWith((ref) => FakeMapAuth(profile)),
      patientDetailProvider('pac-1').overrideWith(
        (ref) => const Patient(id: 'pac-1', fullName: 'Marina Silveira'),
      ),
      if (patient) ...[
        myPatientIdProvider.overrideWith((ref) => 'pac-1'),
        myMentalMapProvider.overrideWith(() => FakeMyMap(fullMapData())),
      ] else
        staffMentalMapProvider(_ctx).overrideWith((ref) async => fullMapData()),
    ],
    child: MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: reduce,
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
  ));
  for (var i = 0; i < 40; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Estilo do sistema no topo da tela (o mesmo ponto que o Flutter consulta).
Brightness? statusNoTopo(WidgetTester t, double w) {
  final layer = t.binding.renderViews.first.debugLayer;
  return layer
      ?.find<SystemUiOverlayStyle>(Offset(w / 2, 0))
      ?.statusBarIconBrightness;
}

Finder get _hint => find.byKey(kStageScrollHintKey);

ScrollPosition _pos(WidgetTester t) => t
    .state<ScrollableState>(find
        .descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable))
        .first)
    .position;

void main() {
  // Mede por retângulos: HUD (resumo + pílulas) inteiro dentro do palco e sem
  // tocar nó nem rótulo; setinha dentro do palco, sem cobrir nada, ou ausente.
  void conferir(WidgetTester t, Size size, double inset, {bool? esperaSeta}) {
    expect(t.takeException(), isNull);
    final stageF = find.byType(MentalMapConstellationStage);
    final palco = t.getRect(stageF);
    expect(palco.top, 0);
    expect(palco.bottom, greaterThanOrEqualTo(size.height.clamp(0, 1400)),
        reason: 'o palco cobre a tela (até o teto)');
    final texts = find.descendant(of: stageF, matching: find.byType(Text));
    final hudName = texts.evaluate().where((e) {
      final d = (e.widget as Text).data ?? '';
      return d.startsWith('Paciente ') && d.contains('áreas ativas');
    });
    expect(hudName, isNotEmpty);
    final pills = find.descendant(of: stageF, matching: find.byType(MapLayerPill));
    var hud = t.getRect(find.byWidget(hudName.first.widget));
    for (var i = 0; i < 3; i++) {
      hud = hud.expandToInclude(t.getRect(pills.at(i)));
    }
    expect(hud.top, greaterThanOrEqualTo(palco.top));
    expect(hud.bottom, lessThanOrEqualTo(palco.bottom), reason: 'HUD no palco');
    final nodes = t.widget<MentalMapConstellationStage>(stageF).nodes;
    final fora = <Rect>[];
    for (final n in nodes) {
      for (final label in [n.title, n.subtitle]) {
        final f = find.descendant(of: stageF, matching: find.text(label));
        for (var i = 0; i < f.evaluate().length; i++) {
          if (find
              .ancestor(of: f.at(i), matching: find.byType(MapLayerPill))
              .evaluate()
              .isNotEmpty) {
            continue;
          }
          final r = t.getRect(f.at(i));
          fora.add(r);
          expect(r.overlaps(hud), isFalse,
              reason: '"$label" $r toca o HUD $hud');
        }
      }
    }
    expect(fora, isNotEmpty);
    if (esperaSeta != null) {
      expect(_hint.evaluate().isNotEmpty, esperaSeta, reason: 'setinha');
    }
    if (_hint.evaluate().isNotEmpty) {
      final seta = t.getRect(_hint);
      expect(seta.width, greaterThanOrEqualTo(48));
      expect(seta.height, greaterThanOrEqualTo(48));
      expect(seta.bottom, lessThanOrEqualTo(size.height - inset),
          reason: 'acima da barra de gestos');
      expect(seta.top, greaterThanOrEqualTo(palco.top));
      expect(seta.bottom, lessThanOrEqualTo(palco.bottom));
      expect(seta.overlaps(hud), isFalse, reason: 'não cobre o HUD');
      for (final r in fora) {
        expect(seta.overlaps(r), isFalse, reason: 'não cobre rótulos');
      }
    }
  }

  const tamanhos = [
    Size(360, 800),
    Size(412, 915),
    Size(1280, 800),
    Size(360, 640),
    Size(800, 360),
    Size(800, 1280),
    Size(1024, 1366),
  ];
  for (final size in tamanhos) {
    for (final scale in const [1.0, 1.3]) {
      for (final inset in const [0.0, 24.0]) {
        testWidgets(
            '${size.width.toInt()}x${size.height.toInt()}, texto $scale, '
            'inset ${inset.toInt()}: palco cobre a tela, HUD e setinha '
            'dentro do palco e sem tocar nós', (t) async {
          await _pump(t, size: size, scale: scale, inset: inset);
          conferir(t, size, inset);
        });
      }
    }
  }

  // Onde a setinha tem de existir (a base do palco é a base da tela).
  for (final (size, inset) in const [
    (Size(412, 915), 24.0),
    (Size(412, 915), 0.0),
    (Size(360, 800), 0.0),
    (Size(800, 1280), 24.0),
    (Size(1024, 1366), 24.0),
    (Size(1024, 1366), 0.0),
  ]) {
    testWidgets('${size.width.toInt()}x${size.height.toInt()} inset '
        '${inset.toInt()}: tem setinha', (t) async {
      await _pump(t, size: size, inset: inset);
      conferir(t, size, inset, esperaSeta: true);
    });
  }

  // Tela baixa/letra grande ou mais alta que o teto: sem setinha.
  for (final (size, scale) in const [
    (Size(360, 640), 1.0),
    (Size(360, 640), 1.3),
    (Size(800, 360), 1.0),
    (Size(360, 800), 1.0), // inset 24: palco 824 > tela 800
  ]) {
    testWidgets('${size.width.toInt()}x${size.height.toInt()} texto $scale: '
        'sem setinha', (t) async {
      await _pump(t, size: size, scale: scale, inset: 24);
      conferir(t, size, 24, esperaSeta: false);
    });
  }

  testWidgets('a setinha rola até a seção clara, some e o mapa não muda',
      (t) async {
    final handle = t.ensureSemantics();
    await _pump(t, size: const Size(412, 915), inset: 24);
    expect(find.bySemanticsLabel(kStageScrollHintLabel), findsOneWidget);
    final alvo = t.getRect(find.byType(MentalMapConstellationStage)).bottom;
    await t.tap(_hint);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    // pára um inset de status antes (o título não fica sob o relógio)
    expect(_pos(t).pixels, closeTo(alvo - 24, 1));
    // fora da árvore de semântica e sem toque (o palco ainda aparece 24 px)
    final excl = t.widget<ExcludeSemantics>(
        find.ancestor(of: _hint, matching: find.byType(ExcludeSemantics)).first);
    expect(excl.excluding, isTrue, reason: 'depois de rolar a setinha some');
    expect(
        t.widget<AnimatedOpacity>(find.ancestor(
                of: _hint, matching: find.byType(AnimatedOpacity)).first)
            .opacity,
        0);
    handle.dispose();
  });

  testWidgets('depois do toque: título abaixo do relógio e ícones legíveis',
      (t) async {
    await _pump(t, size: const Size(412, 915), inset: 24);
    await t.tap(_hint);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final titulo = find.text('Mapa mental clínico');
    expect(titulo, findsOneWidget);
    expect(t.getRect(titulo).top, greaterThanOrEqualTo(24),
        reason: 'título abaixo do inset superior');
    // O recuo no topo é só o fundo escuro do palco (nada do HUD sob o relógio).
    final palco = t.getRect(find.byType(MentalMapConstellationStage));
    expect(palco.bottom, closeTo(24, 1));
    final pills = find.descendant(
        of: find.byType(MentalMapConstellationStage),
        matching: find.byType(MapLayerPill));
    for (var i = 0; i < 3; i++) {
      expect(t.getRect(pills.at(i)).bottom, lessThan(0),
          reason: 'pílulas já saíram da tela; nada sob o relógio');
    }
    // estilo lido no topo da tela: palco escuro, ícones claros
    expect(statusNoTopo(t, 412), Brightness.light);
  });

  testWidgets('leitor de tela aciona a setinha (toque)', (t) async {
    final handle = t.ensureSemantics();
    await _pump(t, size: const Size(412, 915));
    final node = t.getSemantics(_hint);
    t.semantics.performAction(
        find.semantics.byPredicate((n) => n.id == node.id),
        SemanticsAction.tap);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(_pos(t).pixels, greaterThan(300));
    handle.dispose();
  });

  testWidgets('reduzir movimento: rola direto, sem animação', (t) async {
    await _pump(t, size: const Size(412, 915), reduce: true);
    await t.tap(_hint);
    await t.pump();
    expect(_pos(t).pixels, greaterThan(300));
  });

  testWidgets('paciente: sem setinha (visão dela fica para a próxima etapa)',
      (t) async {
    await _pump(t, size: const Size(412, 915), patient: true);
    expect(_hint, findsNothing);
  });

  // Ícones da barra de status.
  SystemUiOverlayStyle estilo(WidgetTester t, int i) => t
      .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byType(AnnotatedRegion<SystemUiOverlayStyle>))
      .elementAt(i)
      .value;

  testWidgets('status: ícones claros no mapa escuro; escuros na seção clara',
      (t) async {
    await _pump(t, size: const Size(412, 915));
    final pos = _pos(t);
    pos.jumpTo(pos.maxScrollExtent); // monta a seção clara
    await t.pump(const Duration(milliseconds: 200));
    final todos = t
        .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byType(AnnotatedRegion<SystemUiOverlayStyle>))
        .map((w) => w.value.statusBarIconBrightness)
        .toList();
    expect(todos, contains(Brightness.light), reason: 'palco escuro');
    expect(todos, contains(Brightness.dark), reason: 'seção clara');
    expect(estilo(t, 0).statusBarIconBrightness, Brightness.light);
  });

  testWidgets('status: tema escuro, seção também escura (ícones claros)',
      (t) async {
    await _pump(t, size: const Size(412, 915), dark: true);
    final pos = _pos(t);
    pos.jumpTo(pos.maxScrollExtent);
    await t.pump(const Duration(milliseconds: 200));
    final todos = t
        .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byType(AnnotatedRegion<SystemUiOverlayStyle>))
        .map((w) => w.value.statusBarIconBrightness);
    expect(todos.toSet(), {Brightness.light});
  });

  testWidgets('status: paciente (claro) usa ícones escuros', (t) async {
    await _pump(t, size: const Size(412, 915), patient: true);
    expect(estilo(t, 0).statusBarIconBrightness, Brightness.dark);
  });
}
