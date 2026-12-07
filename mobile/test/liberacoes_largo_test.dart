// T4 item 6 · Liberações — só >= 1024 muda. Em 412 a árvore da página fica
// idêntica à linha de base (test/fixtures/liberacoes_412_arvore.txt.gz).
// Dados FICTÍCIOS; repositórios falsos, providers de verdade.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/clinic_entitlements/domain/clinic_feature_entitlement.dart';
import 'package:terapia_esquema/features/initial_assessment/data/patient_history_repository.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/patient_history.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/timeline_entry.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/patient_history_providers.dart';
import 'package:terapia_esquema/features/patients/data/patients_repository.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/presentation/patient_details_page.dart';
import 'package:terapia_esquema/features/patients/presentation/releases/releases_page.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/personality_assessment/data/personality_assessment_repository.dart';
import 'package:terapia_esquema/features/personality_assessment/domain/personality_assessment.dart';
import 'package:terapia_esquema/features/personality_assessment/providers/personality_assessment_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';
import 'package:terapia_esquema/features/questionnaires/data/questionnaires_repository.dart';
import 'package:terapia_esquema/features/questionnaires/domain/questionnaire.dart';
import 'package:terapia_esquema/features/questionnaires/domain/questionnaire_patient_status.dart';
import 'package:terapia_esquema/features/questionnaires/providers/questionnaires_providers.dart';
import 'package:terapia_esquema/features/therapy_resources/data/therapy_resources_repository.dart';
import 'package:terapia_esquema/features/therapy_resources/domain/patient_resource_access.dart';
import 'package:terapia_esquema/features/therapy_resources/domain/therapy_resource.dart';
import 'package:terapia_esquema/features/therapy_resources/domain/therapy_resource_type.dart';
import 'package:terapia_esquema/features/therapy_resources/providers/therapy_resources_providers.dart';
import 'package:terapia_esquema/shared/widgets/clay_card.dart';

import 'psychologist_desktop_fixtures.dart';

const _id = 'p3';
const _route = '/psychologist/patients/$_id/releases';
const _phone = Size(412, 915);

const _psi = UserProfile(
  id: 'psi-1',
  clinicId: 'c1',
  role: ProfileRole.psychologist,
  fullName: 'Helena Exemplo',
  email: 'usuario0@example.com',
  isActive: true,
);

/// O "servidor" fictício, com o registro do que foi pedido a ele.
class _World {
  _World({bool nothing = false, bool everything = false}) {
    if (nothing) {
      assigned.clear();
      accesses.clear();
      shared.clear();
      sharedEvents.clear();
      released = false;
    }
    if (everything) {
      assigned.addAll(['q1', 'q2', 'q3']);
      accesses
        ..['r1'] = true
        ..['r2'] = true;
      sharedEvents.addAll(['e1', 'e2']);
      shared.add('a1');
      released = true;
    }
  }

  final calls = <String>[];
  final assigned = <String>{'q1'};

  /// Recurso -> liberação ativa.
  final accesses = <String, bool>{'r1': true, 'r2': false};
  final sharedEvents = <String>{'e1'};
  final shared = <String>{};
  bool released = false;
  Object? failAssign;
  Object? failHistory;
  Completer<void>? hold;

  Patient get patient => Patient(
        id: _id,
        fullName: 'Marina Exemplo',
        isActive: true,
        resultsReleasedAt: released ? DateTime(2026, 11, 20) : null,
      );
}

class _Questionnaires implements QuestionnairesRepository {
  _Questionnaires(this.w);
  final _World w;

  @override
  Future<List<Questionnaire>> listVisibleQuestionnaires({
    required ProfileRole role,
    required String patientId,
  }) async {
    w.calls.add('questionnaires.list');
    return const [
      Questionnaire(
          id: 'q3',
          code: 'ATTACHMENT_STYLES_V1',
          name: 'Fictício de apego',
          isActive: true),
      Questionnaire(
          id: 'q1', code: 'YSQ_S3', name: 'Fictício A', isActive: true),
      Questionnaire(id: 'q2', code: 'YPI', name: 'Fictício B', isActive: true),
    ];
  }

  @override
  Future<Set<String>> listActiveAssignmentQuestionnaireIds(
          String patientId) async =>
      {...w.assigned};

  @override
  Future<Map<String, QuestionnairePatientStatus>> getPatientResponseStatuses(
          String patientId) async =>
      {'q1': QuestionnairePatientStatus.draft};

  @override
  Future<void> assignQuestionnaire({
    required String patientId,
    required String questionnaireId,
    String? message,
  }) async {
    w.calls.add('assign $patientId $questionnaireId');
    await w.hold?.future;
    if (w.failAssign != null) throw w.failAssign!;
    w.assigned.add(questionnaireId);
  }

