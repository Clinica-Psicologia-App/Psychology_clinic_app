// Esquemas E2 — liberação em uma tela, duas liberações. Dados FICTÍCIOS.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/clinical_case_summary.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/clinical_dashboard_callouts.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/clinical_dashboard_data.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/clinical_dashboard_history_entry.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/clinical_dashboard_score_row.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/clinical_instrument_dashboard.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/consolidated_schema_row.dart';
import 'package:terapia_esquema/features/clinical_dashboard/providers/clinical_dashboard_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/questionnaires/data/questionnaires_repository.dart';
import 'package:terapia_esquema/features/questionnaires/domain/questionnaire.dart';
import 'package:terapia_esquema/features/questionnaires/domain/questionnaire_patient_status.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/schemas_release_page.dart';
import 'package:terapia_esquema/features/patients/presentation/releases/releases_sheets.dart';
import 'package:terapia_esquema/features/questionnaires/providers/questionnaires_providers.dart';
import 'package:terapia_esquema/features/results/domain/ysq_taxonomy.dart';

import 'psychologist_desktop_fixtures.dart';

const _id = 'p3';

const _qs = [
  Questionnaire(
      id: 'q1',
      code: 'YSQ_S3',
      name: 'YSQ-S3 · Questionário de Esquemas de Young',
      description: 'Inventário de esquemas iniciais desadaptativos.',
      isActive: true,
      clinicalStatus: QuestionnaireClinicalStatus.approved),
  Questionnaire(
      id: 'q2',
      code: 'YAMI',
      name: 'YAMI · Inventário de Modos de Esquema',
      description: 'Modos de esquema de Young.',
      isActive: true,
      clinicalStatus: QuestionnaireClinicalStatus.approved),
  Questionnaire(
      id: 'q3',
      code: 'YPI',
      name: 'YPI · Inventário Parental de Young',
      isActive: true,
      clinicalStatus: QuestionnaireClinicalStatus.approved),
  Questionnaire(
      id: 'q4',
      code: 'YRAI',
      name: 'YRAI · Inventário de Atitudes de Rejeição',
      isActive: true,
      clinicalStatus: QuestionnaireClinicalStatus.validation),
];

final calls = <String>[];
Completer<void>? hold;

class _Repo implements QuestionnairesRepository {
  @override
  Future<void> assignQuestionnaire({
    required String patientId,
    required String questionnaireId,
    String? message,
  }) async {
    calls.add('assign $questionnaireId');
    await hold?.future;
  }

  @override
  Future<void> cancelPatientAssignment({
    required String patientId,
    required String questionnaireId,
  }) async =>
      calls.add('cancel $questionnaireId');

  @override
  Future<List<Questionnaire>> listVisibleQuestionnaires({
    required ProfileRole role,
    required String patientId,
  }) async =>
      role == ProfileRole.patient ? _qs.take(2).toList() : _qs;

  @override
  Future<String> getPatientIdForCurrentProfile() async => _id;

  @override
  Future<Set<String>> listActiveAssignmentQuestionnaireIds(
          String patientId) async =>
      {'q1', 'q3'};

