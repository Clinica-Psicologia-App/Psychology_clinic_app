// Esquemas E1 — entrada única da psicóloga e resultado. Dados FICTÍCIOS.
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
import 'package:terapia_esquema/features/clinical_dashboard/presentation/widgets/clinical_dashboard_widgets.dart';
import 'package:terapia_esquema/features/clinical_dashboard/providers/clinical_dashboard_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/questionnaires/data/questionnaires_repository.dart';
import 'package:terapia_esquema/features/questionnaires/domain/questionnaire.dart';
import 'package:terapia_esquema/features/questionnaires/domain/questionnaire_patient_status.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/questionnaires_page.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/schemas_result_page.dart';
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

class _Repo implements QuestionnairesRepository {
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

Future<void> _pump(WidgetTester t, Widget page,
    {Size size = const Size(412, 2600), double scale = 1.0}) async {
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_esquemas_entrada': true,
    'coach_seen_tour_home_psicologo': true,
  });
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
      GoRoute(path: '/x/:patientId', builder: (_, __) => page),
      GoRoute(
          path: '/psychologist/patients/:patientId/questionnaires/result',
          builder: (_, s) => SchemasResultPage(
              role: ProfileRole.psychologist,
              patientId: _id,
              initialQuestionnaireCode:
                  s.extra is String ? s.extra as String : null)),
    ],
  );
  await t.pumpWidget(psiApp(router, completion: psiCompletion, overrides: [
    questionnairesRepositoryProvider.overrideWithValue(_Repo()),
    staffClinicalDashboardProvider.overrideWith((ref, ctx) async => _data()),
    patientDetailProvider.overrideWith((ref, id) async =>
        const Patient(id: _id, fullName: 'Marina Exemplo', isActive: true)),
  ]));
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

const _entry =
    QuestionnairesPage(role: ProfileRole.psychologist, patientId: _id);
