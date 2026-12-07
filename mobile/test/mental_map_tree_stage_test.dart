// Mapa em árvore, Etapa 2 (palco): caminho completo nas duas visões, voltar
// (cabeçalho, pai, trilha, centro e botão do sistema), Pendente, reduzir
// movimento, leitor de tela e disposição sem sobreposição. Dados fictícios.
import 'dart:io';
import 'dart:ui' show SemanticsAction;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_data.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_problem_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_questionnaire_block.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_score_highlight.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_tree.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_tree_builder.dart';
import 'package:terapia_esquema/features/mental_map/presentation/mental_map_navigation_targets.dart';
import 'package:terapia_esquema/features/mental_map/presentation/patient_mental_map_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/constellation/constellation_stage.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/personality_assessment/domain/personality_assessment.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/psychoeducation/domain/psychoeducation_module.dart';
import 'package:terapia_esquema/features/psychoeducation/providers/psychoeducation_providers.dart';

import 'support_mapa_lab_fixture.dart';

const _ctx = StaffMentalMapContext(
  role: ProfileRole.psychologist,
  patientId: 'pac-1',
);

const longGoal = 'Conversar com meu irmão sobre o que aconteceu na infância '
    'sem interromper, sem me defender o tempo todo e sem sair da sala';

MentalMapScoreHighlight _h(String code, String name, double score) =>
    MentalMapScoreHighlight(
      name: name,
      code: code,
      kind: 'schema',
      score: score,
      maxPossibleScore: 6,
      severityColorKey: 'severity_high',
      severityLabel: 'Muito elevado',
    );

/// O mapa fictício do laboratório com esquemas do catálogo (domínios), uma
/// demanda a mais de texto longo e um perfil de personalidade compartilhado.
MentalMapData treeData() {
  final base = fullMapData();
  final done = DateTime(2026, 10, 20);
  final when = DateTime(2026, 10, 1);
  return MentalMapData(
    patientName: base.patientName,
    caseMap: base.caseMap,
    caseSummary: base.caseSummary,
    validationSummary: base.validationSummary,
    clinicalCore: base.clinicalCore,
    historyLinks: base.historyLinks,
    therapyPlan: base.therapyPlan,
    questionnaires: [
      MentalMapQuestionnaireBlock(
        responseId: 'r1',
        questionnaireCode: 'YSQ_S3_V1',
        questionnaireName: 'Questionário de Esquemas de Young (YSQ-S3)',
        completedAt: done,
        activatedSchemas: [
          _h('YSQ_SCHEMA_DEFECTIVENESS_SHAME', 'Defectividade/Vergonha', 4.8),
          _h('YSQ_SCHEMA_ABANDONMENT_INSTABILITY', 'Abandono/Instabilidade',
              4.1),
        ],
        highlights: [
          _h('YSQ_SCHEMA_DEFECTIVENESS_SHAME', 'Defectividade/Vergonha', 4.8),
          _h('YSQ_SCHEMA_ABANDONMENT_INSTABILITY', 'Abandono/Instabilidade',
              4.1),
          _h('YSQ_SCHEMA_ENMESHMENT_UNDEVELOPED_SELF',
              'Emaranhamento/Self subdesenvolvido', 3.2),
          _h('YSQ_SCHEMA_APPROVAL_SEEKING', 'Busca de aprovação/Reconhecimento',
              2.9),
          _h('YSQ_SCHEMA_UNRELENTING_STANDARDS',
              'Padrões inflexíveis/Crítica exagerada', 3.6),
        ],
      ),
      ...base.questionnaires.skip(1),
    ],
    activeProblems: const [
      MentalMapProblemSummary(
          id: 'p1',
          title: 'Ansiedade no trabalho',
          intensity: 7,
          statusLabel: 'Ativo'),
      MentalMapProblemSummary(
          id: 'p2', title: longGoal, intensity: 5, statusLabel: 'Ativo'),
    ],
    activeGoals: base.activeGoals,
    recentCheckIn: base.recentCheckIn,
    recentMonitors: base.recentMonitors,
    recentTimelineEvents: base.recentTimelineEvents,
    genogram: base.genogram,
    personalityAssessments: [
      PersonalityAssessment(
        id: 'av1',
        patientId: 'pac-1',
        instrument: 'NEO_PI_R',
        createdAt: when,
        updatedAt: when,
        sharedWithPatient: true,
        results: const PersonalityResults(domains: {
          'neuroticism': DomainResult(
            overall: ScoreEntry(score: 61),
            facets: {
              'anxiety': ScoreEntry(score: 70),
              'anger': ScoreEntry(score: 61),
              'depression': ScoreEntry(score: 60),
              'self_consciousness': ScoreEntry(score: 58),
              'impulsiveness': ScoreEntry(score: 38),
              'vulnerability': ScoreEntry(score: 70),
            },
          ),
          'agreeableness': DomainResult(overall: ScoreEntry(score: 50)),
        }),
      ),
    ],
  );
}