  @override
  Future<void> cancelPatientAssignment({
    required String patientId,
    required String questionnaireId,
  }) async {
    w.calls.add('cancel $patientId $questionnaireId');
    w.assigned.remove(questionnaireId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _resources = [
  TherapyResource(
      id: 'r1',
      title: 'Material fictício',
      type: TherapyResourceType.exercise,
      isActive: true),
  TherapyResource(
      id: 'r2',
      title: 'Leitura fictícia',
      type: TherapyResourceType.article,
      isActive: true),
];

class _Resources implements TherapyResourcesRepository {
  _Resources(this.w);
  final _World w;

  PatientResourceAccess _access(String resourceId) => PatientResourceAccess(
        id: 'acc-$resourceId',
        patientId: _id,
        resourceId: resourceId,
        isActive: w.accesses[resourceId]!,
        resource: _resources.firstWhere((r) => r.id == resourceId),
      );

  @override
  Future<List<TherapyResource>> listClinicResources(
      {bool activeOnly = true}) async {
    w.calls.add('resources.list');
    return _resources;
  }

  @override
  Future<List<PatientResourceAccess>> listAccessForPatient(String patientId,
          {bool activeOnly = false}) async =>
      [for (final id in w.accesses.keys) _access(id)];

  @override
  Future<PatientResourceAccess> assignResource({
    required String patientId,
    required String resourceId,
  }) async {
    w.calls.add('release $patientId $resourceId');
    w.accesses[resourceId] = true;
    return _access(resourceId);
  }

  @override
  Future<void> revokeAccess(String accessId) async {
    w.calls.add('revoke $accessId');
    w.accesses[accessId.substring(4)] = false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Patients implements PatientsRepository {
  _Patients(this.w);
  final _World w;

  @override
  Future<Patient> setResultsReleased({
    required String patientId,
    required bool released,
  }) async {
    w.calls.add('results $patientId $released');
    w.released = released;
    return w.patient;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _History implements PatientHistoryRepository {
  _History(this.w);
  final _World w;

  @override
  Future<PatientHistory> load(String patientId) async {
    w.calls.add('history.load');
    if (w.failHistory != null) throw w.failHistory!;
    return PatientHistory(patientId: patientId, entries: [
      TimelineEntry(
          id: 'e2',
          patientId: patientId,
          title: 'Acontecimento fictício 2',
          ageAtEvent: 16,
          sharedWithPatient: w.sharedEvents.contains('e2')),
      TimelineEntry(
          id: 'e1',
          patientId: patientId,
          title: 'Acontecimento fictício 1',
          ageAtEvent: 8,
          sharedWithPatient: w.sharedEvents.contains('e1')),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Personality implements PersonalityAssessmentRepository {
  _Personality(this.w);
  final _World w;

  @override
  Future<List<PersonalityAssessment>> listForPatient(String patientId) async {
    w.calls.add('personality.list');
    return [
      PersonalityAssessment(
        id: 'a1',
        patientId: patientId,
        instrument: 'NEO_PI_R',
        results: const PersonalityResults(),
        createdAt: DateTime(2026, 11, 1),
        updatedAt: DateTime(2026, 11, 1),
        sharedWithPatient: w.shared.contains('a1'),
      ),
    ];
  }

  @override
  Future<void> setShared({required String id, required bool shared}) async {
    w.calls.add('share $id $shared');
    shared ? w.shared.add(id) : w.shared.remove(id);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ClinicFeatureEntitlements _without(Set<String> keys) =>
    ClinicFeatureEntitlements({
      for (final key in keys)
        key: ClinicFeatureEntitlement(
            featureKey: key, featureName: key, isEnabled: false),
    });

late GoRouter _router;

Future<void> _settle(WidgetTester tester, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester tester,
  _World w, {
  Size size = _phone,
  double textScale = 1,
  String location = _route,
  Set<String> blocked = const {},
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_ficha_paciente': true,
    'coach_seen_tour_detalhes_paciente': true,
  });
  Widget stub(String name) => Scaffold(body: Text(name));
  _router = GoRouter(initialLocation: location, routes: [
    GoRoute(
      path: '/psychologist/patients/:patientId',
      builder: (_, __) => const PatientDetailsPage(
          patientId: _id, role: ProfileRole.psychologist),
      routes: [
        GoRoute(
            path: 'releases',
            builder: (_, __) => const ReleasesPage(patientId: _id)),
        GoRoute(path: 'library', builder: (_, __) => stub('catálogo')),
      ],
    ),
  ]);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(psiApp(
    _router,
    profile: _psi,
    entitlements: () async => _without(blocked),
    overrides: [
      questionnairesRepositoryProvider.overrideWithValue(_Questionnaires(w)),
      therapyResourcesRepositoryProvider.overrideWithValue(_Resources(w)),
      patientsRepositoryProvider.overrideWithValue(_Patients(w)),
      patientHistoryRepositoryProvider.overrideWithValue(_History(w)),
      personalityAssessmentRepositoryProvider
          .overrideWithValue(_Personality(w)),
      patientDetailProvider.overrideWith((ref, id) async => w.patient),
      patientVitalsProvider.overrideWith((ref, id) async => psiVitals),
    ],
  ));
  await _settle(tester);
}

const _baseline = 'test/fixtures/liberacoes_412_arvore.txt.gz';

String _arvore(WidgetTester t) {
  final b = StringBuffer();
  void visita(Element e, int nivel) {
    final w = e.widget;
    final texto = w is Text ? ' "${w.data ?? w.textSpan?.toPlainText()}"' : '';
    b.writeln('${'  ' * nivel}${w.runtimeType}$texto');
    e.visitChildren((c) => visita(c, nivel + 1));
  }

  visita(t.element(find.byType(ReleasesPage)), 0);
  return b.toString();
}

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  testWidgets('412: árvore da página idêntica à linha de base', (t) async {
    final b = StringBuffer();
    for (final w in [
      _World(),
      _World(nothing: true),
      _World(everything: true)
    ]) {
      b.writeln('=== estado');
      await _pump(t, w);
      b.write(_arvore(t));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    }
    final atual = b.toString();
    if (Platform.environment['GERAR_BASE'] == '1') {
      File(_baseline).writeAsBytesSync(gzip.encode(utf8.encode(atual)));
      return;
    }
    final base = utf8.decode(gzip.decode(File(_baseline).readAsBytesSync()));
    expect(atual, base);
  });

  for (final largura in const [1024.0, 1280.0, 1440.0]) {
    testWidgets(
        '${largura.toInt()}: resumo à esquerda, 6 assuntos em 2 colunas',
        (t) async {
      await _pump(t, _World(), size: Size(largura, 900));
      expect(find.byKey(const Key('liberacoes_wide_layout')), findsOneWidget);
      final resumo = t.getRect(find.byKey(const Key('liberacoes_resumo')));
      final grade = t.getRect(find.byKey(const Key('liberacoes_grade')));
      expect(resumo.right, lessThan(grade.left));
      expect(resumo.width, 320);
      expect(find.text('3 de 9'), findsOneWidget);
      expect(find.text('Ver prévia'), findsOneWidget);
      final titulos = [
        'Questionários',
        'Resultados e mapa mental',
        'Recursos terapêuticos',
        'Filmes e séries',
        'Acontecimentos no infográfico',
        'Perfil de personalidade',
      ];
      final esquerdas = <double>{};
      for (final titulo in titulos) {
        final f = find.descendant(
            of: find.byKey(const Key('liberacoes_grade')),
            matching: find.text(titulo));
        expect(f, findsOneWidget, reason: titulo);
        esquerdas.add(t
            .getRect(
                find.ancestor(of: f, matching: find.byType(ClayCard)).first)
            .left);
      }
      expect(esquerdas.length, 2, reason: 'duas colunas');
      // Tudo cabe na largura, sem rolar para ver o resumo e o 1º assunto.
      expect(t.getRect(find.text('Ver prévia')).bottom, lessThan(900));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('1280: o botão de um item único ainda grava (Liberar)',
      (t) async {
    final w = _World();
    await _pump(t, w, size: const Size(1280, 900));
    final card = find
        .ancestor(
            of: find.text('Resultados e mapa mental'),
            matching: find.byType(ClayCard))
        .first;
    await t.tap(find.descendant(of: card, matching: find.text('Liberar')));
    await _settle(t, 5);
    expect(find.text('Liberar resultados?'), findsOneWidget);
    await t.tap(find.text(
        'Confirmo que revisei as ativações do perfil esquemático deste paciente.'));
    await _settle(t, 3);
    await t.tap(find.text('Confirmar liberação'));
    await _settle(t);
    expect(w.calls, contains('results p3 true'));
  });

  testWidgets('1280: nada liberado mostra o aviso acima da grade', (t) async {
    await _pump(t, _World(nothing: true), size: const Size(1280, 900));
    expect(find.text('Nada liberado ainda'), findsOneWidget);
    expect(t.getRect(find.text('Nada liberado ainda')).bottom,
        lessThan(t.getRect(find.byKey(const Key('liberacoes_grade'))).top + 1));
  });

  testWidgets('412: continua uma coluna só', (t) async {
    await _pump(t, _World());
    expect(find.byKey(const Key('liberacoes_wide_layout')), findsNothing);
  });
}
