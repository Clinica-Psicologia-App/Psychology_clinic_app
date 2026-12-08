// Check-in V2 — C2 (paciente): Meu diário e a revisão antes de registrar.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/patient_check_ins/data/patient_check_ins_repository.dart';
import 'package:terapia_esquema/features/patient_check_ins/domain/patient_check_in.dart';
import 'package:terapia_esquema/features/patient_check_ins/domain/patient_check_in_input.dart';
import 'package:terapia_esquema/features/patient_check_ins/presentation/patient_check_in_form_page.dart';
import 'package:terapia_esquema/features/patient_check_ins/domain/check_in_evolution.dart';
import 'package:terapia_esquema/features/patient_check_ins/presentation/patient_check_ins_page.dart';
import 'package:terapia_esquema/features/patient_check_ins/presentation/widgets/check_in_evolution_widgets.dart';
import 'package:terapia_esquema/features/patient_check_ins/presentation/widgets/check_in_week_widgets.dart';
import 'package:terapia_esquema/features/patient_check_ins/presentation/widgets/mood_face.dart';
import 'package:terapia_esquema/features/patient_check_ins/providers/patient_check_ins_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';

const _pid = 'pat';

/// "Hoje" FIXO dos testes (quarta, 02/12/2026, 12:00): nada depende do dia
/// real da semana.
final _agora = DateTime(2026, 12, 2, 12);

PatientCheckIn _ci(String id, int back,
    {int mood = 5, String? notes, List<String> emotions = const []}) {
  final n = _agora;
  final at = DateTime(n.year, n.month, n.day - back, 9, 30);
  return PatientCheckIn(
    id: id,
    clinicId: 'c',
    patientId: _pid,
    moodScore: mood,
    anxietyScore: 4,
    energyScore: 6,
    sleepScore: 5,
    stressScore: 3,
    moodEmotions: emotions,
    notes: notes,
    checkedInAt: at,
    createdAt: at,
    updatedAt: at,
  );
}

class _MyNotifier extends MyPatientCheckInsNotifier {
  _MyNotifier(this.items);
  final List<PatientCheckIn> items;
  @override
  Future<List<PatientCheckIn>> build() async => items;
  @override
  Future<void> refresh() async {}
}

/// Repositório falso: guarda o que a tela manda salvar.
class _Repo implements PatientCheckInsRepository {
  final created = <PatientCheckInInput>[];

  @override
  Future<PatientCheckIn?> findTodayForCurrentPatient() async => null;

  @override
  Future<({String patientId, String clinicId})> resolvePatientContext(
          {String? patientId}) async =>
      (patientId: _pid, clinicId: 'c');

