// Check-in V2 — C1 (psicóloga): evolução, lista e dia. Dados fictícios.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/patient_check_ins/domain/check_in_evolution.dart';
import 'package:terapia_esquema/features/patient_check_ins/domain/check_in_mode.dart';
import 'package:terapia_esquema/features/patient_check_ins/domain/patient_check_in.dart';
import 'package:terapia_esquema/features/patient_check_ins/presentation/patient_check_in_detail_page.dart';
import 'package:terapia_esquema/features/patient_check_ins/presentation/patient_check_ins_page.dart';
import 'package:terapia_esquema/features/patient_check_ins/presentation/widgets/check_in_day_content.dart';
import 'package:terapia_esquema/features/patient_check_ins/presentation/widgets/check_in_diary_widgets.dart';
import 'package:terapia_esquema/features/patient_check_ins/presentation/widgets/check_in_evolution_widgets.dart';
import 'package:terapia_esquema/features/patient_check_ins/providers/patient_check_ins_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

const _pid = 'pat';
const _list = '/psychologist/patients/$_pid/check-ins';

const _mode = CheckInMode(
    family: 'f',
    clinicalName: 'Criança Vulnerável',
    patientLabel: 'A criança que sente medo',
    nickname: 'A pequena');

PatientCheckIn _ci(String id, int back,
    {int mood = 5, int anxiety = 5, String? notes, bool rich = false}) {
  final n = DateTime.now();
  final at = DateTime(n.year, n.month, n.day - back, 9, 30);
  return PatientCheckIn(
    id: id,
    clinicId: 'c',
    patientId: _pid,
    moodScore: mood,
    anxietyScore: anxiety,
    energyScore: 5,
    sleepScore: 5,
    stressScore: 5,
    moodEmotions: rich ? const ['Calma', 'Esperança'] : const [],
    selectedModes: rich ? const [_mode] : const [],
    notes: notes,
    checkedInAt: at,
    createdAt: at,
    updatedAt: at,
  );
}

// hoje, ontem, há 3 dias (1 dia sem check-in no meio), há 10 e há 40 dias.
final _items = [
  _ci('a', 0, mood: 8, anxiety: 2, rich: true, notes: 'Dia leve (fictício).'),
  _ci('b', 1, mood: 4, anxiety: 8),
  _ci('c', 3, mood: 6, anxiety: 5),
  _ci('d', 10, mood: 5, anxiety: 5),
  _ci('e', 40, mood: 3, anxiety: 9),
];

Future<void> _settle(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

Future<void> _pump(
  WidgetTester t, {
  String location = _list,
  Size size = const Size(412, 860),
  double scale = 1,
  bool dark = false,
  bool reduce = false,
  List<PatientCheckIn>? items,
}) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  if (reduce) {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  final data = items ?? _items;
  final router = GoRouter(initialLocation: location, routes: [
    GoRoute(
      path: _list,
      builder: (_, __) => const StaffPatientCheckInsPage(
          role: ProfileRole.psychologist, patientId: _pid),
      routes: [
        GoRoute(
          path: ':id',
          builder: (_, s) => PatientCheckInDetailPage(
            role: ProfileRole.psychologist,
            patientId: _pid,
            checkInId: s.pathParameters['id']!,
          ),
        ),
      ],
    ),
  ]);
  addTearDown(router.dispose);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffPatientCheckInsProvider.overrideWith((ref, ctx) async => data),
      patientCheckInDetailProvider.overrideWith(
          (ref, id) async => data.where((c) => c.id == id).firstOrNull),
      patientDetailProvider(_pid).overrideWith((ref) async =>
          const Patient(id: _pid, fullName: 'Marina Exemplo')),
      patientsDataCompletionProvider.overrideWith((ref) async => const {}),
    ],
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.dark : AppTheme.light,
      routerConfig: router,
    ),
  ));
  await _settle(t);
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await _settle(t, 2);
  await t.tap(f.first);
  await _settle(t);
}

final _charts = find.byType(EvolutionChartCard);
final _painters = find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is EvolutionChartPainter);

Future<void> _markLast(WidgetTester t) async {
  final box = t.getRect(_painters.first);
  await t.tapAt(Offset(box.right - 6, box.center.dy));
  await _settle(t, 3);
}