Widget treeApp({
  required bool patient,
  MentalMapData? data,
  double scale = 1.0,
  bool reduceMotion = false,
  bool dark = false,
  GoRouter? router,
}) {
  final map = data ?? treeData();
  final page = patient
      ? const PatientMentalMapPage()
      : const StaffPatientMentalMapPage(
          role: ProfileRole.psychologist,
          patientId: 'pac-1',
        );
  final routes = router ??
      GoRouter(
        routes: [GoRoute(path: '/', builder: (_, __) => page)],
        errorBuilder: (_, s) => Scaffold(body: Text('destino ${s.uri}')),
      );
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(
          (ref) => FakeMapAuth(patient ? mapPatientProfile : mapPsiProfile)),
      patientDetailProvider('pac-1').overrideWith(
        (ref) => const Patient(id: 'pac-1', fullName: 'Marina Silveira'),
      ),
      psychoeducationJourneyProvider.overrideWith((ref) async => const [
            PsychoeducationModule(
                id: 'm8', number: 8, stage: 'Compreender', title: 'B8'),
            PsychoeducationModule(
                id: 'm9', number: 9, stage: 'Transformar', title: 'B9'),
          ]),
      if (patient) ...[
        myPatientIdProvider.overrideWith((ref) => 'pac-1'),
        myMentalMapProvider.overrideWith(() => FakeMyMap(map)),
      ] else
        staffMentalMapProvider(_ctx).overrideWith((ref) async => map),
    ],
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.dark : AppTheme.light,
      routerConfig: routes,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      ),
    ),
  );
}

