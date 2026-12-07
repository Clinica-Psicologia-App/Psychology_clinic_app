import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/clinical_dashboard_data.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/clinical_dashboard_history_entry.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/clinical_dashboard_score_row.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/schema_evolution.dart';
import 'package:terapia_esquema/features/clinical_dashboard/presentation/clinical_dashboard_compare_page.dart';
import 'package:terapia_esquema/features/clinical_dashboard/presentation/widgets/schema_evolution_chart.dart';
import 'package:terapia_esquema/features/clinical_dashboard/providers/clinical_dashboard_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/results/data/results_repository.dart';
import 'package:terapia_esquema/features/results/domain/category_result.dart';
import 'package:terapia_esquema/features/results/domain/patient_result_detail.dart';
import 'package:terapia_esquema/features/results/domain/questionnaire_response_status.dart';
import 'package:terapia_esquema/features/results/domain/result_snapshot.dart';
import 'package:terapia_esquema/features/results/domain/scoring_schema_result.dart';
import 'package:terapia_esquema/features/results/domain/scoring_snapshot.dart';
import 'package:terapia_esquema/features/results/providers/results_providers.dart';

/// T5.5: evolução por esquema no Histórico comparativo (YSQ). Dados fictícios.

ClinicalDashboardScoreRow _row(String code, String name, double? avg) =>
    ClinicalDashboardScoreRow(
      name: name,
      code: code,
      score: (avg ?? 0) * 5,
      averageScore: avg,
    );

SchemaEvolutionApplication _app(
  String id,
  DateTime? date,
  Map<String, double?> avgs,
) =>
    SchemaEvolutionApplication(
      responseId: id,
      date: date,
      scores: [
        for (final e in avgs.entries) _row(e.key, 'Esq ${e.key}', e.value),
      ],
    );

ScoringSchemaResult _schema(String code, double avg) => ScoringSchemaResult(
      id: code,
      code: code,
      name: 'Esq $code',
      averageScore: avg,
      weightedScore: avg * 5,
    );

PatientResultDetail _detail(String id, Map<String, double> avgs) =>
    PatientResultDetail(
      id: id,
      patientId: 'p1',
      questionnaireId: 'q1',
      questionnaireCode: 'YSQ_FOUNDATION_V1',
      questionnaireName: 'YSQ',
      status: QuestionnaireResponseStatus.completed,
      answers: const [],
      categoryResults: [
        CategoryResult(
          id: 'c-$id',
          categoryName: 'Geral',
          snapshot: ResultSnapshot(
            version: ScoringSnapshot.demoVersion,
            scoring: ScoringSnapshot(
              schemas: [for (final e in avgs.entries) _schema(e.key, e.value)],
            ),
          ),
        ),
      ],
    );

class _FakeResults extends Fake implements ResultsRepository {
  _FakeResults(this.details, {this.failing = const {}});
  final Map<String, PatientResultDetail> details;
  final Set<String> failing;
  final calls = <String>[];

  @override
  Future<PatientResultDetail?> getResponseDetail(
    String responseId, {
    bool requireReviewed = false,
  }) async {
    calls.add(responseId);
    if (failing.contains(responseId)) throw StateError('falha simulada');
    return details[responseId];
  }
}

ClinicalDashboardHistoryEntry _entry(String id, DateTime? at,
        {String code = 'YSQ_FOUNDATION_V1', bool results = true}) =>
    ClinicalDashboardHistoryEntry(
      responseId: id,
      questionnaireCode: code,
      questionnaireName: 'YSQ',
      completedAt: at,
      hasResults: results,
    );

