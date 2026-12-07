// Esquemas E3 — a paciente: lista Para responder / Já respondidos e resultado.
// Dados FICTÍCIOS.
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
import 'package:terapia_esquema/features/results/domain/patient_response_summary.dart';
import 'package:terapia_esquema/features/results/presentation/patient_results_page.dart';
import 'package:terapia_esquema/features/results/providers/results_providers.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/questionnaires_page.dart';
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
      role == ProfileRole.patient ? _qs.take(3).toList() : _qs;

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

class _MyDash extends MyClinicalDashboardNotifier {
  @override
  Future<ClinicalDashboardData> build() async => _data();
  @override
  Future<void> refresh() async {}
}

class _Results extends PatientResultsListNotifier {
  @override
  Future<List<PatientResponseSummary>> build(PatientResultsContext arg) async =>
      const [];
}

Finder _t(String s) => find.text(s);

Future<void> _pump(WidgetTester t, Widget page,
    {Size size = const Size(412, 2200),
    double scale = 1.0,
    bool resultsReleased = false}) async {
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_home_paciente': true,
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
    initialLocation: '/x',
    routes: [GoRoute(path: '/x', builder: (_, __) => page)],
  );
  await t.pumpWidget(psiApp(router, completion: psiCompletion, overrides: [
    questionnairesRepositoryProvider.overrideWithValue(_Repo()),
    myClinicalDashboardProvider.overrideWith(_MyDash.new),
    patientResultsListProvider.overrideWith(_Results.new),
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

const _list = QuestionnairesPage(role: ProfileRole.patient);
const _res = PatientResultsPage(role: ProfileRole.patient, patientId: _id);

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });
  setUp(() => _empty = false);

  group('lista', () {
    testWidgets('Para responder e Já respondidos, com o verbo de cada um',
        (t) async {
      await _pump(t, _list);
      expect(_t('Para responder'), findsOneWidget);
      expect(_t('Sem pressa: você pode parar e continuar depois.'),
          findsOneWidget);
      expect(_t('Já respondidos'), findsOneWidget);
      // YAMI em andamento; YPI ainda não começado; YSQ-S3 concluído.
      expect(_t('Continuar de onde parei'), findsOneWidget);
      expect(_t('Começar'), findsOneWidget);
      expect(_t('Em andamento'), findsOneWidget);
      expect(_t('Concluído'), findsOneWidget);
      // Ordem: o que falta responder vem antes do que já foi.
      expect(t.getTopLeft(_t('Para responder')).dy,
          lessThan(t.getTopLeft(_t('Já respondidos')).dy));
      // Nada de jargão da equipe.
      expect(find.textContaining('Homologado'), findsNothing);
      expect(find.textContaining('YSQ_S3'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('o resultado só aparece quando a psicóloga libera', (t) async {
      await _pump(t, _list);
      expect(_t('Seu resultado está disponível'), findsNothing);
      expect(find.byKey(const Key('patient_open_result')), findsNothing);
      await _pump(t, _list, resultsReleased: true);
      expect(_t('Seu resultado está disponível'), findsOneWidget);
      expect(
          _t('Sua psicóloga liberou o resultado dos questionários para você ver.'),
          findsOneWidget);
      expect(_t('Ver meu resultado'), findsOneWidget);
    });

    testWidgets('quem ainda não começou vê "Começar"', (t) async {
      await _pump(t, _list);
      expect(find.byKey(const Key('patient_start_YPI')), findsOneWidget);
    });

    testWidgets('alvos de toque de 48 px', (t) async {
      await _pump(t, _list);
      for (final k in [
        'patient_start_YPI',
        'patient_start_YAMI',
        'patient_open_YSQ_S3'
      ]) {
        expect(t.getSize(find.byKey(Key(k))).height, greaterThanOrEqualTo(48),
            reason: k);
      }
    });

    testWidgets('360 com texto 1,3 e web 1280 sem estouro', (t) async {
      await _pump(t, _list,
          size: const Size(360, 3000), scale: 1.3, resultsReleased: true);
      expect(t.takeException(), isNull);
      await _pump(t, _list,
          size: const Size(1280, 1100), resultsReleased: true);
      expect(t.takeException(), isNull);
      final l = t.getTopLeft(_t('Para responder')).dx;
      final r = t.getTopLeft(_t('Seu resultado está disponível')).dx;
      expect(r, greaterThan(l + 300));
    });
  });

  group('resultado', () {
    testWidgets('explicação simples e escala só com números e barra',
        (t) async {
      await _pump(t, _res, resultsReleased: true);
      expect(_t('Como ler este resultado'), findsOneWidget);
      // Textos clínicos novos ficam de fora até as clientes aprovarem.
      expect(find.textContaining('Não é um diagnóstico'), findsNothing);
      expect(find.textContaining('jeitos de sentir'), findsNothing);
      expect(_t('A escala vai de 1 a 6.'), findsOneWidget);
      expect(_t('O que aparece com mais força agora'), findsOneWidget);
      expect(_t('6 de 18'), findsOneWidget);
      // Nota "x de 6" (nunca número solto).
      expect(_t('5,0 de 6'), findsOneWidget);
      // Sem rótulos verbais novos nem vocabulário da equipe.
      for (final s in [
        'pouco presente',
        'muito presente',
        'Automático',
        'Manual',
        'Não ativado',
        'ativados'
      ]) {
        expect(find.textContaining(s), findsNothing, reason: s);
      }
      expect(t.takeException(), isNull);
    });

    testWidgets('"Ver todos (18)" mostra os demais e depois recolhe',
        (t) async {
      await _pump(t, _res, resultsReleased: true);
      expect(_t('Ver todos (18)'), findsOneWidget);
      expect(_t('Fracasso'), findsNothing);
      await t.ensureVisible(find.byKey(const Key('patient_show_all')));
      await t.tap(find.byKey(const Key('patient_show_all')));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(_t('Fracasso'), findsOneWidget);
      expect(_t('Mostrar menos'), findsOneWidget);
    });

    testWidgets('360 com texto 1,3 e web 1280 sem estouro', (t) async {
      await _pump(t, _res,
          size: const Size(360, 3000), scale: 1.3, resultsReleased: true);
      expect(t.takeException(), isNull);
      await _pump(t, _res, size: const Size(1280, 1400), resultsReleased: true);
      expect(t.takeException(), isNull);
      final l = t.getTopLeft(_t('Como ler este resultado')).dx;
      final r = t.getTopLeft(_t('O que aparece com mais força agora')).dx;
      expect(r, greaterThan(l + 300));
    });

    testWidgets('sem resultado: mensagem de sempre', (t) async {
      _empty = true;
      await _pump(t, _res, resultsReleased: true);
      expect(_t('Ainda não há resultados consolidados.'), findsOneWidget);
    });
  });
}