void main() {
  setUpAll(() async {
    for (final f in ['Regular', 'Bold']) {
      await ui.loadFontFromList(
          File('assets/fonts/Poppins-$f.ttf').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  group('Evolução', () {
    testWidgets('abre em Evolução, 30 dias, com 5 gráficos e o resumo',
        (t) async {
      await _pump(t, size: const Size(412, 2600));
      expect(find.text('Evolução'), findsOneWidget);
      expect(_charts, findsNWidgets(5));
      for (final s in ['Humor', 'Ansiedade', 'Energia', 'Sono', 'Estresse']) {
        expect(find.text(s), findsWidgets);
      }
      // hoje, ontem, há 3 e há 10 dias: 4 check-ins; 26 dias sem check-in.
      expect(find.textContaining('4'), findsWidgets);
      expect(find.text('dia sem check-in'), findsOneWidget);
      expect(find.text('média do período'), findsOneWidget);
      expect(find.text('diferença para os 30 dias anteriores'),
          findsOneWidget);
      expect(find.text('Emoções mais frequentes'), findsOneWidget);
      expect(find.text('Modos mais frequentes'), findsOneWidget);
      expect(find.text('A pequena'), findsNothing);
      expect(find.text('"A pequena"'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('7 dias e Tudo trocam a janela e a legenda', (t) async {
      await _pump(t, size: const Size(412, 2600));
      await _tap(t, find.text('7 dias'));
      expect(find.text('diferença para os 7 dias anteriores'), findsOneWidget);
      await _tap(t, find.text('Tudo'));
      expect(find.textContaining('diferença para os'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('toque num dia marca nos 5 gráficos e abre o cartão do dia',
        (t) async {
      await _pump(t, size: const Size(412, 2600));
      expect(find.text('Abrir o dia'), findsNothing);
      await _markLast(t);
      expect(find.text('Abrir o dia'), findsOneWidget);
      final painters = _painters.evaluate().map((e) =>
          ((e.widget as CustomPaint).painter as EvolutionChartPainter).selected);
      expect(painters.toSet().length, 1);
      expect(painters.first, isNotNull);

      await _tap(t, find.text('Abrir o dia'));
      expect(find.text('Resumo do dia'), findsOneWidget);
    });

    testWidgets('dia sem check-in não é marcável; sem dados não quebra',
        (t) async {
      await _pump(t, size: const Size(412, 2600), items: [_ci('z', 40)]);
      expect(_charts, findsNWidgets(5));
      expect(find.text('Abrir o dia'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('web 1280: gráficos em colunas e painel do dia pronto',
        (t) async {
      await _pump(t, size: const Size(1280, 900));
      expect(_charts, findsNWidgets(5));
      final a = t.getTopLeft(_charts.at(0));
      final b = t.getTopLeft(_charts.at(1));
      final c = t.getTopLeft(_charts.at(2));
      expect(a.dy, b.dy); // dois gráficos por linha
      expect(c.dy, greaterThan(a.dy));
      expect(find.text('Resumo do dia'), findsOneWidget);
      expect(find.text('Abrir o dia'), findsOneWidget);
      await _markLast(t);
      expect(t.takeException(), isNull);
    });
  });

  group('Lista', () {
    testWidgets('as 5 notas em cada registro e os dias sem check-in',
        (t) async {
      await _pump(t, size: const Size(412, 1800));
      await _tap(t, find.descendant(
          of: find.byType(CheckInSegmented<int>),
          matching: find.text('Check-ins')));
      expect(find.text('Hum'), findsNWidgets(_visibleEntries(t)));
      expect(find.text('1 dia sem check-in'), findsOneWidget);
      expect(find.text('6 dias sem check-in'), findsOneWidget);
      expect(find.text('Diário do paciente'), findsOneWidget);
    });

    testWidgets('toque abre o dia', (t) async {
      await _pump(t, size: const Size(412, 1800));
      await _tap(t, find.descendant(
          of: find.byType(CheckInSegmented<int>),
          matching: find.text('Check-ins')));
      await _tap(t, find.text('Dia leve (fictício).'));
      expect(find.text('Resumo do dia'), findsOneWidget);
    });
  });

  group('Dia', () {
    testWidgets('cabeçalho com o paciente, médias do período e vizinhos',
        (t) async {
      await _pump(t, location: '$_list/b', size: const Size(412, 1800));
      expect(find.text('Marina Exemplo'), findsWidgets);
      expect(find.textContaining('Check-in · '), findsOneWidget);
      expect(find.text('Resumo do dia'), findsOneWidget);
      expect(find.textContaining('média 30 dias:'), findsNWidgets(5));
      // Rótulos por faixa mantidos.
      expect(find.text('Muito forte'), findsOneWidget); // ansiedade 8
      expect(find.text('média do período'), findsOneWidget);
      expect(find.text('Visualização somente leitura para a equipe.'),
          findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('anterior e seguinte navegam entre os dias', (t) async {
      await _pump(t, location: '$_list/b', size: const Size(412, 1800));
      expect(find.byType(CheckInNeighborButton), findsNWidgets(2));
      // b (ontem): anterior = c (há 3 dias), seguinte = a (hoje).
      await _tap(t, find.byType(CheckInNeighborButton).last);
      expect(find.text('Dia leve (fictício).'), findsOneWidget);
      // hoje não tem seguinte: o botão fica desabilitado.
      final next =
          t.widget<OutlinedButton>(find.descendant(
              of: find.byType(CheckInNeighborButton).last,
              matching: find.byType(OutlinedButton)));
      expect(next.onPressed, isNull);
    });
  });

  group('Cor pela escala', () {
    List<Color?> barColors(WidgetTester t, Finder within) => [
          for (final e in find
              .descendant(of: within, matching: find.byType(LinearProgressIndicator))
              .evaluate())
            (e.widget as LinearProgressIndicator).color,
        ];

    testWidgets('detalhe do dia: barras na cor da escala, não do valor',
        (t) async {
      // ontem: humor 4 e ansiedade 8 (antes laranja e vermelho).
      await _pump(t, location: '$_list/b', size: const Size(412, 1800));
      final colors = barColors(t, find.byType(CheckInDayContent));
      expect(colors, [for (final s in CheckInScale.values) scaleColor(s)]);
      // O rótulo por faixa segue, em cor neutra.
      final word = t.widget<Text>(find.text('Muito forte'));
      expect(word.style?.color, isNot(equals(const Color(0xFFDC2626))));
    });

    testWidgets('lista: as 5 notas na cor da escala', (t) async {
      await _pump(t, size: const Size(412, 1800), items: [_ci('z', 1, mood: 3, anxiety: 9)]);
      await _tap(t, find.descendant(
          of: find.byType(CheckInSegmented<int>),
          matching: find.text('Check-ins')));
      final colors = barColors(t, find.byType(CheckInDiaryEntry));
      expect(colors, [for (final s in CheckInScale.values) scaleColor(s)]);
    });
  });

  group('Título do gráfico', () {
    testWidgets('360 × 1,3: nenhum título quebra no meio da palavra',
        (t) async {
      await _pump(t, size: const Size(360, 3200), scale: 1.3);
      RenderParagraph para(CheckInScale s) => t.renderObject<RenderParagraph>(
          find.descendant(of: _charts, matching: find.text(s.label)));
      // "Humor" cabe numa linha; todos os outros têm a mesma altura dela.
      final oneLine = para(CheckInScale.mood).size.height;
      for (final s in CheckInScale.values) {
        expect(para(s).size.height, closeTo(oneLine, 0.5), reason: s.label);
      }
      expect(t.takeException(), isNull);
    });
  });

  group('Sem estouro', () {
    for (final c in {
      '360 × 1,3': (const Size(360, 780), 1.3, false),
      '412 escuro': (const Size(412, 860), 1.0, true),
      'web 1280': (const Size(1280, 800), 1.0, false),
    }.entries) {
      testWidgets('evolução, lista e dia em ${c.key}', (t) async {
        await _pump(t,
            size: c.value.$1, scale: c.value.$2, dark: c.value.$3, reduce: true);
        expect(t.takeException(), isNull);
        await _tap(t, find.descendant(
            of: find.byType(CheckInSegmented<int>),
            matching: find.text('Check-ins')));
        expect(t.takeException(), isNull);
        await _pump(t,
            location: '$_list/a',
            size: c.value.$1,
            scale: c.value.$2,
            dark: c.value.$3,
            reduce: true);
        expect(t.takeException(), isNull);
      });
    }
  });
}

int _visibleEntries(WidgetTester t) => find.text('Hum').evaluate().length;