  @override
  Future<PatientCheckIn> create({
    required String clinicId,
    required String patientId,
    required PatientCheckInInput input,
  }) async {
    created.add(input);
    return _ci('novo', 0);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final _items = [
  _ci('t', 0, mood: 8, notes: 'Dia leve (fictício).', emotions: ['Calma']),
  _ci('y', 1, mood: 4),
  _ci('w', 3, mood: 6),
  _ci('o1', 12, mood: 3, notes: 'Dia pesado (fictício).'),
  _ci('o2', 20, mood: 7),
];

Future<void> _settle(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

late _Repo _repo;
final _pushed = <String>[];

Future<void> _pump(
  WidgetTester t,
  Widget page, {
  Size size = const Size(412, 860),
  double scale = 1,
  bool dark = false,
  List<PatientCheckIn>? items,
}) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  _repo = _Repo();
  _pushed.clear();
  final data = items ?? _items;
  Widget stub(GoRouterState s) {
    _pushed.add(s.uri.toString());
    return Scaffold(body: Text('ROTA ${s.uri}'));
  }

  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => page),
    GoRoute(path: '/patient/check-ins/new', builder: (_, s) => stub(s)),
    GoRoute(path: '/patient/check-ins/:id', builder: (_, s) => stub(s), routes: [
      GoRoute(path: 'edit', builder: (_, s) => stub(s)),
    ]),
  ]);
  addTearDown(router.dispose);
  await t.pumpWidget(ProviderScope(
    overrides: [
      patientCheckInsRepositoryProvider.overrideWithValue(_repo),
      myPatientCheckInsProvider.overrideWith(() => _MyNotifier(data)),
      todayCheckInProvider.overrideWith(
          (ref) async => data
              .where((c) => DateUtils.isSameDay(c.checkedInAt, _agora))
              .firstOrNull),
      checkInClockProvider.overrideWithValue(() => _agora),
      myPatientIdProvider.overrideWith((ref) async => _pid),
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

Future<void> _next(WidgetTester t, int n) async {
  for (var i = 0; i < n; i++) {
    await _tap(t, find.text('Continuar'));
  }
}

const _diary = PatientCheckInsPage();
const _form = PatientCheckInFormPage();

void main() {
  setUpAll(() async {
    for (final f in ['Regular', 'Bold']) {
      await ui.loadFontFromList(
          File('assets/fonts/Poppins-$f.ttf').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  group('Meu diário', () {
    testWidgets('capa, semana em 7 cartões e a página de hoje', (t) async {
      await _pump(t, _diary, size: const Size(412, 2000));
      expect(find.text('MEU DIÁRIO'), findsOneWidget);
      expect(find.text('5 páginas escritas'), findsOneWidget);
      expect(find.text('SEU HUMOR'), findsOneWidget);
      expect(find.text('últimos 14 dias'), findsOneWidget);
      expect(find.text('Esta semana'), findsOneWidget);
      for (final d in ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom']) {
        expect(find.text(d), findsWidgets);
      }
      expect(find.text('Dia leve (fictício).'), findsOneWidget);
      expect(find.text('Editar a página de hoje'), findsOneWidget);
      expect(find.text('Páginas anteriores'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('sem check-in hoje: a página em branco convida a escrever',
        (t) async {
      await _pump(t, _diary,
          size: const Size(412, 2000), items: _items.sublist(1));
      expect(find.text('Editar a página de hoje'), findsNothing);
      expect(find.text('Escrever'), findsWidgets);
      await _tap(t, find.text('Escrever').first);
      expect(_pushed.last, '/patient/check-ins/new');
    });

    testWidgets('editar a página de hoje abre a edição', (t) async {
      await _pump(t, _diary, size: const Size(412, 2000));
      await _tap(t, find.text('Editar a página de hoje'));
      expect(_pushed.last, '/patient/check-ins/t/edit');
    });

    testWidgets('semana anterior e próxima: a seta de avançar fica desabilitada',
        (t) async {
      await _pump(t, _diary, size: const Size(412, 2000));
      final next = find.byTooltip('Próxima semana');
      IconButton nextButton() => t.widget<IconButton>(find.descendant(
          of: find.bySemanticsLabel('Próxima semana'),
          matching: find.byType(IconButton)));
      final handle = t.ensureSemantics();
      expect(nextButton().onPressed, isNull);
      await _tap(t, find.bySemanticsLabel('Semana anterior'));
      expect(find.text('Semana passada'), findsOneWidget);
      expect(nextButton().onPressed, isNotNull);
      await _tap(t, find.bySemanticsLabel('Próxima semana'));
      expect(find.text('Esta semana'), findsOneWidget);
      handle.dispose();
      expect(next, findsNothing);
    });

    testWidgets('toque num dia da semana abre a página daquele dia', (t) async {
      await _pump(t, _diary, size: const Size(412, 2000));
      final yesterday = _agora.subtract(const Duration(days: 1));
      // Se ontem cair em outra semana (hoje é segunda), a lista de anteriores
      // cobre o caso; aqui só interessa quando está na mesma semana.
      if (yesterday.weekday < _agora.weekday) {
        await _tap(t, find.text('${yesterday.day}').first);
        expect(find.text('Editar a página de hoje'), findsNothing);
        expect(find.text('Dia leve (fictício).'), findsNothing);
      }
      expect(t.takeException(), isNull);
    });

    testWidgets('páginas anteriores abrem a página', (t) async {
      await _pump(t, _diary, size: const Size(412, 2400));
      await _tap(t, find.text('Dia pesado (fictício).'));
      expect(_pushed.last, '/patient/check-ins/o1');
    });

    testWidgets('web 1280: capa à esquerda, semana e páginas à direita',
        (t) async {
      await _pump(t, _diary, size: const Size(1280, 1000));
      final cover = t.getTopLeft(find.text('MEU DIÁRIO'));
      final week = t.getTopLeft(find.text('Esta semana'));
      expect(week.dx, greaterThan(cover.dx + 300));
      expect(t.takeException(), isNull);
    });
  });

  group('Cor do humor = cor da escala', () {
    testWidgets('carinhas e nota do humor não seguem a valência', (t) async {
      // humores 8 (verde), 4 (laranja) e 3 (vermelho) na valência antiga.
      await _pump(t, _diary, size: const Size(412, 2600));
      final mood = scaleColor(CheckInScale.mood);
      final faces = find.byType(MoodFace);
      expect(faces, findsWidgets);
      for (final e in faces.evaluate()) {
        final paint = find.descendant(
            of: find.byWidget(e.widget), matching: find.byType(CustomPaint));
        final painter = t.widget<CustomPaint>(paint.first).painter as dynamic;
        expect(painter.color, mood);
      }
      // A nota do cartão da semana também.
      final note = t.widget<Text>(find.descendant(
          of: find.byType(CheckInWeekStrip), matching: find.text('8')));
      expect(note.style?.color, mood);
    });
  });

  group('Formulário: revisão', () {
    testWidgets('8 passos; a revisão mostra tudo e registra com a mesma chamada',
        (t) async {
      await _pump(t, _form);
      expect(find.bySemanticsLabel('Passo 1 de 8'), findsOneWidget);
      await _next(t, 7);
      expect(find.text('Confira antes de registrar'), findsOneWidget);
      expect(find.text('Toque em um item para ajustar.'), findsOneWidget);
      for (final s in ['Humor', 'Ansiedade', 'Energia', 'Sono', 'Estresse', 'Modo', 'Observações']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      expect(find.text('Registrar check-in'), findsOneWidget);
      await _tap(t, find.text('Registrar check-in'));
      expect(_repo.created, hasLength(1));
      final input = _repo.created.single;
      expect([input.moodScore, input.anxietyScore, input.energyScore,
              input.sleepScore, input.stressScore],
          [5, 5, 5, 5, 5]);
    });

    testWidgets('lápis leva ao passo e "Voltar à revisão" retorna com o ajuste',
        (t) async {
      await _pump(t, _form);
      await _next(t, 7);
      await _tap(t, find.byTooltip('Ajustar energia'));
      expect(find.text('Como está sua energia?'), findsOneWidget);
      expect(find.text('Voltar à revisão'), findsOneWidget);
      expect(find.text('Continuar'), findsNothing);
      // Move o controle de energia (a escala é um Slider).
      final slider = find.byType(Slider);
      if (slider.evaluate().isNotEmpty) {
        await t.drag(slider.first, const Offset(120, 0));
        await _settle(t, 2);
      }
      await _tap(t, find.text('Voltar à revisão'));
      expect(find.text('Confira antes de registrar'), findsOneWidget);
      expect(find.text('Registrar check-in'), findsOneWidget);
    });

    testWidgets('Voltar durante o ajuste também volta à revisão', (t) async {
      await _pump(t, _form);
      await _next(t, 7);
      await _tap(t, find.byTooltip('Ajustar observações'));
      expect(find.text('Quer contar algo do seu dia?'), findsOneWidget);
      await _tap(t, find.text('Voltar'));
      expect(find.text('Confira antes de registrar'), findsOneWidget);
    });

    testWidgets('observação escrita aparece na revisão', (t) async {
      await _pump(t, _form);
      await _next(t, 6);
      await t.enterText(find.byType(TextField).first, 'Minha anotação fictícia');
      await _tap(t, find.text('Continuar'));
      expect(find.text('Minha anotação fictícia'), findsOneWidget);
      await _tap(t, find.text('Registrar check-in'));
      expect(_repo.created.single.notes, 'Minha anotação fictícia');
    });
  });

  group('Sem estouro', () {
    for (final c in {
      '360 × 1,3': (const Size(360, 780), 1.3, false),
      '360 normal': (const Size(360, 780), 1.0, false),
      '412 escuro': (const Size(412, 860), 1.0, true),
      'web 1280': (const Size(1280, 800), 1.0, false),
    }.entries) {
      testWidgets('diário e formulário em ${c.key}', (t) async {
        await _pump(t, _diary,
            size: c.value.$1, scale: c.value.$2, dark: c.value.$3);
        expect(t.takeException(), isNull);
        await _pump(t, _form,
            size: c.value.$1, scale: c.value.$2, dark: c.value.$3);
        expect(t.takeException(), isNull); // passo do humor (era 22 px)
        for (var i = 0; i < 7; i++) {
          await _tap(t, find.text('Continuar'));
          expect(t.takeException(), isNull, reason: 'passo ${i + 2}');
        }
        expect(find.text('Confira antes de registrar'), findsOneWidget);
      });
    }
  });
}