  @override
  Future<Map<String, QuestionnairePatientStatus>> getPatientResponseStatuses(
          String patientId) async =>
      {
        'q1': QuestionnairePatientStatus.completed,
        'q2': QuestionnairePatientStatus.draft,
      };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

bool _empty = false;

ClinicalDashboardData _data() {
  if (_empty) {
    return const ClinicalDashboardData(
        patientName: 'Marina Exemplo',
        caseSummary: ClinicalCaseSummary.empty,
        callouts: [],
        history: []);
  }
  const rows = <ConsolidatedSchemaRow>[];
  final consolidated = <ConsolidatedSchemaRow>[
    for (final (i, s) in kYsqSchemas.indexed)
      ConsolidatedSchemaRow(
        name: s.name,
        code: s.code,
        score: [
          4.6,
          2.1,
          3.8,
          4.2,
          1.9,
          2.4,
          5.0,
          3.1,
          2.2,
          1.7,
          4.4,
          2.0,
          3.3,
          4.1,
          2.6,
          1.8,
          3.0,
          2.9
        ][i],
        responseId: 'r1',
        isAutoActivated: [4.6, 4.2, 5.0, 4.4, 4.1][0] > 0 &&
            const [0, 3, 6, 10, 13].contains(i),
        isPsiActivated: i == 2,
        instrumentName: 'YSQ-S3',
        instrumentCode: 'YSQ_S3',
        scaleMax: 6,
        domainCode: s.domainCode,
        domainOrder:
            kYsqDomains.firstWhere((d) => d.code == s.domainCode).order,
        schemaOrder: s.order,
        unmetNeed: s.unmetNeed,
      ),
  ];
  final top = [
    for (final r in consolidated.where((r) => r.isActivated).take(5))
      ClinicalDashboardScoreRow(name: r.name, code: r.code, score: r.score),
  ];
  return ClinicalDashboardData(
    patientName: 'Marina Exemplo',
    caseSummary: ClinicalCaseSummary(
      patientName: 'Marina Exemplo',
      structuredResultCount: 2,
      latestQuestionnaireAt: DateTime(2026, 11, 28),
      openProblemsCount: 2,
      activeGoalsCount: 3,
      relevantEventsCount: 4,
      topSchemas: top,
      topModes: const [],
      topAttachment: const [],
      topCoping: const [],
      highlightedProblems: const [],
      highlightedGoals: const [],
      relevantEvents: const [],
    ),
    callouts: const [
      ClinicalDashboardCallout(
          kind: ClinicalDashboardCalloutKind.missingYami,
          message: 'Nenhuma aplicação YAMI concluída.'),
    ],
    ysq: ClinicalInstrumentDashboard(
      responseId: 'r1',
      questionnaireCode: 'YSQ_S3',
      questionnaireName: 'YSQ-S3',
      completedAt: DateTime(2026, 11, 28),
      topScores: top,
      allScores: [
        for (final r in consolidated)
          ClinicalDashboardScoreRow(name: r.name, code: r.code, score: r.score)
      ],
      scaleMax: 6,
    ),
    history: [
      ClinicalDashboardHistoryEntry(
          responseId: 'r1',
          questionnaireCode: 'YSQ_S3',
          questionnaireName: 'YSQ-S3',
          completedAt: DateTime(2026, 11, 28),
          hasResults: true),
      ClinicalDashboardHistoryEntry(
          responseId: 'r0',
          questionnaireCode: 'YSQ_S3',
          questionnaireName: 'YSQ-S3',
          completedAt: DateTime(2026, 9, 3),
          hasResults: true),
    ],
    consolidatedSchemas: rows.isEmpty ? consolidated : rows,
  );
}

Finder _t(String s) => find.text(s);

Future<void> _pump(WidgetTester t,
    {Size size = const Size(412, 1800),
    double scale = 1.0,
    bool resultsReleased = false}) async {
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_esquemas_entrada': true,
    'coach_seen_tour_home_psicologo': true,
  });
  calls.clear();
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  addTearDown(() async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  final router = GoRouter(
    initialLocation: '/x/$_id',
    routes: [
      GoRoute(
          path: '/x/:patientId',
          builder: (_, __) => const SchemasReleasePage(
              role: ProfileRole.psychologist, patientId: _id)),
    ],
  );
  await t.pumpWidget(psiApp(router, completion: psiCompletion, overrides: [
    questionnairesRepositoryProvider.overrideWithValue(_Repo()),
    staffClinicalDashboardProvider.overrideWith((ref, ctx) async => _data()),
    patientDetailProvider.overrideWith((ref, id) async => Patient(
        id: _id,
        fullName: 'Marina Exemplo',
        isActive: true,
        resultsReleasedAt: resultsReleased ? DateTime(2026, 12, 1) : null)),
  ]));
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });
  setUp(() => _empty = false);

  testWidgets('duas liberações, com a explicação e a contagem', (t) async {
    await _pump(t);
    expect(_t('Liberar para a paciente'), findsOneWidget);
    expect(
        find.textContaining('São duas liberações diferentes'), findsOneWidget);
    expect(_t('Liberar para responder'), findsOneWidget);
    expect(_t('Liberar resultado para a paciente'), findsOneWidget);
    expect(_t('2 de 4'), findsOneWidget);
    // Um interruptor por questionário e UM só para o resultado.
    expect(find.byType(Switch), findsNWidgets(5));
    expect(find.byKey(const Key('release_result')), findsOneWidget);
    expect(find.textContaining('Prefere responder junto'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('estado de cada questionário', (t) async {
    await _pump(t);
    for (final s in [
      'Concluído',
      'Em andamento',
      'Enviado, aguardando a paciente',
      'Ainda não enviado',
    ]) {
      expect(_t(s), findsOneWidget, reason: s);
    }
    expect(tester(t, 'release_q_YSQ_S3').value, isTrue);
    expect(tester(t, 'release_q_YAMI').value, isFalse);
  });

  testWidgets('enviar pede confirmação e usa a atribuição de sempre',
      (t) async {
    await _pump(t);
    await _tap(
        t,
        find.descendant(
            of: find.byKey(const Key('release_q_YRAI')),
            matching: find.byType(Switch)));
    expect(find.textContaining('Liberar “'), findsOneWidget);
    expect(calls, isEmpty);
    await _tap(t, _t('Confirmar liberação'));
    expect(calls, ['assign q4']);
    expect(t.takeException(), isNull);
  });

  testWidgets('toque repetido durante a gravação não abre outra confirmação',
      (t) async {
    await _pump(t);
    hold = Completer<void>();
    addTearDown(() => hold = null);
    final sw = find.descendant(
        of: find.byKey(const Key('release_q_YRAI')),
        matching: find.byType(Switch));
    await _tap(t, sw);
    await _tap(t, _t('Confirmar liberação'));
    // Gravando: indicador na linha e interruptor desligado para toque.
    expect(calls, ['assign q4']);
    expect(find.byKey(const Key('release_busy')), findsOneWidget);
    expect(t.widget<Switch>(sw).onChanged, isNull);
    await t.tap(sw, warnIfMissed: false);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('Liberar “'), findsNothing);
    expect(calls, ['assign q4']);
    // Os outros questionários seguem livres.
    expect(
        t
            .widget<Switch>(find.descendant(
                of: find.byKey(const Key('release_q_YAMI')),
                matching: find.byType(Switch)))
            .onChanged,
        isNotNull);
    // Terminou a gravação: a linha volta a responder.
    hold!.complete();
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('release_busy')), findsNothing);
    expect(t.widget<Switch>(sw).onChanged, isNotNull);
    expect(calls, ['assign q4']);
  });

  testWidgets('a chave do resultado também fica travada enquanto confirma',
      (t) async {
    await _pump(t);
    final sw = find.descendant(
        of: find.byKey(const Key('release_result')),
        matching: find.byType(Switch));
    await _tap(t, sw);
    // Folha de confirmação aberta: a linha já está ocupada.
    expect(find.byKey(const Key('release_busy')), findsOneWidget);
    expect(t.widget<Switch>(sw).onChanged, isNull);
  });

  testWidgets('cancelar o envio pede confirmação e revoga', (t) async {
    await _pump(t);
    await _tap(
        t,
        find.descendant(
            of: find.byKey(const Key('release_q_YPI')),
            matching: find.byType(Switch)));
    expect(_t('Revogar liberação?'), findsOneWidget);
    expect(calls, isEmpty);
    await _tap(t, _t('Revogar liberação'));
    expect(calls, ['cancel q3']);
  });

  testWidgets('resultado: UMA chave por paciente, com confirmação', (t) async {
    await _pump(t);
    await _tap(
        t,
        find.descendant(
            of: find.byKey(const Key('release_result')),
            matching: find.byType(Switch)));
    // A folha de confirmação dos resultados abre; nada é gravado antes.
    expect(find.textContaining('Confirmar liberação'), findsOneWidget);
    expect(calls, isEmpty);
  });

  testWidgets('selo muda com a liberação do resultado', (t) async {
    await _pump(t);
    expect(_t('Só você vê'), findsOneWidget);
    expect(_t('Só você vê o resultado.'), findsOneWidget);
    expect(_t('Resultado pronto, aguardando liberação'), findsOneWidget);
    await _pump(t, resultsReleased: true);
    expect(_t('A paciente vê'), findsOneWidget);
    expect(_t('A paciente vê o resultado no app dela.'), findsOneWidget);
    expect(_t('Liberado'), findsOneWidget);
    expect(_t('Você pode bloquear de novo quando quiser.'), findsOneWidget);
  });

  testWidgets('"Ver como a paciente vê" abre a prévia de sempre', (t) async {
    await _pump(t);
    await _tap(t, find.byKey(const Key('release_preview')));
    expect(find.byType(ReleasePreviewSheet), findsOneWidget);
  });

  testWidgets('360 com texto 1,3 e web 1280 sem estouro', (t) async {
    await _pump(t, size: const Size(360, 2600), scale: 1.3);
    expect(t.takeException(), isNull);
    await _pump(t, size: const Size(1280, 1000));
    expect(t.takeException(), isNull);
    final l = t.getTopLeft(_t('Liberar para responder')).dx;
    final r = t.getTopLeft(_t('Liberar resultado para a paciente')).dx;
    expect(r, greaterThan(l + 300));
  });
}

Switch tester(WidgetTester t, String key) => t.widget<Switch>(
    find.descendant(of: find.byKey(Key(key)), matching: find.byType(Switch)));
