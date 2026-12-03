// Mapa mental (laboratório, etapa 7): a página abaixo da constelação na mesma
// linguagem: fundo contínuo, vidro, trilhas de luz, abas = pílulas, 7 cartões,
// vazio com textos reais, paciente claro e reduzir movimento. Dados fictícios.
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
import 'package:terapia_esquema/shared/widgets/clay_card.dart';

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

Color _textColor(WidgetTester t, String text) {
  final w = t.widget<Text>(find.text(text).first);
  final style =
      w.style ?? DefaultTextStyle.of(t.element(find.text(text).first)).style;
  return style.color ??
      DefaultTextStyle.of(t.element(find.text(text).first)).style.color!;
}

double _fadeOf(WidgetTester t, String text) => t
    .widget<FadeTransition>(find
        .ancestor(
          of: find.text(text),
          matching: find.byKey(kMapRevealFadeKey),
        )
        .first)
    .opacity
    .value;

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
  const modules = [
    'Resultados dos questionários',
    'Demandas terapêuticas',
    'Objetivos ativos',
    'Check-in recente',
    'Monitor diário recente',
    'Linha do tempo',
    'Genograma',
  ];

  group('psicóloga: fundo noturno contínuo', () {
    testWidgets('palco escuro; o resto da página é claro (sem noturno)',
        (t) async {
      await _pump(t, patient: false);
      // estrelas só no palco: o fundo estelar contínuo não existe mais abaixo
      final night = t.widget<MapNight>(find.byType(MapNight).first);
      expect(night.dark, isFalse, reason: 'abaixo do palco: claro');
      expect(t.widget<MapNightBackdrop>(find.byType(MapNightBackdrop)).dark,
          isFalse);
      expect(find.byType(ClayCard), findsNothing);
      expect(find.byType(GlassPanel), findsWidgets);
      // texto escuro sobre a folha clara
      expect(
          _textColor(t, 'Síntese clínica').computeLuminance(), lessThan(.35));
      expect(_textColor(t, 'Resultados dos questionários').computeLuminance(),
          lessThan(.35));
      // o palco da constelação segue noturno (psicóloga)
      final stage = find.byType(MentalMapConstellationStage);
      expect(stage, findsOneWidget);
      expect(
        find.descendant(
          of: stage,
          matching: find.byWidgetPredicate((w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).gradient is LinearGradient &&
              ((w.decoration as BoxDecoration).gradient! as LinearGradient)
                      .colors
                      .first ==
                  const Color(0xFF0D1B3D)),
        ),
        findsWidgets,
        reason: 'palco com fundo noturno',
      );
      expect(t.takeException(), isNull);
    });

    testWidgets('indicadores: ranking em mini-nós, número em destaque, '
        'demandas em trilha e check-in em pílulas', (t) async {
      await _pump(t, patient: false);
      expect(find.byType(RankNode), findsWidgets);
      expect(find.byType(ScoreBadge), findsWidgets);
      expect(find.text('7/10'), findsWidgets);
      // demanda com intensidade ganha trilha; contraste AA do número
      for (final b in t.widgetList<ScoreBadge>(find.byType(ScoreBadge))) {
        final ink = mapSeverityText(b.color, false);
        final bg = Color.alphaBlend(b.color.withValues(alpha: .12), Colors.white);
        expect(_contrast(ink, bg), greaterThanOrEqualTo(4.5),
            reason: 'AA ${b.text}');
      }
      expect(find.byType(PillMeter), findsWidgets);
    });

    testWidgets('resumo por módulo: badge + trilha compacta nos indicadores',
        (t) async {
      await _pump(t, patient: false, height: 8000);
      final card = find.ancestor(
          of: find.text('Resultados dos questionários'),
          matching: find.byType(MentalMapSectionCard));
      expect(
          find.descendant(of: card.first, matching: find.byType(ScoreBadge)),
          findsWidgets);
      final trails = t.widgetList<LightTrailBar>(find.descendant(
          of: card.first, matching: find.byType(LightTrailBar)));
      expect(trails, isNotEmpty);
      expect(trails.every((b) => b.compact), isTrue);
      final dem = find.ancestor(
          of: find.text('Demandas terapêuticas').last,
          matching: find.byType(MentalMapSectionCard));
      expect(find.descendant(of: dem.first, matching: find.text('7/10')),
          findsWidgets);
      expect(t.takeException(), isNull);
    });

    testWidgets('barras são trilhas de luz com a cor da severidade', (t) async {
      await _pump(t, patient: false);
      final bars = t.widgetList<LightTrailBar>(find.byType(LightTrailBar));
      expect(bars, isNotEmpty);
      final severe = {
        for (final s in AppSeverity.values)
          if (s.hasSeverity) s.color
      };
      expect(bars.where((b) => severe.contains(b.color)), isNotEmpty,
          reason: 'cor = severidade real');
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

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

    testWidgets('resumo por módulo: 7 cartões reais com Ver detalhes',
        (t) async {
      await _pump(t, patient: false);
      expect(find.text('Resumo por módulo'), findsOneWidget);
      for (final m in modules) {
        expect(find.text(m), findsWidgets, reason: m);
      }
      // os 7 cartões são MentalMapSectionCard com esses títulos
      final titles = {
        for (final c in t.widgetList<MentalMapSectionCard>(
            find.byType(MentalMapSectionCard)))
          c.title
      };
      expect(titles.containsAll(modules), isTrue);
      expect(find.byType(MentalMapSectionCard), findsNWidgets(8)); // + síntese
      expect(find.text('Ver detalhes'), findsNWidgets(7));
      // estrelas nas hipóteses e nos focos
      expect(find.byType(StarChip), findsNWidgets(4));
      expect(find.text('Padrão de autoexigência'), findsOneWidget);
    });

    testWidgets('360 px com texto 1.3: sem estouro', (t) async {
      await _pump(t, patient: false, scale: 1.3, height: 6000);
      expect(t.takeException(), isNull);
    });

    testWidgets('vazio: textos reais de sempre', (t) async {
      await _pump(t, patient: false, empty: true, height: 3600);
      expect(find.text('Mapa ainda em formação'), findsOneWidget);
      expect(find.text('Nada por aqui ainda'),
          findsNWidgets(8)); // 7 módulos + síntese
      expect(find.text('Nenhum resultado clínico concluído disponível.'),
          findsOneWidget);
      expect(find.text('Núcleo clínico vazio'), findsOneWidget);
      expect(find.text('Ver detalhes'), findsNWidgets(7));
      expect(t.takeException(), isNull);
    });
  });

  group('paciente: mesma estrutura, versão clara', () {
    testWidgets('painéis de vidro claros e textos escuros', (t) async {
      await _pump(t, patient: true);
      final night = t.widget<MapNight>(find.byType(MapNight).first);
      expect(night.dark, isFalse);
      expect(find.byType(GlassPanel), findsWidgets);
      expect(find.byType(LightTrailBar), findsWidgets);
      expect(find.text('Resumo por módulo'), findsOneWidget);
      expect(find.text('Ver detalhes'), findsNWidgets(7));
      expect(_textColor(t, 'Síntese clínica').computeLuminance(), lessThan(.4));
      expect(t.takeException(), isNull);
    });

    testWidgets('360 px com texto 1.3: sem estouro', (t) async {
      await _pump(t, patient: true, scale: 1.3, height: 6000);
      expect(t.takeException(), isNull);
    });
  });

  group('entrada ao rolar', () {
    testWidgets('fade+subida uma vez; o que está fora da tela espera',
        (t) async {
      final handle = t.ensureSemantics();
      await _pump(t, patient: false, height: 800, frames: 12);
      // O palco cobre a tela (800): rola um pouco para a seção entrar no que é
      // montado sem ficar à vista (o item continua fora da tela).
      final lista = t.state<ScrollableState>(find
          .descendant(
              of: find.byType(ListView).first, matching: find.byType(Scrollable))
          .first);
      lista.position.jumpTo(300);
      await t.pump();
      final far = find.ancestor(
        of: find.text('Genograma'),
        matching: find.byKey(kMapRevealFadeKey),
      );
      // fora da tela: invisível e sem animação em curso
      expect(far, findsWidgets);
      expect(t.widget<FadeTransition>(far.first).opacity.value, 0);
      // semântica continua disponível
      expect(find.bySemanticsLabel(RegExp('Genograma')), findsWidgets);
      await t.drag(find.byType(ListView).first, const Offset(0, -9000));
      await t.pump();
      for (var i = 0; i < 11; i++) {
        await t.pump(const Duration(milliseconds: 100)); // ≤ 900 ms de teto
      }
      expect(_fadeOf(t, 'Genograma'), 1.0,
          reason: 'terminou: nada fica animando depois');
      handle.dispose();
    });

    testWidgets('tudo que já está na tela entra em até 900 ms', (t) async {
      await _pump(t, patient: false, height: 8000, frames: 0);
      await t.pump();
      // o mapa só entra depois da carga mínima de 350 ms (etapa 11)
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      // 11 quadros de 100 ms = 1,1 s depois do primeiro (teto de 900 ms)
      for (var i = 0; i < 11; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(_allFades(t).every((o) => o == 1.0), isTrue);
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

    testWidgets(
        'salto de rolagem: acima da tela vai ao final sem animar; sair da '
        'tela durante a entrada para o controller', (t) async {
      await _pump(t, patient: false, height: 800, frames: 12);
      final pos =
          t.state<ScrollableState>(find.byType(Scrollable).first).position;
      // salta para o fim: seções do meio ficam ACIMA da tela
      pos.jumpTo(pos.maxScrollExtent);
      await t.pump(); // quadro do salto
      await t.pump(const Duration(milliseconds: 16)); // post-frame: confere
      expect(_fadeOf(t, 'Objetivos ativos'), 1.0,
          reason: 'já acima da tela: estado final, sem animar');
      expect(_fadeOf(t, 'Resumo por módulo'), 1.0);
      // a última está na tela: entra em passos (não instantâneo)
      expect(_fadeOf(t, 'Genograma'), lessThan(1.0));
      await t.pump(const Duration(milliseconds: 60));
      final mid = _fadeOf(t, 'Genograma');
      expect(mid, inInclusiveRange(0.0, 1.0));

      // sai da tela no meio da entrada: vai ao final e para
      pos.jumpTo(2400);
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      expect(_fadeOf(t, 'Genograma'), 1.0);
      await t.pump(const Duration(milliseconds: 16));
      expect(t.hasRunningAnimations, isFalse,
          reason: 'sem controller/ticker ativo');
      expect(t.takeException(), isNull);
    });
  });

  group('ciclo 1 da Etapa 8 (revisão)', () {
    testWidgets('paciente: nenhuma cor de severidade nem "Ver resultado"',
        (t) async {
      await _pump(t, patient: true, height: 8000);
      final severe = {
        for (final s in AppSeverity.values)
          if (s.hasSeverity) s.color
      };
      final trails = t.widgetList<LightTrailBar>(find.byType(LightTrailBar));
      final badges = t.widgetList<ScoreBadge>(find.byType(ScoreBadge));
      expect(trails, isNotEmpty);
      expect(badges, isNotEmpty);
      expect(trails.where((b) => severe.contains(b.color)), isEmpty);
      expect(badges.where((b) => severe.contains(b.color)), isEmpty);
      expect(find.text('Ver resultado'), findsNothing);
      // tom único
      expect({...trails.map((b) => b.color), ...badges.map((b) => b.color)}
          .length, lessThanOrEqualTo(1));
    });

    testWidgets('psicóloga continua vendo a severidade', (t) async {
      await _pump(t, patient: false, height: 8000);
      final severe = {
        for (final s in AppSeverity.values)
          if (s.hasSeverity) s.color
      };
      expect(
          t
              .widgetList<ScoreBadge>(find.byType(ScoreBadge))
              .where((b) => severe.contains(b.color)),
          isNotEmpty);
    });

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

    testWidgets('Resumo: trilha = escore / máximo real; sem máximo, sem trilha',
        (t) async {
      await _pump(t, patient: false, height: 8000);
      final card = find.ancestor(
          of: find.text('Resultados dos questionários'),
          matching: find.byType(MentalMapSectionCard));
      final fr = t
          .widgetList<LightTrailBar>(find.descendant(
              of: card.first, matching: find.byType(LightTrailBar)))
          .map((b) => b.fraction)
          .toList();
      // YSQ 24/30, 19,5/30, 12/30 e YAMI 87/120, 62/120; apego e coping
      // não têm máximo: sem trilha
      expect(fr.length, 5, reason: '$fr');
      expect(fr[0], closeTo(.8, .001));
      expect(fr[1], closeTo(.65, .001));
      expect(fr[2], closeTo(.4, .001));
      expect(fr[3], closeTo(87 / 120, .001));
      expect(fr.every((f) => f < 1.0), isTrue);
      expect(find.text('de 30'), findsWidgets);
      expect(find.text('de 120'), findsWidgets);
      expect(find.text('19,5'), findsWidgets);
      expect(find.text('24'), findsWidgets);
      expect(find.text('4,8'), findsNothing);
    });

    testWidgets('código técnico não aparece; severity_* colore a psicóloga',
        (t) async {
      await _pump(t, patient: false, height: 8000);
      expect(find.textContaining('YSQ_SCHEMA'), findsNothing);
      expect(find.textContaining('YAMI_'), findsNothing);
      expect(find.textContaining('schema ·'), findsNothing);
      final colors = t
          .widgetList<ScoreBadge>(find.byType(ScoreBadge))
          .map((b) => b.color)
          .toSet();
      expect(colors, contains(AppSeverity.high.color));
      expect(colors, contains(AppSeverity.moderate.color));
      expect(colors, contains(AppSeverity.low.color));
    });

    testWidgets('selo âmbar "Aguardando revisão" (ícone, AA), não texto vermelho',
        (t) async {
      await _pump(t, patient: false, height: 8000);
      final seal = find.byKey(const ValueKey('review-seal'));
      expect(seal, findsWidgets);
      expect(find.text('Aguardando revisão clínica do terapeuta.'),
          findsWidgets);
      expect(find.descendant(of: seal.first, matching: find.byType(Icon)),
          findsOneWidget);
      final text = t.widget<Text>(
          find.descendant(of: seal.first, matching: find.byType(Text)));
      final ink = text.style!.color!;
      final bg = Color.alphaBlend(
          AppSeverity.moderate.color.withValues(alpha: .12), Colors.white);
      expect(_contrast(ink, bg), greaterThanOrEqualTo(4.5));
      expect(ink, isNot(Theme.of(t.element(seal.first)).colorScheme.error));
    });

    testWidgets('paciente: números pt-BR, tom neutro, sem código nem severidade',
        (t) async {
      await _pump(t, patient: true, height: 8000);
      final severe = {
        for (final s in AppSeverity.values)
          if (s.hasSeverity) s.color
      };
      expect(
          t
              .widgetList<ScoreBadge>(find.byType(ScoreBadge))
              .where((b) => severe.contains(b.color)),
          isEmpty);
      expect(
          t
              .widgetList<LightTrailBar>(find.byType(LightTrailBar))
              .where((b) => severe.contains(b.color)),
          isEmpty);
      expect(find.textContaining('YSQ_SCHEMA'), findsNothing);
      expect(find.text('Ver resultado'), findsNothing);
      expect(find.text('24'), findsWidgets);
    });

    testWidgets('semântica: valor dos indicadores lido pelo leitor de tela',
        (t) async {
      final handle = t.ensureSemantics();
      await _pump(t, patient: false, height: 8000);
      expect(find.bySemanticsLabel(RegExp(r'24')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp(r'7/10')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp(r'Humor: 6/10')), findsWidgets);
      handle.dispose();
    });
  });

  group('Etapa 9: folha de detalhe do nó', () {
    Future<void> openNode(WidgetTester t, String label) async {
      await t.tap(find.bySemanticsLabel(RegExp('^$label')).first);
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('faixa e orbe na cor do nó; itens ranqueados com badge',
        (t) async {
      final h = t.ensureSemantics();
      await _pump(t, patient: false);
      await openNode(t, 'Esquemas');
      final sheet = find.byType(MentalMapNodeDetailSheet);
      expect(sheet, findsOneWidget);
      final band = t.widget<Container>(find.byKey(const ValueKey('sheet-band')));
      final bandColor =
          ((band.decoration! as BoxDecoration).gradient! as LinearGradient)
              .colors
              .first;
      final orb = t.widget<Container>(find.byKey(const ValueKey('sheet-orb')));
      final orbInner = (orb.child! as DecoratedBox).decoration as BoxDecoration;
      final orbColor = (orbInner.gradient! as LinearGradient).colors.last;
      expect(bandColor.a, closeTo(.20, .01));
      expect(bandColor.toARGB32() & 0xFFFFFF, orbColor.toARGB32() & 0xFFFFFF,
          reason: 'faixa e orbe na mesma cor do nó');
      expect(find.byKey(const ValueKey('sheet-state-chip')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.byType(RankNode)),
          findsWidgets);
      expect(find.descendant(of: sheet, matching: find.byType(ScoreBadge)),
          findsWidgets);
      expect(find.text('Origem dos dados'), findsOneWidget);
      expect(find.text('Itens principais'), findsOneWidget);
      // item inteiro lido pela semântica
      expect(find.bySemanticsLabel(RegExp(r'Defectividade / Vergonha, 24 de 30, Ativado')),
          findsWidgets);
      expect(t.takeException(), isNull);
      h.dispose();
    });

    testWidgets('paciente: sem cor de severidade e sem "Ver resultado"',
        (t) async {
      final h = t.ensureSemantics();
      await _pump(t, patient: true);
      await openNode(t, 'Esquemas');
      final sheet = find.byType(MentalMapNodeDetailSheet);
      expect(sheet, findsOneWidget);
      final severe = {
        for (final s in AppSeverity.values)
          if (s.hasSeverity) s.color
      };
      final badges = t.widgetList<ScoreBadge>(
          find.descendant(of: sheet, matching: find.byType(ScoreBadge)));
      final trails = t.widgetList<LightTrailBar>(
          find.descendant(of: sheet, matching: find.byType(LightTrailBar)));
      expect(badges.where((b) => severe.contains(b.color)), isEmpty);
      expect(trails.where((b) => severe.contains(b.color)), isEmpty);
      expect(find.text('Ver resultado'), findsNothing);
      h.dispose();
    });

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

    testWidgets('nó vazio: estado vazio caprichado com o texto de sempre',
        (t) async {
      final h = t.ensureSemantics();
      await _pump(t, patient: false, empty: true);
      await openNode(t, 'Esquemas');
      expect(find.byKey(const ValueKey('sheet-empty')), findsOneWidget);
      expect(find.text('Nenhum dado registrado neste nó ainda.'),
          findsOneWidget);
      expect(t.takeException(), isNull);
      h.dispose();
    });

    testWidgets('cascata ≤ 300 ms; reduzir movimento = direto', (t) async {
      final h = t.ensureSemantics();
      await _pump(t, patient: false);
      await t.tap(find.bySemanticsLabel(RegExp('^Esquemas')).first);
      // rota da folha sobe (~250 ms) e a cascata dura 300 ms
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final fades = find.descendant(
          of: find.byType(SingleChildScrollView).last,
          matching: find.byType(FadeTransition));
      for (final f in t.widgetList<FadeTransition>(fades)) {
        expect(f.opacity.value, 1.0);
      }
      h.dispose();
    });

    testWidgets('reduzir movimento: sem fades de entrada na folha',
        (t) async {
      final h = t.ensureSemantics();
      await _pump(t, patient: false, reduceMotion: true);
      await openNode(t, 'Esquemas');
      expect(find.byType(MentalMapNodeDetailSheet), findsOneWidget);
      final fades = find.descendant(
          of: find.byType(MentalMapNodeDetailSheet),
          matching: find.byType(FadeTransition));
      expect(fades, findsNothing);
      h.dispose();
    });
  });
}
