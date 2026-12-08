// Seção "Questionários" da ficha (psicóloga): 3 blocos por estado, com os
// mesmos botões/ações de antes. Linha de base 412 da view em
// test/fixtures/questionarios_ficha_412_arvore.txt.gz. Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/clinical_case_summary.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/clinical_dashboard_data.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/clinical_dashboard_history_entry.dart';
import 'package:terapia_esquema/features/clinical_dashboard/providers/clinical_dashboard_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/questionnaires/data/questionnaires_repository.dart';
import 'package:terapia_esquema/features/questionnaires/domain/questionnaire.dart';
import 'package:terapia_esquema/features/questionnaires/domain/questionnaire_patient_status.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/questionnaires_page.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/schemas_entry_view.dart';
import 'package:terapia_esquema/features/questionnaires/providers/questionnaires_providers.dart';

import 'psychologist_desktop_fixtures.dart';

const _id = 'p3';
const _baseline = 'test/fixtures/questionarios_ficha_412_arvore.txt.gz';
const _longo =
    'YSQ-S3 · Questionário de Esquemas de Young, forma longa com nome bem comprido para testar a quebra';

Questionnaire _q(String id, String code, String name) => Questionnaire(
    id: id,
    code: code,
    name: name,
    isActive: true,
    clinicalStatus: QuestionnaireClinicalStatus.approved);

/// q1 concluído, q2 em andamento, q3 enviado, q4 e q5 ainda não enviados.
List<Questionnaire> _qs({bool longo = false}) => [
      _q('q1', 'YSQ_S3',
          longo ? _longo : 'YSQ-S3 · Questionário de Esquemas de Young'),
      _q('q2', 'YAMI', 'YAMI · Inventário de Modos de Esquema'),
      _q('q3', 'YPI', 'YPI · Inventário Parental de Young'),
      _q('q4', 'YRAI', 'YRAI · Inventário de Atitudes de Rejeição'),
      _q('q5', 'YCI', 'YCI · Inventário de Compensação de Young'),
    ];

class _Repo implements QuestionnairesRepository {
  _Repo({this.longo = false, this.statuses, this.assigned});
  final bool longo;
  final Map<String, QuestionnairePatientStatus>? statuses;
  final Set<String>? assigned;

  @override
  Future<List<Questionnaire>> listVisibleQuestionnaires({
    required ProfileRole role,
    required String patientId,
  }) async =>
      _qs(longo: longo);

  @override
  Future<String> getPatientIdForCurrentProfile() async => _id;

  @override
  Future<Set<String>> listActiveAssignmentQuestionnaireIds(
          String patientId) async =>
      assigned ?? {'q1', 'q3'};

