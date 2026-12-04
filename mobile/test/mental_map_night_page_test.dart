// Mapa mental: widgets do visual noturno (pílulas, trilha, folha) e reduzir
// movimento. A página abaixo da constelação saiu (o mapa é a tela inteira).
// Dados fictícios.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/theme/app_severity.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_node_detail.dart';
import 'package:terapia_esquema/features/mental_map/presentation/patient_mental_map_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/constellation/constellation_stage.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/glass/map_night.dart';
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
  double width = 360,
  double height = 4200,
  int frames = 22,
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
  for (var i = 0; i < frames; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

List<double> _allFades(WidgetTester t) => [
      for (final w
          in t.widgetList<FadeTransition>(find.byKey(kMapRevealFadeKey)))
        w.opacity.value,
    ];

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + .05) / (lo + .05);
}

void main() {

  group('psicóloga: fundo noturno contínuo', () {
    testWidgets('abas = pílulas sincronizadas com a constelação (≥ 48 px)',
        (t) async {
      final handle = t.ensureSemantics();
      await _pump(t, patient: false);
      MentalMapFormulationTab? layer() => t
          .widget<MentalMapConstellationStage>(
              find.byType(MentalMapConstellationStage))
          .layer;
      // a pílula da aba (a última 'Plano' na árvore) tem 48 de altura
      final planPill = find.bySemanticsLabel('Plano de tratamento').last;
      expect(t.getSize(planPill).height, greaterThanOrEqualTo(48));
      await t.tap(planPill);
      await t.pump();
      expect(layer(), MentalMapFormulationTab.plan);
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Estilos parentais (por figura)'), findsNothing);
      await t.tap(find
          .byWidgetPredicate(
              (w) => w is MapLayerPill && w.label == 'Linha do tempo')
          .last);
      await t.pump(const Duration(milliseconds: 400));
      expect(layer(), MentalMapFormulationTab.history);
      handle.dispose();
    });

  });

  group('paciente: mesma estrutura, versão clara', () {
    testWidgets('360 px com texto 1.3: sem estouro', (t) async {
      await _pump(t, patient: true, scale: 1.3, height: 6000);
      expect(t.takeException(), isNull);
    });
  });


  group('reduzir movimento', () {
    testWidgets('estado final direto, sem ticker nem animação em curso',
        (t) async {
      // carga mínima de 350 ms + cruzamento de 0,2 s (etapa 11)
      await _pump(t, patient: false, reduceMotion: true, frames: 10);
      expect(_allFades(t).every((o) => o == 1.0), isTrue,
          reason: 'sem fade de entrada: tudo no estado final');
      final probe = MentalMapConstellationStage.debugProbe!;
      expect(probe.clockRunning, isFalse);
      expect(probe.entranceAnimating, isFalse);
      await t.pumpAndSettle();
      expect(t.hasRunningAnimations, isFalse);
      expect(t.binding.hasScheduledFrame, isFalse);
    });
  });

  group('ciclo 1: pílulas e entrada (revisão)', () {
    testWidgets('pílula expõe a ação de toque na semântica (button+selected)',
        (t) async {
      final handle = t.ensureSemantics();
      await _pump(t, patient: false);
      MentalMapFormulationTab? layer() => t
          .widget<MentalMapConstellationStage>(
              find.byType(MentalMapConstellationStage))
          .layer;
      final pill = find.bySemanticsLabel('Plano de tratamento').last;
      expect(
        t.getSemantics(pill),
        matchesSemantics(
          label: 'Plano de tratamento',
          isButton: true,
          hasTapAction: true,
          hasSelectedState: true,
          isSelected: false,
        ),
      );
      // dispara a ação de semântica (não um toque no ponteiro)
      t.semantics.tap(find.semantics.byLabel('Plano de tratamento').last);
      await t.pump();
      expect(layer(), MentalMapFormulationTab.plan);
      await t.pump(const Duration(milliseconds: 400));
      expect(
        t.getSemantics(find.bySemanticsLabel('Plano de tratamento').last),
        matchesSemantics(
          label: 'Plano de tratamento',
          isButton: true,
          hasTapAction: true,
          hasSelectedState: true,
          isSelected: true,
        ),
      );
      handle.dispose();
    });

    test('pílula selecionada: contraste ≥ 4,5:1 nas pontas e no meio', () {
      for (final c in kMapPillGradient) {
        expect(_contrast(Colors.white, c), greaterThanOrEqualTo(4.5),
            reason: 'branco sobre $c');
      }
      // o gradiente interpolado também (amostras ao longo dele)
      const g = LinearGradient(colors: kMapPillGradient);
      for (var i = 0; i <= 20; i++) {
        final x = i / 20;
        final c = g.colors.length == 3
            ? (x < .5
                ? Color.lerp(g.colors[0], g.colors[1], x * 2)!
                : Color.lerp(g.colors[1], g.colors[2], (x - .5) * 2)!)
            : g.colors.first;
        expect(_contrast(Colors.white, c), greaterThanOrEqualTo(4.5));
      }
    });

    testWidgets('pílula montada usa o gradiente AA com texto branco',
        (t) async {
      await t.pumpWidget(MaterialApp(
        home: Material(
          child: MapLayerPill(
            label: 'Esquemas',
            selected: true,
            dark: true,
            onTap: () {},
          ),
        ),
      ));
      final box = t.widget<AnimatedContainer>(find.byType(AnimatedContainer));
      final grad =
          (box.decoration! as BoxDecoration).gradient! as LinearGradient;
      for (final c in grad.colors) {
        expect(_contrast(Colors.white, c), greaterThanOrEqualTo(4.5));
      }
      expect(t.widget<Text>(find.text('Esquemas')).style!.color, Colors.white);
    });

  });

  group('ciclo 1 da Etapa 8 (revisão)', () {
    testWidgets('cabeça da trilha a 100% fica dentro da largura', (t) async {
      await t.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              child: LightTrailBar(fraction: 1.0, color: Colors.red),
            ),
          ),
        ),
      ));
      await t.pump(const Duration(milliseconds: 600));
      final box = t.getRect(find.byType(LightTrailBar));
      final head = t.getRect(find.byWidgetPredicate(
          (w) => w is Container && w.constraints?.maxWidth == 14));
      expect(head.right, lessThanOrEqualTo(box.right + .01));
      expect(head.left, greaterThanOrEqualTo(box.left - .01));
      expect(t.takeException(), isNull);
    });

  });

  group('Etapa 9: folha de detalhe do nó', () {
    // A folha não abre mais pelo mapa (a árvore tomou o lugar): aqui ela é
    // testada direto, enquanto o widget existir.

    testWidgets('paciente (direto): itens com escore em tom neutro, com trilha',
        (t) async {
      const red = Color(0xFFDC2626);
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MentalMapNodeDetailSheet(
            showSeverity: false,
            accent: red,
            icon: Icons.favorite,
            onPrimaryTap: () {},
            detail: const MentalMapNodeDetail(
              id: 'schemas',
              title: 'Esquemas',
              items: ['Abandono 24/30', 'Padrões 18/30'],
              dataSource: 'YSQ',
              ctaLabel: 'Abrir',
              severityColorKey: 'red',
            ),
          ),
        ),
      ));
      await t.pump(const Duration(milliseconds: 400));
      final primary = AppTheme.light.colorScheme.primary;
      final badges = t.widgetList<ScoreBadge>(find.byType(ScoreBadge));
      final trails = t.widgetList<LightTrailBar>(find.byType(LightTrailBar));
      expect(badges.length, 2);
      expect(trails.length, 2);
      expect(badges.every((b) => b.color == primary), isTrue);
      expect(trails.every((b) => b.color == primary && b.compact), isTrue);
      expect(trails.first.fraction, closeTo(.8, .01), reason: 'máx. 6');
      expect(find.byType(RankNode), findsNWidgets(2));
      expect(t.takeException(), isNull);
    });

    Widget levelSheet({required bool severity}) => MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: MentalMapNodeDetailSheet(
              showSeverity: severity,
              accent: const Color(0xFF7B5CF6),
              icon: Icons.favorite,
              onPrimaryTap: () {},
              detail: const MentalMapNodeDetail(
                id: 'schemas',
                title: 'Esquemas',
                items: [
                  'A — Muito elevado',
                  'B — Elevado',
                  'C — Moderado',
                  'D — Baixo',
                ],
                dataSource: 'YSQ',
                ctaLabel: 'Abrir',
                severityColorKey: 'red',
              ),
            ),
          ),
        );

    testWidgets('psicóloga: badge e anel na cor da severidade de cada nível',
        (t) async {
      t.view.physicalSize = const Size(400, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(levelSheet(severity: true));
      await t.pump(const Duration(milliseconds: 400));
      final want = [
        AppSeverity.critical.color,
        AppSeverity.high.color,
        AppSeverity.moderate.color,
        AppSeverity.low.color,
      ];
      expect(t.widgetList<ScoreBadge>(find.byType(ScoreBadge)).map((b) => b.color),
          want);
      expect(t.widgetList<RankNode>(find.byType(RankNode)).map((r) => r.color),
          want);
      expect(want.toSet().length, 4, reason: 'cores distintas por nível');
    });

    testWidgets('paciente: nível como texto discreto, sem badge, tom neutro',
        (t) async {
      t.view.physicalSize = const Size(400, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(levelSheet(severity: false));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(ScoreBadge), findsNothing);
      expect(find.byKey(const ValueKey('sheet-level-text')), findsNWidgets(4));
      expect(find.text('Muito elevado'), findsOneWidget);
      final primary = AppTheme.light.colorScheme.primary;
      expect(t.widgetList<RankNode>(find.byType(RankNode)).every((r) => r.color == primary),
          isTrue);
      final severe = {
        for (final s in AppSeverity.values)
          if (s.hasSeverity) s.color
      };
      expect(t.widgetList<LightTrailBar>(find.byType(LightTrailBar)).where((b) => severe.contains(b.color)),
          isEmpty);
    });

    Future<void> openSheet(
      WidgetTester t, {
      VoidCallback? onPrimary,
      VoidCallback? onSecondary,
    }) async {
      t.view.physicalSize = const Size(400, 1200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMentalMapNodeDetailSheet(
                context: context,
                icon: Icons.psychology_outlined,
                accent: const Color(0xFF7B5CF6),
                onPrimaryTap: onPrimary ?? () {},
                onSecondaryTap: onSecondary ?? () {},
                detail: const MentalMapNodeDetail(
                  id: 'schemas',
                  title: 'Esquemas',
                  items: ['A — Elevado', 'B 4,1'],
                  dataSource: 'YSQ',
                  ctaLabel: 'Abrir dashboard clínico',
                  secondaryCtaLabel: 'Ver resultado',
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ));
      await t.tap(find.text('Abrir'));
      await t.pump();
    }

    testWidgets('nível→cor: 5 rótulos canônicos, variantes e desconhecido',
        (t) async {
      t.view.physicalSize = const Size(400, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      const nodeColor = Color(0xFF7B5CF6);
      const labels = [
        'Baixo',
        'Moderado-baixo',
        'Moderado',
        'Elevado',
        'Muito elevado',
        'muito elevado',
        'Moderado - baixo',
        'ELEVADO',
        'Intenso',
      ];
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MentalMapNodeDetailSheet(
            accent: nodeColor,
            icon: Icons.favorite,
            onPrimaryTap: () {},
            detail: MentalMapNodeDetail(
              id: 'schemas',
              title: 'Esquemas',
              items: [for (final l in labels) 'X — $l'],
              dataSource: 'YSQ',
              ctaLabel: 'Abrir',
            ),
          ),
        ),
      ));
      await t.pump(const Duration(milliseconds: 400));
      final want = [
        AppSeverity.low.color,
        AppSeverity.moderate.color,
        AppSeverity.moderate.color,
        AppSeverity.high.color,
        AppSeverity.critical.color,
        AppSeverity.critical.color,
        AppSeverity.moderate.color,
        AppSeverity.high.color,
        nodeColor, // desconhecido: cor do nó, não cinza
      ];
      expect(
          t.widgetList<ScoreBadge>(find.byType(ScoreBadge)).map((b) => b.color),
          want);
      expect(t.widgetList<RankNode>(find.byType(RankNode)).map((r) => r.color),
          want);
    });

    testWidgets('cascata conclui em ≤ 300 ms (opacidade final)', (t) async {
      await openSheet(t);
      // a rota sobe (~250 ms); a cascata (300 ms) começa com a folha montada
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final fades = t.widgetList<FadeTransition>(find.descendant(
          of: find.byType(SingleChildScrollView).last,
          matching: find.byType(FadeTransition)));
      expect(fades, isNotEmpty);
      expect(fades.every((f) => f.opacity.value == 1.0), isTrue);
    });

    testWidgets('fechar no meio da animação: sem erro nem ticker pendente',
        (t) async {
      await openSheet(t);
      await t.pump(const Duration(milliseconds: 100));
      Navigator.of(t.element(find.byType(MentalMapNodeDetailSheet))).pop();
      await t.pumpAndSettle();
      expect(find.byType(MentalMapNodeDetailSheet), findsNothing);
      expect(t.takeException(), isNull);
      expect(t.hasRunningAnimations, isFalse);
    });

    testWidgets('botões disparam o callback depois de fechar a folha',
        (t) async {
      var primary = 0;
      var secondary = 0;
      await openSheet(
        t,
        onPrimary: () => primary++,
        onSecondary: () => secondary++,
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Abrir dashboard clínico'));
      await t.pumpAndSettle();
      expect(primary, 1);
      expect(find.byType(MentalMapNodeDetailSheet), findsNothing);
      await t.tap(find.text('Abrir'));
      await t.pumpAndSettle();
      await t.tap(find.text('Ver resultado'));
      await t.pumpAndSettle();
      expect(secondary, 1);
      expect(find.byType(MentalMapNodeDetailSheet), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('360 px com texto 1.3: sem estouro; botões ≥ 48 px', (t) async {
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMentalMapNodeDetailSheet(
                context: context,
                icon: Icons.psychology_outlined,
                accent: const Color(0xFFDC2626),
                stateLabel: 'Preenchido',
                onPrimaryTap: () {},
                onSecondaryTap: () {},
                detail: MentalMapNodeDetail(
                  id: 'schemas',
                  title: 'Esquemas (YSQ)',
                  items: const [
                    'Defectividade / Vergonha — Alto',
                    'Abandono / Instabilidade 4,1',
                    'Padrões Inflexíveis 3,6',
                  ],
                  dataSource: 'YSQ-S3 — última resposta concluída pelo paciente',
                  lastUpdatedAt: DateTime(2026, 11, 20),
                  ctaLabel: 'Abrir dashboard clínico',
                  secondaryCtaLabel: 'Ver resultado',
                  severityColorKey: 'red',
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ));
      await t.tap(find.text('Abrir'));
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(MentalMapNodeDetailSheet), findsOneWidget);
      expect(t.takeException(), isNull);
      for (final b in t.widgetList(find.byType(OutlinedButton))) {
        expect(t.getRect(find.byWidget(b)).height, greaterThanOrEqualTo(48));
      }
      expect(
          t.getRect(find.widgetWithText(InkWell, 'Abrir dashboard clínico').first)
              .height,
          greaterThanOrEqualTo(48));
    });

  });
}