Widget _page(
  List<ClinicalDashboardHistoryEntry> history,
  _FakeResults repo, {
  String code = 'YSQ_FOUNDATION_V1',
}) {
  return ProviderScope(
    overrides: [
      resultsRepositoryProvider.overrideWithValue(repo),
      staffClinicalDashboardProvider.overrideWith(
        (ref, ctx) async => ClinicalDashboardData(
          patientName: 'Marina Exemplo',
          caseSummary: ClinicalDashboardData.empty.caseSummary,
          callouts: const [],
          history: history,
        ),
      ),
      patientDetailProvider('p1').overrideWith(
        (ref) async => const Patient(id: 'p1', fullName: 'Marina Exemplo'),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: ClinicalDashboardComparePage(
        role: ProfileRole.psychologist,
        patientId: 'p1',
        questionnaireCode: code,
      ),
    ),
  );
}

void main() {
  group('buildSchemaEvolution', () {
    test('ordena as aplicações pela data e cada série pela média mais recente',
        () {
      final ev = buildSchemaEvolution([
        _app('b', DateTime(2026, 11, 20), {'A': 4.6, 'B': 2.0, 'C': 3.0}),
        _app('a', DateTime(2026, 9, 1), {'A': 3.2, 'B': 2.4, 'C': 4.2}),
      ]);
      expect(ev.applications.map((a) => a.responseId), ['a', 'b']);
      expect(ev.canCompare, isTrue);
      // última média: A 4,6 > C 3,0 > B 2,0
      expect(ev.series.map((s) => s.code), ['A', 'C', 'B']);
      final a = ev.series.first;
      expect(a.first.average, 3.2);
      expect(a.last.average, 4.6);
      expect(a.delta, closeTo(1.4, 1e-9));
      expect(a.activatedNow, isTrue);
      final c = ev.series[1];
      expect(c.first.activated, isTrue); // 4,2 antes
      expect(c.activatedNow, isFalse); // 3,0 agora
    });

    test('limiar: 4,0 exato conta como ativado; 3,9 não', () {
      final ev = buildSchemaEvolution([
        _app('a', DateTime(2026, 1, 1), {'A': 4.0, 'B': 3.9}),
        _app('b', DateTime(2026, 2, 1), {'A': 4.0, 'B': 3.9}),
      ]);
      expect(ev.series.firstWhere((s) => s.code == 'A').activatedNow, isTrue);
      expect(ev.series.firstWhere((s) => s.code == 'B').activatedNow, isFalse);
    });

    test(
        'esquema sem média é ignorado; esquema ausente em uma aplicação '
        'fica com menos pontos', () {
      final ev = buildSchemaEvolution([
        _app('a', DateTime(2026, 1, 1), {'A': 3.0, 'B': null}),
        _app('b', DateTime(2026, 2, 1), {'A': 3.5, 'B': 2.0, 'C': 5.0}),
      ]);
      expect(ev.series.firstWhere((s) => s.code == 'B').points.length, 1);
      expect(
          ev.series
              .firstWhere((s) => s.code == 'C')
              .points
              .single
              .applicationIndex,
          1);
      expect(ev.series.firstWhere((s) => s.code == 'A').points.length, 2);
    });

    test('aplicação sem data vai para o começo', () {
      final ev = buildSchemaEvolution([
        _app('b', DateTime(2026, 2, 1), {'A': 3.5}),
        _app('x', null, {'A': 3.0}),
      ]);
      expect(ev.applications.map((a) => a.responseId), ['x', 'b']);
    });

    test('ilegível mais recente que todas as lidas vira latestUnreadDate', () {
      final ev = buildSchemaEvolution(
        [
          _app('a', DateTime(2026, 1, 1), {'A': 3.0}),
          _app('b', DateTime(2026, 2, 1), {'A': 3.5}),
        ],
        unreadDates: [DateTime(2026, 3, 1), DateTime(2026, 1, 15)],
      );
      expect(ev.latestUnreadDate, DateTime(2026, 3, 1));
      expect(ev.skippedEarlierDates, [DateTime(2026, 1, 15)]);
    });

    test('ilegível no meio não vira latestUnreadDate', () {
      final ev = buildSchemaEvolution(
        [
          _app('a', DateTime(2026, 1, 1), {'A': 3.0}),
          _app('c', DateTime(2026, 3, 1), {'A': 3.5}),
        ],
        unreadDates: [DateTime(2026, 2, 1)],
      );
      expect(ev.latestUnreadDate, isNull);
      expect(ev.skippedEarlierDates, [DateTime(2026, 2, 1)]);
    });

    test('ilegível SEM data: pode ser a mais recente (currentMayBeMissing)',
        () {
      final ev = buildSchemaEvolution(
        [
          _app('a', DateTime(2026, 1, 1), {'A': 3.0}),
          _app('b', DateTime(2026, 2, 1), {'A': 3.5}),
        ],
        unreadDates: [null],
      );
      expect(ev.undatedUnreadCount, 1);
      expect(ev.latestUnreadDate, isNull);
      expect(ev.currentMayBeMissing, isTrue);
      expect(ev.skippedEarlierDates, isEmpty);
    });

    test('uma só aplicação não permite comparar', () {
      final ev = buildSchemaEvolution([
        _app('a', DateTime(2026, 1, 1), {'A': 3.0}),
      ]);
      expect(ev.canCompare, isFalse);
    });
  });

  group('SchemaEvolutionView', () {
    testWidgets('frase de apoio, grupos e antes e agora (texto, não só cor)',
        (t) async {
      final ev = buildSchemaEvolution([
        _app('a', DateTime(2026, 9, 1), {'A': 3.2, 'B': 2.4, 'C': 4.2}),
        _app('b', DateTime(2026, 11, 20), {'A': 4.6, 'B': 2.0, 'C': 3.0}),
      ]);
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body:
              SingleChildScrollView(child: SchemaEvolutionView(evolution: ev)),
        ),
      ));
      expect(find.text('Evolução por esquema'), findsOneWidget);
      expect(find.text(kSchemaEvolutionHint), findsOneWidget);
      expect(kSchemaEvolutionHint,
          'Média de cada esquema em cada aplicação. Acima da linha = ativado.');
      expect(find.text('Ativados na última aplicação (1)'), findsOneWidget);
      expect(find.text('Demais esquemas (2)'), findsOneWidget);
      expect(find.text('Antes 3,2 · agora 4,6 · subiu 1,4'), findsOneWidget);
      expect(find.text('Antes 4,2 · agora 3,0 · caiu 1,2'), findsOneWidget);
    });

    testWidgets('com uma aplicação só mostra o aviso e nenhum gráfico',
        (t) async {
      final ev = buildSchemaEvolution([
        _app('a', DateTime(2026, 9, 1), {'A': 3.2}),
      ]);
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: SchemaEvolutionView(evolution: ev)),
      ));
      expect(find.textContaining('a partir da 2ª aplicação'), findsOneWidget);
      expect(find.textContaining('Antes'), findsNothing);
    });
  });

  group('Histórico comparativo (página)', () {
    final history = [
      _entry('r2', DateTime(2026, 11, 20)),
      _entry('r1', DateTime(2026, 9, 1)),
    ];
    final details = {
      'r1': _detail('r1', {'A': 3.2, 'B': 2.4}),
      'r2': _detail('r2', {'A': 4.6, 'B': 2.0}),
    };

    testWidgets(
        'YSQ com 2 aplicações mostra a seção e lê cada resultado uma vez',
        (t) async {
      t.view.physicalSize = const Size(900, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repo = _FakeResults(details);
      await t.pumpWidget(_page(history, repo));
      await t.pumpAndSettle();
      expect(find.text('Evolução por esquema'), findsOneWidget);
      expect(find.text(kSchemaEvolutionHint), findsOneWidget);
      expect(find.text('Antes 3,2 · agora 4,6 · subiu 1,4'), findsOneWidget);
      expect(repo.calls.toSet(), {'r1', 'r2'});
      expect(repo.calls.length, 2);
      // a lista de aplicações continua lá
      expect(find.text('Mais recente · Com resultados'), findsOneWidget);
    });

    testWidgets('outro instrumento (YAMI) não ganha a seção', (t) async {
      t.view.physicalSize = const Size(900, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repo = _FakeResults(details);
      final yami = [
        _entry('r2', DateTime(2026, 11, 20), code: 'YAMI_MODES_FOUNDATION_V1'),
        _entry('r1', DateTime(2026, 9, 1), code: 'YAMI_MODES_FOUNDATION_V1'),
      ];
      await t.pumpWidget(_page(yami, repo, code: 'YAMI_MODES_FOUNDATION_V1'));
      await t.pumpAndSettle();
      expect(find.text('Evolução por esquema'), findsNothing);
      expect(repo.calls, isEmpty);
    });

    testWidgets(
        'falha na aplicação MAIS ANTIGA: fica fora, com nota, e não '
        'mexe no "atual"', (t) async {
      t.view.physicalSize = const Size(900, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repo = _FakeResults(details, failing: {'r1'});
      await t.pumpWidget(_page(history, repo));
      await t.pumpAndSettle();
      expect(find.text('Evolução por esquema'), findsOneWidget);
      expect(find.textContaining('a partir da 2ª aplicação'), findsOneWidget);
      expect(
        find.text('A aplicação de 01/09/26 não pôde ser lida e ficou fora do '
            'gráfico.'),
        findsOneWidget,
      );
      expect(find.textContaining('Não foi possível ler'), findsNothing);
      expect(find.text('Mais recente · Com resultados'), findsOneWidget);
    });

    final three = [
      _entry('r3', DateTime(2026, 11, 20)),
      _entry('r2', DateTime(2026, 6, 12)),
      _entry('r1', DateTime(2026, 3, 5)),
    ];
    final d3 = {
      'r1': _detail('r1', {'A': 3.2, 'B': 2.4}),
      'r2': _detail('r2', {'A': 4.6, 'B': 2.0}),
      'r3': _detail('r3', {'A': 4.8, 'B': 2.2}),
    };

    testWidgets(
        'falha na aplicação MAIS RECENTE: avisa e não chama a anterior '
        'de "última aplicação"', (t) async {
      t.view.physicalSize = const Size(900, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repo = _FakeResults(d3, failing: {'r3'});
      await t.pumpWidget(_page(three, repo));
      await t.pumpAndSettle();
      expect(
        find.text('Não foi possível ler a aplicação de 20/11/26; o gráfico '
            'mostra as anteriores.'),
        findsOneWidget,
      );
      expect(
          find.text('Ativados na aplicação de 12/06/26 (1)'), findsOneWidget);
      expect(find.textContaining('Ativados na última aplicação'), findsNothing);
      expect(
          find.text('Antes 3,2 · última lida 4,6 · subiu 1,4'), findsOneWidget);
      expect(find.textContaining('agora'), findsNothing);
    });

    testWidgets('aplicação mais recente SEM resultado também avisa', (t) async {
      t.view.physicalSize = const Size(900, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repo = _FakeResults(d3);
      final semResultado = [
        _entry('r3', DateTime(2026, 11, 20), results: false),
        three[1],
        three[2],
      ];
      await t.pumpWidget(_page(semResultado, repo));
      await t.pumpAndSettle();
      expect(
          find.textContaining('Não foi possível ler a aplicação de 20/11/26'),
          findsOneWidget);
      expect(repo.calls.contains('r3'), isFalse);
    });

    testWidgets(
        'falha em aplicação SEM data: avisa, grupo e cartões dizem '
        '"última lida"', (t) async {
      t.view.physicalSize = const Size(900, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repo = _FakeResults(d3, failing: {'r9'});
      final semData = [_entry('r9', null), three[1], three[2]];
      await t.pumpWidget(_page(semData, repo));
      await t.pumpAndSettle();
      expect(
        find.text('Uma aplicação não pôde ser lida; o gráfico mostra as que '
            'foram lidas.'),
        findsOneWidget,
      );
      expect(
          find.text('Ativados na aplicação de 12/06/26 (1)'), findsOneWidget);
      expect(find.textContaining('Ativados na última aplicação'), findsNothing);
      expect(
          find.text('Antes 3,2 · última lida 4,6 · subiu 1,4'), findsOneWidget);
      expect(find.textContaining('agora'), findsNothing);
      expect(find.textContaining('s/ data'), findsNothing);
    });

    testWidgets(
        'falha em aplicação INTERMEDIÁRIA: fica fora, com a data em '
        'nota, e o "atual" continua sendo a mais recente', (t) async {
      t.view.physicalSize = const Size(900, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repo = _FakeResults(d3, failing: {'r2'});
      await t.pumpWidget(_page(three, repo));
      await t.pumpAndSettle();
      expect(
        find.text('A aplicação de 12/06/26 não pôde ser lida e ficou fora do '
            'gráfico.'),
        findsOneWidget,
      );
      expect(find.textContaining('Não foi possível ler'), findsNothing);
      expect(find.text('Ativados na última aplicação (1)'), findsOneWidget);
      expect(find.text('Antes 3,2 · agora 4,8 · subiu 1,6'), findsOneWidget);
    });
  });
}