  @override
  Future<Map<String, QuestionnairePatientStatus>> getPatientResponseStatuses(
          String patientId) async =>
      statuses ??
      {
        'q1': QuestionnairePatientStatus.completed,
        'q2': QuestionnairePatientStatus.draft,
      };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ClinicalDashboardData _data() => ClinicalDashboardData(
      patientName: 'Marina Exemplo',
      caseSummary: ClinicalCaseSummary.empty,
      callouts: const [],
      history: [
        ClinicalDashboardHistoryEntry(
            responseId: 'r1',
            questionnaireCode: 'YSQ_S3',
            questionnaireName: 'YSQ-S3',
            completedAt: DateTime(2026, 11, 28, 12),
            hasResults: true),
      ],
    );

final _rotas = <String>[];

Future<void> _pump(WidgetTester t,
    {Size size = const Size(412, 3000),
    double scale = 1.0,
    _Repo? repo}) async {
  _rotas.clear();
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
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  const base = '/psychologist/patients/:patientId/questionnaires';
  Widget marca(String nome, GoRouterState s) {
    _rotas.add('$nome ${s.extra is String ? s.extra : ''}'.trim());
    return Scaffold(body: Text('ROTA $nome'));
  }

  final router = GoRouter(
    initialLocation: '/x/$_id',
    routes: [
      GoRoute(
          path: '/x/:patientId',
          builder: (_, __) => const QuestionnairesPage(
              role: ProfileRole.psychologist, patientId: _id)),
      GoRoute(path: '$base/result', builder: (_, s) => marca('result', s)),
      GoRoute(path: '$base/intro', builder: (_, s) => marca('intro', s)),
      GoRoute(path: '$base/history', builder: (_, s) => marca('history', s)),
    ],
  );
  await t.pumpWidget(psiApp(router, completion: psiCompletion, overrides: [
    questionnairesRepositoryProvider.overrideWithValue(repo ?? _Repo()),
    staffClinicalDashboardProvider.overrideWith((ref, ctx) async => _data()),
    patientDetailProvider.overrideWith((ref, id) async =>
        const Patient(id: _id, fullName: 'Marina Exemplo', isActive: true)),
  ]));
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

String _arvore(WidgetTester t) {
  final b = StringBuffer();
  void visita(Element e, int nivel) {
    final w = e.widget;
    final texto = w is Text ? ' "${w.data ?? w.textSpan?.toPlainText()}"' : '';
    b.writeln('${'  ' * nivel}${w.runtimeType}$texto');
    e.visitChildren((c) => visita(c, nivel + 1));
  }

  visita(t.element(find.byType(SchemasEntryView)), 0);
  return b.toString();
}

Finder _bloco(String k) => find.byKey(Key('questionarios_bloco_$k'));
Finder _em(String k, Finder f) => find.descendant(of: _bloco(k), matching: f);

Future<void> _toca(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  for (var i = 0; i < 10; i++) {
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

  testWidgets('412: árvore da view igual à linha de base', (t) async {
    await _pump(t);
    final atual = _arvore(t);
    if (Platform.environment['GERAR_BASE'] == '1') {
      File(_baseline).writeAsBytesSync(gzip.encode(utf8.encode(atual)));
      return;
    }
    final base = utf8.decode(gzip.decode(File(_baseline).readAsBytesSync()));
    expect(atual, base);
  });

  testWidgets('cada estado no bloco certo, com contador', (t) async {
    await _pump(t);
    final nome = find.text;
    expect(_em('respondidos', nome('Respondidos')), findsOneWidget);
    expect(_em('respondidos', nome('1')), findsOneWidget);
    expect(
        _em('respondidos',
            nome('YSQ-S3 · Questionário de Esquemas de Young')),
        findsOneWidget);
    expect(_em('respondidos', find.textContaining('Concluído em')),
        findsOneWidget);

    expect(_em('aguardando', nome('Aguardando a paciente')), findsOneWidget);
    expect(_em('aguardando', nome('2')), findsOneWidget);
    expect(_em('aguardando', nome('YPI · Inventário Parental de Young')),
        findsOneWidget);
    expect(_em('aguardando', nome('YAMI · Inventário de Modos de Esquema')),
        findsOneWidget);
    expect(_em('aguardando', nome('Enviado à paciente')), findsOneWidget);
    expect(_em('aguardando', find.textContaining('Em andamento')),
        findsOneWidget);

    expect(_em('nao_enviados', nome('Ainda não enviados')), findsOneWidget);
    expect(_em('nao_enviados', nome('2')), findsOneWidget);
    for (final n in [
      'YRAI · Inventário de Atitudes de Rejeição',
      'YCI · Inventário de Compensação de Young'
    ]) {
      expect(_em('nao_enviados', nome(n)), findsOneWidget, reason: n);
    }
    // Botões por estado (mesmas chaves de antes).
    expect(find.byKey(const Key('schemas_result_YSQ_S3')), findsOneWidget);
    expect(find.byKey(const Key('schemas_continue_YAMI')), findsOneWidget);
    expect(find.byKey(const Key('schemas_unsend_YAMI')), findsNothing);
    expect(find.byKey(const Key('schemas_now_YPI')), findsOneWidget);
    expect(find.byKey(const Key('schemas_unsend_YPI')), findsOneWidget);
    expect(find.byKey(const Key('schemas_send_YPI')), findsNothing);
    for (final c in ['YRAI', 'YCI']) {
      expect(find.byKey(Key('schemas_send_$c')), findsOneWidget, reason: c);
      expect(find.byKey(Key('schemas_now_$c')), findsOneWidget, reason: c);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('bloco vazio some', (t) async {
    await _pump(t,
        repo: _Repo(
            statuses: const {'q1': QuestionnairePatientStatus.completed},
            assigned: const {'q1'}));
    expect(_bloco('respondidos'), findsOneWidget);
    expect(_bloco('aguardando'), findsNothing);
    expect(find.text('Aguardando a paciente'), findsNothing);
    expect(_bloco('nao_enviados'), findsOneWidget);
    expect(_em('nao_enviados', find.text('4')), findsOneWidget);
  });

  testWidgets('concluído sem envio vai a Respondidos', (t) async {
    await _pump(t,
        repo: _Repo(
            statuses: const {'q4': QuestionnairePatientStatus.completed},
            assigned: const {}));
    expect(
        _em('respondidos',
            find.text('YRAI · Inventário de Atitudes de Rejeição')),
        findsOneWidget);
    expect(find.byKey(const Key('schemas_result_YRAI')), findsOneWidget);
    expect(find.byKey(const Key('schemas_send_YRAI')), findsNothing);
  });

  testWidgets(
      'em andamento com envio: Aguardando, Continuar junto e sem cancelar',
      (t) async {
    await _pump(t,
        repo: _Repo(
            statuses: const {'q2': QuestionnairePatientStatus.draft},
            assigned: const {'q2'}));
    expect(
        _em('aguardando',
            find.text('YAMI · Inventário de Modos de Esquema')),
        findsOneWidget);
    expect(find.byKey(const Key('schemas_continue_YAMI')), findsOneWidget);
    expect(find.text('Continuar junto agora'), findsOneWidget);
    expect(find.byKey(const Key('schemas_unsend_YAMI')), findsNothing);
    expect(find.byKey(const Key('schemas_now_YAMI')), findsNothing);
    expect(
        _em('aguardando',
            find.text(
                'Em andamento. A paciente começou e ainda não terminou.')),
        findsOneWidget);
  });

  testWidgets('em andamento sem envio não promete o app', (t) async {
    await _pump(t);
    expect(
        _em('aguardando',
            find.text('Em andamento. Começado e ainda não terminado; '
                'não está enviado à paciente.')),
        findsOneWidget);
    expect(find.textContaining('já pode responder no app'), findsNothing);
    expect(
        _em(
            'aguardando',
            find.text('Enviados à paciente ou começados. '
                'Se preferir, respondam juntas na sessão.')),
        findsOneWidget);
  });

  group('cada botão faz a mesma ação de antes', () {
    testWidgets('Ver resultado abre o resultado já no questionário',
        (t) async {
      await _pump(t);
      await _toca(t, find.byKey(const Key('schemas_result_YSQ_S3')));
      expect(_rotas, ['result YSQ_S3']);
    });

    testWidgets('Continuar junto agora abre a introdução', (t) async {
      await _pump(t);
      await _toca(t, find.byKey(const Key('schemas_continue_YAMI')));
      expect(_rotas, ['intro']);
    });

    testWidgets('Responder junto agora abre a introdução', (t) async {
      await _pump(t);
      await _toca(t, find.byKey(const Key('schemas_now_YCI')));
      expect(_rotas, ['intro']);
    });

    testWidgets('Enviar à paciente pede a mesma confirmação de liberar',
        (t) async {
      await _pump(t);
      await _toca(t, find.byKey(const Key('schemas_send_YRAI')));
      expect(find.text('Liberar “YRAI · Inventário de Atitudes de Rejeição”?'),
          findsOneWidget);
    });

    testWidgets('Cancelar envio pede a mesma confirmação de revogar',
        (t) async {
      await _pump(t);
      await _toca(t, find.byKey(const Key('schemas_unsend_YPI')));
      expect(find.text('Revogar liberação?'), findsOneWidget);
    });

    testWidgets('Aplicações anteriores abre o histórico', (t) async {
      await _pump(t);
      await _toca(t, find.byKey(const Key('schemas_history_link')));
      expect(_rotas, ['history']);
    });
  });

  for (final (w, h, s) in const [
    (360.0, 3600.0, 1.3),
    (412.0, 3000.0, 1.0),
    (1024.0, 2000.0, 1.0),
    (1280.0, 2000.0, 1.0),
  ]) {
    testWidgets('${w.toInt()}: nome longo sem estouro', (t) async {
      final erros = <FlutterErrorDetails>[];
      final original = FlutterError.onError;
      FlutterError.onError = erros.add;
      await _pump(t, size: Size(w, h), scale: s, repo: _Repo(longo: true));
      FlutterError.onError = original;
      expect(erros.map((e) => e.exceptionAsString()), isEmpty);
      final nome = t.getRect(find.text(_longo));
      final botao = t.getRect(find.byKey(const Key('schemas_result_YSQ_S3')));
      if (w < 1024) {
        // Celular: "Ver resultado" embaixo do nome, em largura total.
        expect(botao.top, greaterThanOrEqualTo(nome.bottom));
        expect(botao.width, greaterThan(nome.width - 1));
      } else {
        // Largo: botão ao lado do nome.
        expect(botao.left, greaterThanOrEqualTo(nome.right));
      }
    });
  }

  testWidgets('412: nomes compactos, sem quebrar em 3 linhas', (t) async {
    await _pump(t);
    for (final n in _qs()) {
      final p = t.renderObject<RenderParagraph>(find.text(n.name));
      final fs = p.text.style?.fontSize ?? 14;
      final linhas = p.size.height / (fs * (p.text.style?.height ?? 1.3));
      expect(linhas, lessThan(2.6), reason: n.name);
    }
  });
}