const _result =
    SchemasResultPage(role: ProfileRole.psychologist, patientId: _id);

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });
  setUp(() => _empty = false);

  group('entrada única', () {
    testWidgets('sem abas; resumo em 3 passos; ativados primeiro', (t) async {
      await _pump(t, _entry);
      expect(find.byType(TabBar), findsNothing);
      expect(_t('Panorama'), findsNothing);
      expect(_t('Histórico'), findsNothing);
      for (final s in ['Questionários', 'Resultado', 'Paciente']) {
        expect(
            find.descendant(
                of: find.byKey(const Key('schemas_steps')), matching: _t(s)),
            findsOneWidget,
            reason: s);
      }
      expect(_t('1 respondido · 1 em andamento · 1 a enviar'), findsOneWidget);
      expect(_t('Pronto · 6 esquemas ativados'), findsOneWidget);
      // Ativados antes dos questionários.
      expect(
          t.getTopLeft(_t('Esquemas ativados')).dy,
          lessThan(t
              .getTopLeft(
                  find.text('YSQ-S3 · Questionário de Esquemas de Young'))
              .dy));
      expect(_t('6 de 18'), findsOneWidget);
      expect(_t('Automático'), findsWidgets);
      expect(_t('Manual'), findsOneWidget);
      expect(find.textContaining('YSQ_SCHEMA'), findsNothing);
      expect(find.textContaining('Homologado'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('cada estado do questionário tem o seu verbo', (t) async {
      await _pump(t, _entry);
      // Concluído (q1), em andamento (q2), enviado (q3), não enviado (q4).
      expect(find.byKey(const Key('schemas_result_YSQ_S3')), findsOneWidget);
      expect(_t('Ver resultado'), findsOneWidget);
      expect(find.byKey(const Key('schemas_continue_YAMI')), findsOneWidget);
      expect(_t('Continuar junto agora'), findsOneWidget);
      expect(find.byKey(const Key('schemas_now_YPI')), findsOneWidget);
      expect(find.byKey(const Key('schemas_unsend_YPI')), findsOneWidget);
      expect(find.byKey(const Key('schemas_send_YPI')), findsNothing);
      expect(find.byKey(const Key('schemas_send_YRAI')), findsOneWidget);
      expect(find.byKey(const Key('schemas_now_YRAI')), findsOneWidget);
      expect(_t('Aplicar / Preencher'), findsNothing);
      for (final s in [
        'Concluído em sábado, 28 de novembro de 2026',
        'Em andamento. Começado e ainda não terminado; não está enviado à paciente.',
        'Enviado à paciente',
        'Ainda não enviado'
      ]) {
        expect(_t(s), findsOneWidget, reason: s);
      }
    });

    testWidgets('"O que a paciente vê" usa o selo e leva às Liberações',
        (t) async {
      await _pump(t, _entry);
      expect(_t('Só você vê'), findsOneWidget);
      expect(
          find.textContaining('A paciente vê 2 questionários'), findsOneWidget);
      expect(find.byKey(const Key('schemas_open_releases')), findsOneWidget);
    });

    testWidgets('sem resultado: texto claro e sem blocos vazios', (t) async {
      _empty = true;
      await _pump(t, _entry);
      expect(find.byKey(const Key('schemas_no_result')), findsOneWidget);
      expect(_t('Ainda sem resultado'), findsOneWidget);
      expect(find.byKey(const Key('schemas_open_result')), findsNothing);
      expect(_t('Sem apego concluído'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('"Ver resultado completo" abre o resultado', (t) async {
      await _pump(t, _entry);
      await t.ensureVisible(find.byKey(const Key('schemas_open_result')));
      await t.tap(find.byKey(const Key('schemas_open_result')));
      for (var i = 0; i < 15; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(_t('Todos juntos'), findsOneWidget);
    });

    testWidgets('"Ver resultado deste questionário" abre já nele', (t) async {
      await _pump(t, _entry);
      await t.ensureVisible(find.byKey(const Key('schemas_result_YSQ_S3')));
      await t.tap(find.byKey(const Key('schemas_result_YSQ_S3')));
      for (var i = 0; i < 15; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(_t('Todos juntos'), findsOneWidget);
      // Só os esquemas do YSQ-S3 (todos os 18 do fixture).
      expect(find.byKey(const Key('schemas_chip_YSQ_S3')), findsOneWidget);
    });

    testWidgets('360 com texto 1,3 e web 1280 sem estouro', (t) async {
      await _pump(t, _entry, size: const Size(360, 3200), scale: 1.3);
      expect(t.takeException(), isNull);
      await _pump(t, _entry, size: const Size(1280, 1700));
      expect(t.takeException(), isNull);
      final left = t.getTopLeft(_t('Esquemas ativados')).dx;
      final right = t.getTopLeft(find.byKey(const Key('schemas_send_YRAI'))).dx;
      expect(right, greaterThan(left + 300));
    });
  });

  group('resultado', () {
    testWidgets(
        'critério sempre visível: régua 1–6, marca em 4,0; sem "bloqueado"',
        (t) async {
      await _pump(t, _result);
      expect(_t('Quando um esquema conta como ativado'), findsOneWidget);
      expect(_t('Marca em 4,0 na régua de 1 a 6.'), findsOneWidget);
      expect(find.textContaining('média 4,0 ou mais'), findsOneWidget);
      expect(find.textContaining('só abaixo de 4,0'), findsOneWidget);
      expect(find.textContaining('opcional e privada'), findsOneWidget);
      expect(find.textContaining('Não ativado'), findsOneWidget);
      expect(find.textContaining('loquead'), findsNothing);
    });

    testWidgets('domínios com o nome inteiro, sem código técnico', (t) async {
      await _pump(t, _result);
      await t.ensureVisible(find.byKey(const Key('schemas_show_all')));
      await t.tap(find.byKey(const Key('schemas_show_all')));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      for (final d in kYsqDomains) {
        expect(find.text('${d.numeral} · ${d.name}'), findsOneWidget,
            reason: d.name);
      }
      expect(find.textContaining('YSQ_SCHEMA'), findsNothing);
      expect(_t('3 de 5 ativados'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets(
        '"Ver todos (18)" na tela estreita; a lista de ativados vem antes',
        (t) async {
      await _pump(t, _result);
      expect(find.byKey(const Key('schemas_show_all')), findsOneWidget);
      expect(_t('Ver todos (18)'), findsOneWidget);
      expect(t.getTopLeft(_t('Esquemas ativados')).dy,
          lessThan(t.getTopLeft(find.byKey(const Key('schemas_show_all'))).dy));
    });

    testWidgets('chips: Todos juntos e cada questionário com resultado',
        (t) async {
      await _pump(t, _result);
      expect(find.byKey(const Key('schemas_chip_all')), findsOneWidget);
      expect(find.byKey(const Key('schemas_chip_YSQ_S3')), findsOneWidget);
      await t.tap(find.byKey(const Key('schemas_chip_YSQ_S3')));
      await t.pumpAndSettle();
      expect(_t('Esquemas ativados'), findsOneWidget);
      await t.tap(find.byKey(const Key('schemas_chip_all')));
      await t.pumpAndSettle();
      expect(_t('Esquemas ativados'), findsOneWidget);
      // Alvo de toque de 48 px.
      expect(t.getSize(find.byKey(const Key('schemas_chip_all'))).height,
          greaterThanOrEqualTo(48));
    });

    testWidgets('tocar num esquema abre a marcação manual de sempre',
        (t) async {
      await _pump(t, _result);
      final tile = find
          .byKey(const Key('schema_tile_YSQ_SCHEMA_ABANDONMENT_INSTABILITY'))
          .first;
      await t.ensureVisible(tile);
      await t.tap(tile);
      await t.pumpAndSettle();
      expect(find.byType(ConsolidatedActivationSheet), findsOneWidget);
    });

    testWidgets('web 1280: duas colunas, nada esticado', (t) async {
      await _pump(t, _result, size: const Size(1280, 1700));
      expect(find.byKey(const Key('schemas_show_all')), findsNothing);
      final left = t.getTopLeft(_t('Quando um esquema conta como ativado')).dx;
      final right = t.getTopLeft(_t('Todos os esquemas, por domínio')).dx;
      expect(right, greaterThan(left + 300));
      expect(t.takeException(), isNull);
    });

    testWidgets('360 com texto 1,3 sem estouro', (t) async {
      await _pump(t, _result, size: const Size(360, 3600), scale: 1.3);
      expect(t.takeException(), isNull);
    });

    testWidgets('sem resultado ainda', (t) async {
      _empty = true;
      await _pump(t, _result);
      expect(_t('Ainda sem resultado'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