Future<void> settle(WidgetTester t, [int frames = 10]) async {
  for (var i = 0; i < frames; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> pumpTree(
  WidgetTester t, {
  required bool patient,
  MentalMapData? data,
  Size size = const Size(412, 915),
  double scale = 1.0,
  bool reduceMotion = false,
  bool dark = false,
  GoRouter? router,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  t.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(t.view.reset);
  await t.pumpWidget(treeApp(
    patient: patient,
    data: data,
    scale: scale,
    reduceMotion: reduceMotion,
    dark: dark,
    router: router,
  ));
  await settle(t, 22);
}

Finder circle(String title) => find.bySemanticsLabel(RegExp('^$title: '));
Finder node(String id) => find.byKey(ValueKey('tree-node-$id'));
Finder focusOf(String id) => find.byKey(ValueKey('tree-focus-$id'));
Finder up(String id) => find.byKey(ValueKey('tree-up-$id'));

Future<void> openCircle(WidgetTester t, String title) async {
  await t.tap(circle(title));
  await settle(t);
}

Future<void> tapIt(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await settle(t);
}

/// Nenhum nível aberto: a constelação responde e não há foco.
void expectOverview(WidgetTester t) {
  expect(find.byKey(const ValueKey('tree-trail-current')), findsNothing);
  expect(
      find.byWidgetPredicate((w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('tree-focus-')),
      findsNothing);
  expect(circle('Esquemas'), findsOneWidget);
}

const _schema = 'schemas/YSQ_SCHEMA_DEFECTIVENESS_SHAME';

Future<void> _openSchema(WidgetTester t) async {
  await openCircle(t, 'Esquemas');
  await tapIt(t, node(_schema));
}

/// Retângulos das bolinhas (com rótulo) do nível aberto.
Map<String, Rect> _boxes(WidgetTester t) {
  final out = <String, Rect>{};
  final f = find.byWidgetPredicate((w) {
    final k = w.key;
    return k is ValueKey<String> &&
        (k.value.startsWith('tree-node-') ||
            k.value.startsWith('tree-up-') ||
            k.value.startsWith('tree-focus-'));
  });
  for (final e in f.evaluate()) {
    out[(e.widget.key! as ValueKey<String>).value] =
        t.getRect(find.byWidget(e.widget));
  }
  return out;
}

/// Nenhum texto do palco quebra no meio de uma palavra.
void expectNoSplitWords(WidgetTester t, String where) {
  final texts = find.descendant(
      of: find.byType(MentalMapConstellationStage),
      matching: find.byType(RichText));
  var words = 0;
  for (final e in texts.evaluate()) {
    final paragraph = e.renderObject! as RenderParagraph;
    final text = paragraph.text.toPlainText();
    for (final m in RegExp(r'[^\s\u200B/-]{2,}').allMatches(text)) {
      final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: m.start, extentOffset: m.end));
      if (boxes.isEmpty) continue; // cortada pelas reticências
      words++;
      final tops = boxes.map((b) => b.top).toList()..sort();
      expect(tops.last - tops.first, lessThan(4),
          reason: '$where: "${m.group(0)}" quebrada em "$text"');
    }
  }
  expect(words, greaterThan(0), reason: where);
}

void _checkLevel(WidgetTester t, Size size, String where) {
  expect(t.takeException(), isNull, reason: where);
  expectNoSplitWords(t, where);
  final stage = t.getRect(find.byType(MentalMapConstellationStage));
  final trail =
      t.getRect(find.byKey(const ValueKey('tree-trail-current'))).bottom;
  final boxes = _boxes(t);
  expect(boxes.length, greaterThanOrEqualTo(2), reason: where);
  for (final a in boxes.entries) {
    final r = a.value;
    expect(r.left, greaterThanOrEqualTo(-.5), reason: '$where ${a.key} $r');
    expect(r.right, lessThanOrEqualTo(size.width + .5),
        reason: '$where ${a.key} $r');
    expect(r.top, greaterThanOrEqualTo(trail - .5),
        reason: '$where ${a.key} sob a trilha $r');
    expect(r.bottom, lessThanOrEqualTo(stage.bottom - 24 + .5),
        reason: '$where ${a.key} sob a barra de gestos $r');
    if (!a.key.startsWith('tree-focus-')) {
      expect(r.width, greaterThanOrEqualTo(47.5), reason: '$where ${a.key}');
      expect(r.height, greaterThanOrEqualTo(47.5), reason: '$where ${a.key}');
    }
    for (final b in boxes.entries) {
      if (a.key.compareTo(b.key) >= 0) continue;
      expect(r.deflate(.5).overlaps(b.value.deflate(.5)), isFalse,
          reason: '$where: ${a.key} $r x ${b.key} ${b.value}');
    }
  }
}

/// Abre todos os caminhos da árvore, conferindo cada nível.
Future<int> _walk(WidgetTester t, Size size, MentalMapTreeNode n,
    String where) async {
  _checkLevel(t, size, '$where ${n.id}');
  var levels = 1;
  for (final child in n.children) {
    if (child.isPending) continue;
    await tapIt(t, node(child.id));
    levels += await _walk(t, size, child, where);
    await tapIt(t, find.bySemanticsLabel('Voltar').first);
  }
  return levels;
}

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(
        File('assets/fonts/$f').readAsBytesSync(),
        fontFamily: 'Poppins',
      );
    }
  });

  group('caminho completo', () {
    testWidgets('psicóloga: círculo > esquema ativado > ações, com nota',
        (t) async {
      final h = t.ensureSemantics();
      await pumpTree(t, patient: false);
      await openCircle(t, 'Esquemas');
      expect(focusOf('schemas'), findsOneWidget);
      expect(node(_schema), findsOneWidget);
      // o nível anterior sai da semântica
      expect(find.semantics.byLabel(RegExp('^Modos: ')), findsNothing);
      expect(find.semantics.byLabel('Aproximar'), findsNothing);
      expect(find.text('4,8 de 6 · Muito elevado'), findsOneWidget);
      await tapIt(t, node(_schema));
      expect(
          find.bySemanticsLabel(
              'Defectividade/Vergonha, 4,8 de 6 · Muito elevado'),
          findsOneWidget);
      for (final label in [
        'Ver card',
        'Ver resultado',
        'Abrir dashboard clínico'
      ]) {
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      }
      expect(find.text('Origem dos dados'), findsNothing,
          reason: 'sem a folha antiga');
      h.dispose();
    });

    testWidgets('paciente: mesmo caminho, sem nota, nível ou ação de equipe',
        (t) async {
      final h = t.ensureSemantics();
      await pumpTree(t, patient: true);
      await _openSchema(t);
      expect(find.bySemanticsLabel('Defectividade/Vergonha'), findsWidgets);
      expect(find.bySemanticsLabel('Ver card'), findsOneWidget);
      expect(
          find.bySemanticsLabel('Resultados dos questionários'), findsOneWidget);
      expect(find.bySemanticsLabel('Ver resultado'), findsNothing);
      expect(find.bySemanticsLabel('Abrir dashboard clínico'), findsNothing);
      expect(find.textContaining('de 6'), findsNothing);
      expect(find.textContaining('elevado'), findsNothing);
      h.dispose();
    });

    for (final patient in [false, true]) {
      final quem = patient ? 'paciente' : 'psicóloga';
      testWidgets('$quem: "Ver card" abre a biblioteca no card', (t) async {
        await pumpTree(t, patient: patient);
        await _openSchema(t);
        await tapIt(t, node('$_schema#0'));
        final base = patient ? '/patient' : '/psychologist';
        expect(find.textContaining('destino $base/psychoeducation/m8?card='),
            findsOneWidget);
      });
    }

    testWidgets('toda ação das duas árvores tem destino do próprio papel',
        (t) async {
      for (final role in [ProfileRole.psychologist, ProfileRole.patient]) {
        final seen = <MentalMapTreeActionType>{};
        void visit(MentalMapTreeNode n) {
          for (final a in n.actions) {
            seen.add(a.type);
            if (a.type == MentalMapTreeActionType.schemaCard ||
                a.type == MentalMapTreeActionType.transformLibrary) {
              continue;
            }
            final path = MentalMapNavigationTargets.treeAction(
                role: role, patientId: 'pac-1', action: a);
            expect(path, isNotNull, reason: '${role.name} ${a.type.name}');
            expect(
                path,
                startsWith(role == ProfileRole.patient
                    ? '/patient/'
                    : '/psychologist/'),
                reason: '${role.name} ${a.type.name}');
          }
          n.children.forEach(visit);
        }

        visit(buildMentalMapTree(treeData(), role: role));
        expect(seen, isNotEmpty);
      }
      // ação de equipe pedida pela paciente: sem destino
      for (final type in [
        MentalMapTreeActionType.questionnaireResult,
        MentalMapTreeActionType.clinicalDashboard,
        MentalMapTreeActionType.personalityGuide,
        MentalMapTreeActionType.personalityAssessments,
      ]) {
        expect(
            MentalMapNavigationTargets.treeAction(
              role: ProfileRole.patient,
              patientId: 'pac-1',
              action: MentalMapTreeAction(type,
                  responseId: 'r', domainIndex: 0, facetIndex: 0),
            ),
            isNull,
            reason: type.name);
      }
    });
  });

  group('voltar', () {
    testWidgets('pelo cabeçalho, um nível por vez', (t) async {
      final h = t.ensureSemantics();
      await pumpTree(t, patient: false);
      await _openSchema(t);
      await tapIt(t, find.bySemanticsLabel('Voltar'));
      expect(focusOf('schemas'), findsOneWidget);
      await tapIt(t, find.bySemanticsLabel('Voltar'));
      expectOverview(t);
      h.dispose();
    });

    testWidgets('pelo pai e pelo centro', (t) async {
      final h = t.ensureSemantics();
      await pumpTree(t, patient: false);
      await _openSchema(t);
      await tapIt(t, up('schemas'));
      expect(focusOf('schemas'), findsOneWidget);
      expect(find.bySemanticsLabel('Voltar ao centro do mapa'), findsOneWidget);
      await tapIt(t, up('root'));
      expectOverview(t);
      h.dispose();
    });

    testWidgets('pela trilha: nível anterior e círculo de origem', (t) async {
      await pumpTree(t, patient: false);
      // círculo > domínio > faceta: três níveis, a trilha mostra o "anterior"
      await openCircle(t, 'Personalidade');
      await tapIt(t, node('personality/neuroticism'));
      await tapIt(t, node('personality/neuroticism/anger'));
      await tapIt(t, find.byKey(const ValueKey('tree-trail-previous')));
      expect(focusOf('personality/neuroticism'), findsOneWidget);
      await tapIt(t, node('personality/neuroticism/anger'));
      await tapIt(t, find.byKey(const ValueKey('tree-trail-root')));
      expect(focusOf('personality'), findsOneWidget);
    });

    testWidgets('botão voltar do sistema fecha um nível antes de sair',
        (t) async {
      final router = GoRouter(
        routes: [
          GoRoute(
              path: '/', builder: (_, __) => const Scaffold(body: Text('ficha'))),
          GoRoute(
            path: '/mapa',
            builder: (_, __) => const StaffPatientMentalMapPage(
                role: ProfileRole.psychologist, patientId: 'pac-1'),
          ),
        ],
      );
      await pumpTree(t, patient: false, router: router);
      router.push('/mapa');
      await settle(t, 22);
      await openCircle(t, 'Esquemas');
      await tapIt(t, node(_schema));
      await t.binding.handlePopRoute();
      await settle(t);
      expect(focusOf('schemas'), findsOneWidget);
      await t.binding.handlePopRoute();
      await settle(t);
      expectOverview(t);
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.text('ficha'), findsOneWidget);
    });
  });

  testWidgets('Pendente: sem ação, anunciado como desativado', (t) async {
    final h = t.ensureSemantics();
    await pumpTree(t, patient: false, data: emptyMapData());
    final n = t.getSemantics(circle('Apego'));
    expect(n.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    await t.tap(circle('Apego'));
    await settle(t);
    expectOverview(t);
    expect(t.takeException(), isNull);
    h.dispose();
  });

  testWidgets('leitor de tela: abre o círculo, entra no ramo e volta',
      (t) async {
    final h = t.ensureSemantics();
    await pumpTree(t, patient: false);
    Future<void> act(Finder f) async {
      final id = t.getSemantics(f).id;
      t.semantics.performAction(
          find.semantics.byPredicate((n) => n.id == id), SemanticsAction.tap);
      await settle(t);
    }

    await act(circle('Esquemas'));
    expect(focusOf('schemas'), findsOneWidget);
    await act(find.bySemanticsLabel(
        'Defectividade/Vergonha, 4,8 de 6 · Muito elevado'));
    expect(focusOf(_schema), findsOneWidget);
    await act(find.bySemanticsLabel('Voltar para Esquemas').first);
    expect(focusOf('schemas'), findsOneWidget);
    h.dispose();
  });

  testWidgets('texto livre longo: 3 linhas na tela, nome inteiro para o leitor',
      (t) async {
    final h = t.ensureSemantics();
    await pumpTree(t, patient: false, size: const Size(360, 800), scale: 1.3);
    await openCircle(t, 'Demandas');
    expect(find.bySemanticsLabel(RegExp('^${RegExp.escape(longGoal)}')),
        findsOneWidget);
    final text = t.widget<Text>(find.textContaining('Conversar com meu irmão'));
    expect(text.maxLines, 3);
    expect(text.overflow, TextOverflow.ellipsis);
    expect(t.takeException(), isNull);
    h.dispose();
  });

  group('movimento', () {
    testWidgets('troca animada: o nível anterior some depois', (t) async {
      await pumpTree(t, patient: false);
      await openCircle(t, 'Esquemas');
      await t.tap(node(_schema));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('tree-ghost')), findsOneWidget);
      await settle(t);
      expect(find.byKey(const ValueKey('tree-ghost')), findsNothing);
    });

    testWidgets('reduzir movimento: troca direta, nada em curso', (t) async {
      await pumpTree(t, patient: false, reduceMotion: true);
      await t.tap(find.byWidgetPredicate((w) =>
          w is Semantics && (w.properties.label ?? '').startsWith('Esquemas:')));
      await t.pump();
      await t.pump();
      expect(find.byKey(const ValueKey('tree-ghost')), findsNothing);
      final at = t.getRect(node(_schema));
      await t.pumpAndSettle(const Duration(milliseconds: 100));
      expect(t.getRect(node(_schema)), at);
      expect(t.hasRunningAnimations, isFalse);
    });
  });

  group('disposição: todos os caminhos sem sobreposição nem estouro', () {
    for (final size in const [Size(360, 800), Size(412, 915), Size(1280, 800)]) {
      for (final scale in [1.0, 1.3]) {
        for (final patient in [false, true]) {
          testWidgets(
              '${size.width.toInt()}x${size.height.toInt()} texto $scale '
              '${patient ? 'paciente' : 'psicóloga'}', (t) async {
            final h = t.ensureSemantics();
            await pumpTree(t,
                patient: patient,
                size: size,
                scale: scale,
                reduceMotion: true,
                dark: patient && scale > 1);
            final tree = buildMentalMapTree(treeData(),
                role: patient ? ProfileRole.patient : ProfileRole.psychologist);
            var levels = 0;
            for (final c in tree.children) {
              if (c.isPending) continue;
              await openCircle(t, RegExp.escape(c.label));
              levels += await _walk(t, size, c,
                  '${size.width.toInt()} $scale ${patient ? 'pac' : 'psi'}');
              await tapIt(t, find.bySemanticsLabel('Voltar').first);
              expectOverview(t);
            }
            expect(levels, greaterThan(12));
            h.dispose();
          });
        }
      }
    }
  });
}
