// "Liberações" do paciente (dados fictícios). Os providers e notificadores são
// os de verdade; só os repositórios são falsos, para conferir o que é chamado.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/errors/app_exception.dart';
import 'package:terapia_esquema/core/router/app_router.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/clinic_entitlements/domain/clinic_feature_entitlement.dart';
import 'package:terapia_esquema/features/initial_assessment/data/patient_history_repository.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/patient_history.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/timeline_entry.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/patient_history_providers.dart';
import 'package:terapia_esquema/features/legal/providers/legal_consent_providers.dart';
import 'package:terapia_esquema/features/patient_journey/domain/journey_step.dart';
import 'package:terapia_esquema/features/patient_journey/domain/journey_step_availability.dart';
import 'package:terapia_esquema/features/patient_journey/domain/journey_step_id.dart';
import 'package:terapia_esquema/features/patients/data/patients_repository.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/presentation/patient_details_page.dart';
import 'package:terapia_esquema/features/patients/presentation/releases/releases_entry_card.dart';
import 'package:terapia_esquema/features/patients/presentation/releases/releases_page.dart';
import 'package:terapia_esquema/features/patients/presentation/releases/releases_sheets.dart';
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

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _settle(tester, 3);
  await tester.tap(finder);
  await _settle(tester);
}

/// Rola a lista da tela até o cartão aparecer.
Future<Finder> _card(WidgetTester tester, String title) async {
  final text = find.descendant(
      of: find.byType(ReleasesPage), matching: find.text(title));
  await tester.scrollUntilVisible(text, 200,
      scrollable: find
          .descendant(
              of: find.byType(ReleasesPage), matching: find.byType(Scrollable))
          .last);
  await _settle(tester, 3);
  return find.ancestor(of: text, matching: find.byType(ClayCard)).first;
}

Finder _in(Finder scope, String text) =>
    find.descendant(of: scope, matching: find.text(text));

/// Qualquer botão ("byType" não vale para a classe base).
final Finder _anyButton = find.byWidgetPredicate((w) => w is ButtonStyleButton);

Finder get _sheet => find.byType(ReleaseItemsSheet);

/// A linha de um item na folha.
Finder _row(String title) =>
    find.ancestor(of: _in(_sheet, title), matching: find.byType(Row)).first;

Future<void> _openItems(WidgetTester tester, String title) async {
  final card = await _card(tester, title);
  await _tap(tester, _in(card, 'Ver itens'));
  expect(_sheet, findsOneWidget);
}

void main() {
  group('estados', () {
    testWidgets('parte liberada: totais sem filmes e cartões por assunto',
        (tester) async {
      await _pump(tester, _World());
      expect(find.text('O que Marina vê no app'), findsOneWidget);
      // 1 de 3 + 0 de 1 + 1 de 2 + 1 de 2 + 0 de 1.
      expect(find.text('3 de 9'), findsOneWidget);
      expect(find.text('itens liberados, sem contar filmes'), findsOneWidget);
      expect(find.text('Nada liberado ainda'), findsNothing);

      var card = await _card(tester, 'Questionários');
      expect(_in(card, 'Parte liberada'), findsOneWidget);
      expect(_in(card, 'O paciente vê 1 de 3'), findsOneWidget);
      expect(_in(card, 'Trilha › "Questionários"'), findsOneWidget);
      expect(_in(card, 'Ver itens'), findsOneWidget);

      card = await _card(tester, 'Resultados e mapa mental');
      expect(_in(card, 'Nada liberado'), findsOneWidget);
      expect(_in(card, 'Liberar'), findsOneWidget);

      card = await _card(tester, 'Filmes e séries');
      expect(_in(card, 'Indicar ao paciente'), findsOneWidget);
      for (final label in [
        'Nada liberado',
        'Parte liberada',
        'Tudo liberado',
        'Ver itens',
      ]) {
        expect(_in(card, label), findsNothing, reason: label);
      }
      await _tap(tester, _in(card, 'Indicar ao paciente'));
      expect(find.text('catálogo'), findsOneWidget);
    });

    testWidgets('nada liberado', (tester) async {
      await _pump(tester, _World(nothing: true));
      expect(find.text('0 de 9'), findsOneWidget);
      expect(find.text('Nada liberado ainda'), findsOneWidget);
      expect(
          find.text('Marina ainda não vê nenhum destes itens no app (sem '
              'contar filmes). O que você liberar aparece aqui.'),
          findsOneWidget);
      final card = await _card(tester, 'Questionários');
      expect(_in(card, 'Nada liberado'), findsOneWidget);
    });

    testWidgets('tudo liberado: data nos resultados e "Revogar"',
        (tester) async {
      await _pump(tester, _World(everything: true));
      expect(find.text('9 de 9'), findsOneWidget);
      var card = await _card(tester, 'Resultados e mapa mental');
      expect(_in(card, 'Tudo liberado'), findsOneWidget);
      expect(_in(card, 'Liberado em 20/11/2026'), findsOneWidget);
      expect(_in(card, 'Revogar'), findsOneWidget);
      card = await _card(tester, 'Questionários');
      expect(_in(card, 'Tudo liberado'), findsOneWidget);
    });

    testWidgets('módulo fora do plano: sem consulta, sem ação, fora da conta',
        (tester) async {
      final w = _World();
      await _pump(tester, w, blocked: {'questionnaires', 'resources'});
      expect(w.calls, isNot(contains('questionnaires.list')));
      expect(w.calls, isNot(contains('resources.list')));
      // Só infográfico (1 de 2) e perfil (0 de 1).
      expect(find.text('1 de 3'), findsOneWidget);
      for (final title in [
        'Questionários',
        'Resultados e mapa mental',
        'Recursos terapêuticos',
        'Filmes e séries',
      ]) {
        final card = await _card(tester, title);
        expect(_in(card, 'Bloqueado pelo plano da clínica.'), findsOneWidget,
            reason: title);
        expect(find.descendant(of: card, matching: _anyButton), findsNothing,
            reason: title);
      }
    });

    for (final (blocked, total, questionnairesBlocked) in const [
      // Relatórios fora, questionários dentro: 3 de 9 menos os resultados.
      ('reports', '3 de 8', false),
      // O inverso: sem questionários, saem eles (3) e os resultados (1).
      ('questionnaires', '2 de 5', true),
    ]) {
      testWidgets('sem "$blocked" no plano: resultados bloqueados',
          (tester) async {
        final w = _World()..released = true;
        await _pump(tester, w, blocked: {blocked});
        // Resultados liberados antes não entram na conta.
        expect(find.text(total), findsOneWidget);

        var card = await _card(tester, 'Resultados e mapa mental');
        expect(_in(card, 'Bloqueado pelo plano da clínica.'), findsOneWidget);
        // Só resta revogar o que já estava liberado.
        expect(_in(card, 'Revogar'), findsOneWidget);
        for (final text in [
          'Liberar',
          'Ver itens',
          'Tudo liberado',
          'Liberado em 20/11/2026',
        ]) {
          expect(_in(card, text), findsNothing, reason: text);
        }
        expect(find.descendant(of: card, matching: _anyButton), findsOneWidget);
        await _tap(tester, _in(card, 'Resultados e mapa mental'));
        expect(_sheet, findsNothing);

        card = await _card(tester, 'Questionários');
        expect(_in(card, 'Bloqueado pelo plano da clínica.'),
            questionnairesBlocked ? findsOneWidget : findsNothing);
        expect(_in(card, 'Ver itens'),
            questionnairesBlocked ? findsNothing : findsOneWidget);

        // A prévia segue a trilha: só os relatórios fecham os resultados.
        await tester.drag(find.byType(ReleasesPage), const Offset(0, 3000));
        await _settle(tester);
        await _tap(tester, find.text('Ver prévia'));
        expect(
            _in(find.byType(ReleasePreviewSheet),
                'Módulo bloqueado pelo plano da clínica.'),
            findsOneWidget);
        expect(w.calls.where((c) => c.startsWith('results')), isEmpty);
        await _tap(tester, find.byTooltip('Fechar'));

        // Revogar pede a mesma confirmação.
        card = await _card(tester, 'Resultados e mapa mental');
        await _tap(tester, _in(card, 'Revogar'));
        expect(find.text('Revogar liberação?'), findsOneWidget);
        await _tap(tester, find.text('Cancelar'));
        expect(w.calls.where((c) => c.startsWith('results')), isEmpty);
        await _tap(tester, _in(card, 'Revogar'));
        await _tap(tester, find.text('Revogar liberação'));
        expect(w.calls, contains('results p3 false'));
        expect(find.text('Liberação revogada.'), findsOneWidget);

        // Revogado: continua bloqueado, sem botão nenhum, e a conta é a mesma.
        card = await _card(tester, 'Resultados e mapa mental');
        expect(_in(card, 'Bloqueado pelo plano da clínica.'), findsOneWidget);
        expect(find.descendant(of: card, matching: _anyButton), findsNothing);
        await tester.drag(find.byType(ReleasesPage), const Offset(0, 3000));
        await _settle(tester);
        expect(find.text(total), findsOneWidget);
      });
    }

    testWidgets('fora do plano e nunca liberado: sem "Liberar"',
        (tester) async {
      await _pump(tester, _World(), blocked: {'reports'});
      final card = await _card(tester, 'Resultados e mapa mental');
      expect(_in(card, 'Bloqueado pelo plano da clínica.'), findsOneWidget);
      expect(find.descendant(of: card, matching: _anyButton), findsNothing);
    });

    testWidgets('só o resultado fora do plano liberado: sem "Nada liberado"',
        (tester) async {
      await _pump(tester, _World(nothing: true)..released = true,
          blocked: {'reports'});
      expect(find.text('0 de 8'), findsOneWidget);
      expect(find.text('Nada liberado ainda'), findsNothing);
    });

    testWidgets('uma fonte com erro: sem total, sem prévia, tentar de novo',
        (tester) async {
      final w = _World()..failHistory = StateError('sem rede');
      await _pump(tester, w);
      expect(find.text('—'), findsOneWidget);
      expect(find.text('Nada liberado ainda'), findsNothing);
      expect(
          tester
              .widget<ButtonStyleButton>(find.ancestor(
                  of: find.text('Ver prévia'),
                  matching:
                      find.byWidgetPredicate((x) => x is ButtonStyleButton)))
              .onPressed,
          isNull);
      final card = await _card(tester, 'Acontecimentos no infográfico');
      expect(_in(card, 'Não foi possível carregar.'), findsOneWidget);
      w.failHistory = null;
      await _tap(tester, _in(card, 'Tentar de novo'));
      expect(
          _in(await _card(tester, 'Acontecimentos no infográfico'),
              'O paciente vê 1 de 2'),
          findsOneWidget);
    });
  });

  group('questionários', () {
    testWidgets('liberar pede confirmação; cancelar não grava', (tester) async {
      final w = _World();
      await _pump(tester, w);
      await _openItems(tester, 'Questionários');
      expect(_in(_sheet, 'Parte liberada · 1 de 3'), findsOneWidget);
      // Esquemas antes de Apego.
      expect(tester.getTopLeft(_in(_sheet, 'Esquemas')).dy,
          lessThan(tester.getTopLeft(_in(_sheet, 'Apego')).dy));

      await _tap(tester, _in(_row('Fictício B'), 'Liberar'));
      expect(find.text('Liberar “Fictício B”?'), findsOneWidget);
      expect(
          find.text(
              'O paciente passa a ver este questionário e pode responder.'),
          findsOneWidget);
      await _tap(tester, find.text('Cancelar'));
      expect(w.calls.where((c) => c.startsWith('assign')), isEmpty);

      await _tap(tester, _in(_row('Fictício B'), 'Liberar'));
      await _tap(tester, find.text('Confirmar liberação'));
      expect(w.calls, contains('assign p3 q2'));
      expect(_in(_sheet, 'Liberado para o paciente.'), findsOneWidget);
      expect(_in(_sheet, 'Parte liberada · 2 de 3'), findsOneWidget);
      expect(_in(_row('Fictício B'), 'Revogar'), findsOneWidget);
      await _settle(tester, 30);
      expect(find.text('Liberado para o paciente.'), findsNothing);
    });

    testWidgets('revogar também pede confirmação', (tester) async {
      final w = _World();
      await _pump(tester, w);
      await _openItems(tester, 'Questionários');
      await _tap(tester, _in(_row('Fictício A'), 'Revogar'));
      expect(find.text('Revogar liberação?'), findsOneWidget);
      expect(w.calls.where((c) => c.startsWith('cancel')), isEmpty);
      await _tap(tester, find.text('Revogar liberação'));
      expect(w.calls, contains('cancel p3 q1'));
      expect(_in(_sheet, 'Liberação revogada.'), findsOneWidget);
      expect(_in(_sheet, 'Nada liberado · 0 de 3'), findsOneWidget);
    });

    testWidgets('falha ao gravar aparece na folha, nunca como sucesso',
        (tester) async {
      final w = _World()
        ..failAssign = AppException(
            code: AppExceptionCodes.forbidden, message: 'Sem permissão.');
      await _pump(tester, w);
      await _openItems(tester, 'Questionários');
      await _tap(tester, _in(_row('Fictício B'), 'Liberar'));
      await _tap(tester, find.text('Confirmar liberação'));
      expect(w.calls, contains('assign p3 q2'));
      expect(find.text('Liberado para o paciente.'), findsNothing);
      expect(find.byType(ReleaseNoticeBar), findsOneWidget);
      expect(_in(_row('Fictício B'), 'Liberar'), findsOneWidget);
    });

    testWidgets('fechar a folha durante a gravação não quebra', (tester) async {
      final w = _World()..hold = Completer<void>();
      await _pump(tester, w);
      await _openItems(tester, 'Questionários');
      await _tap(tester, _in(_row('Fictício B'), 'Liberar'));
      await tester.tap(find.text('Confirmar liberação'));
      await _settle(tester);
      // Enquanto grava, os outros botões não respondem.
      await tester.tap(_in(_row('Fictício A'), 'Revogar'));
      await _settle(tester);
      expect(find.text('Revogar liberação?'), findsNothing);
      await tester.tap(find.byTooltip('Fechar'));
      await _settle(tester);
      w.hold!.complete();
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(_in(await _card(tester, 'Questionários'), 'O paciente vê 2 de 3'),
          findsOneWidget);
    });
  });

  testWidgets('resultados: a caixa acende o botão; revogar não pede caixa',
      (tester) async {
    final w = _World();
    await _pump(tester, w);
    var card = await _card(tester, 'Resultados e mapa mental');
    await _tap(tester, _in(card, 'Liberar'));
    expect(find.text('Liberar resultados?'), findsOneWidget);
    ButtonStyleButton confirm() => tester.widget<ButtonStyleButton>(find
        .ancestor(
            of: find.text('Confirmar liberação'),
            matching: find.byWidgetPredicate((x) => x is ButtonStyleButton))
        .first);
    expect(confirm().onPressed, isNull);
    await _tap(
        tester,
        find.text('Confirmo que revisei as ativações do perfil esquemático '
            'deste paciente.'));
    expect(confirm().onPressed, isNotNull);
    await _tap(tester, find.text('Confirmar liberação'));
    expect(w.calls, contains('results p3 true'));
    expect(find.text('Resultados liberados para o paciente.'), findsOneWidget);
    await _settle(tester, 50);

    card = await _card(tester, 'Resultados e mapa mental');
    await _tap(tester, _in(card, 'Revogar'));
    expect(find.byType(CheckboxListTile), findsNothing);
    await _tap(tester, find.text('Revogar liberação'));
    expect(w.calls, contains('results p3 false'));
    expect(find.text('Liberação revogada.'), findsOneWidget);
  });

  testWidgets('recursos: libera pelo recurso e revoga pela liberação',
      (tester) async {
    final w = _World();
    await _pump(tester, w);
    await _openItems(tester, 'Recursos terapêuticos');
    expect(_in(_sheet, 'Artigo · Revogado anteriormente'), findsOneWidget);
    await _tap(tester, _in(_row('Leitura fictícia'), 'Liberar'));
    expect(find.text('Liberar recurso'), findsOneWidget);
    expect(
        find.text(
            'O paciente passa a ver “Leitura fictícia” em “Meus recursos”.'),
        findsOneWidget);
    await _tap(tester, find.text('Confirmar liberação'));
    expect(w.calls, contains('release p3 r2'));

    await _tap(tester, _in(_row('Material fictício'), 'Revogar'));
    expect(
        find.text(
            'O paciente não verá mais este recurso até uma nova liberação.'),
        findsOneWidget);
    await _tap(tester, find.text('Revogar liberação'));
    expect(w.calls, contains('revoke acc-r1'));
    expect(find.textContaining('Bloquear'), findsNothing);
  });

  testWidgets('perfil: um só resolve no cartão', (tester) async {
    final w = _World();
    await _pump(tester, w);
    var card = await _card(tester, 'Perfil de personalidade');
    await _tap(tester, _in(card, 'Liberar'));
    expect(find.text('Compartilhar perfil com o paciente'), findsOneWidget);
    await _tap(tester, find.text('Confirmar liberação'));
    expect(w.calls, contains('share a1 true'));
    await _settle(tester, 50);
    card = await _card(tester, 'Perfil de personalidade');
    await _tap(tester, _in(card, 'Revogar'));
    await _tap(tester, find.text('Revogar liberação'));
    expect(w.calls, contains('share a1 false'));
  });

  testWidgets('infográfico: só abre o editor de sempre, sem liberar na folha',
      (tester) async {
    final w = _World();
    await _pump(tester, w);
    await _openItems(tester, 'Acontecimentos no infográfico');
    expect(_in(_sheet, 'Liberar'), findsNothing);
    expect(_in(_sheet, 'Revogar'), findsNothing);
    expect(_in(_sheet, 'Abrir'), findsNWidgets(2));
    expect(_in(_sheet, '8 anos'), findsOneWidget);
    expect(_in(_sheet, 'Liberado'), findsOneWidget);
    await _tap(tester, _in(_row('Acontecimento fictício 2'), 'Abrir'));
    expect(find.text('Mostrar ao paciente'), findsOneWidget);
    expect(w.calls.where((c) => c.startsWith('assign')), isEmpty);
    expect(tester.takeException(), isNull);
  });

  group('prévia', () {
    Finder preview() => find.byType(ReleasePreviewSheet);

    testWidgets('mostra o lado do paciente', (tester) async {
      await _pump(tester, _World());
      await _tap(tester, find.text('Ver prévia'));
      for (final text in [
        'Prévia · ambiente do paciente',
        'Como Marina vê',
        '0 de 1 instrumento(s) concluído(s).',
        '1 recurso(s) liberado(s).',
        'Esta prévia não mostra filmes.',
        '1 acontecimento(s) no infográfico.',
        'O cartão não aparece no início.',
      ]) {
        expect(_in(preview(), text), findsOneWidget, reason: text);
      }
      // Resultados e mapa mental aguardam a liberação.
      expect(_in(preview(), 'Aguardando a liberação do seu psicólogo.'),
          findsNWidgets(2));
      await _tap(tester, find.byTooltip('Fechar'));
      expect(preview(), findsNothing);
    });

    for (final (reports, released) in const [
      (true, true),
      (true, false),
      (false, true),
      (false, false),
    ]) {
      testWidgets(
          'resultados × mapa mental: relatórios '
          '${reports ? 'no plano' : 'bloqueados'}, '
          '${released ? 'liberado' : 'não liberado'}', (tester) async {
        await _pump(tester, _World()..released = released,
            blocked: {if (!reports) 'reports'});
        await _tap(tester, find.text('Ver prévia'));

        void line(String title, String text, {required bool visible}) {
          final row = find
              .ancestor(
                  of: _in(preview(), title),
                  matching: find.byType(MergeSemantics))
              .first;
          expect(_in(row, text), findsOneWidget, reason: title);
          expect(
              find.descendant(
                  of: row,
                  matching: find.byIcon(visible
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined)),
              findsOneWidget,
              reason: title);
        }

        const waiting = 'Aguardando a liberação do seu psicólogo.';
        const locked = 'Módulo bloqueado pelo plano da clínica.';
        line(
            'Resultados dos questionários',
            !reports
                ? locked
                : released
                    ? 'Resultados dos questionários disponíveis.'
                    : waiting,
            visible: reports && released);
        // O mapa mental não depende do plano.
        line('Mapa mental', released ? 'Mapa mental disponível.' : waiting,
            visible: released);

        // E a regra é a da trilha, não uma cópia.
        final trail = buildPatientJourneySteps(null,
            entitlements: _without({if (!reports) 'reports'}),
            resultsReleased: released);
        bool open(JourneyStepId id) =>
            trail.firstWhere((s) => s.id == id).availability !=
            JourneyStepAvailability.blocked;
        expect(open(JourneyStepId.results), reports && released);
        expect(open(JourneyStepId.mentalMap), released);
      });
    }

    testWidgets('nada liberado e resultados fora do plano', (tester) async {
      await _pump(tester, _World(nothing: true), blocked: {'reports'});
      await _tap(tester, find.text('Ver prévia'));
      expect(_in(preview(), 'Nenhum instrumento foi liberado para você.'),
          findsOneWidget);
      expect(_in(preview(), 'Nenhum recurso liberado para você ainda.'),
          findsOneWidget);
      // Sem relatórios no plano, o paciente não vê resultados.
      expect(_in(preview(), 'Módulo bloqueado pelo plano da clínica.'),
          findsOneWidget);
    });
  });

  group('ficha', () {
    testWidgets('cartão logo abaixo dos dados abre a tela', (tester) async {
      await _pump(tester, _World(), location: '/psychologist/patients/$_id');
      final card = find.byType(ReleasesEntryCard);
      expect(card, findsOneWidget);
      expect(_in(card, 'Liberações'), findsOneWidget);
      expect(
          _in(card, 'O que Marina já vê no app (sem filmes)'), findsOneWidget);
      expect(_in(card, '3 de 9'), findsOneWidget);
      expect(tester.getTopLeft(card).dy,
          lessThan(tester.getTopLeft(find.text('Resumo do paciente')).dy));
      await _tap(tester, card);
      expect(find.byType(ReleasesPage), findsOneWidget);
      expect(_router.canPop(), isTrue);
    });

    testWidgets('a rota existe no roteador do app', (tester) async {
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      late GoRouter router;
      final w = _World();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          authControllerProvider.overrideWith((ref) => _Auth(_psi)),
          // Já aceitou os Termos: o portão não entra neste teste.
          legalConsentProvider.overrideWith((ref, id) => true),
          questionnairesRepositoryProvider
              .overrideWithValue(_Questionnaires(w)),
          therapyResourcesRepositoryProvider.overrideWithValue(_Resources(w)),
          patientHistoryRepositoryProvider.overrideWithValue(_History(w)),
          personalityAssessmentRepositoryProvider
              .overrideWithValue(_Personality(w)),
          patientDetailProvider.overrideWith((ref, id) async => w.patient),
          patientsDataCompletionProvider.overrideWith((ref) async => {}),
        ],
        child: Consumer(builder: (context, ref, _) {
          router = ref.watch(appRouterProvider);
          return MaterialApp.router(routerConfig: router);
        }),
      ));
      await _settle(tester);
      router.go(_route);
      await _settle(tester);
      expect(find.byType(ReleasesPage), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  });

  for (final size in const [Size(360, 800), Size(412, 915)]) {
    testWidgets('sem estouro em ${size.width.toInt()} com texto 1,3',
        (tester) async {
      final w = _World();
      final original = FlutterError.onError;
      final onFile = <String>[];
      FlutterError.onError = (d) => onFile.add(d.toString());
      await _pump(tester, w,
          size: size, textScale: 1.3, location: '/psychologist/patients/$_id');
      FlutterError.onError = original;
      // Em 360 o título "Resumo do paciente" já estourava antes desta tela
      // (_SummaryHeading, intocado); nada pode vir dos arquivos novos.
      expect(onFile.where((e) => e.contains('releases/')), isEmpty);
      expect(onFile.length, size.width == 360 ? 1 : 0, reason: '$onFile');
      for (final error in onFile) {
        expect(error, contains('overflowed by 30 pixels on the right'));
        expect(error, contains('patient_details_page.dart'));
      }
      await _tap(tester, find.byType(ReleasesEntryCard));
      for (final title in [
        'Questionários',
        'Resultados e mapa mental',
        'Recursos terapêuticos',
        'Filmes e séries',
        'Acontecimentos no infográfico',
        'Perfil de personalidade',
      ]) {
        await _card(tester, title);
        expect(tester.takeException(), isNull, reason: title);
      }
      final card = await _card(tester, 'Perfil de personalidade');
      await _tap(tester, _in(card, 'Liberar'));
      expect(tester.takeException(), isNull, reason: 'confirmação');
      await _tap(tester, find.text('Cancelar'));
      await tester.drag(find.byType(ReleasesPage), const Offset(0, 3000));
      await _settle(tester);
      await _tap(tester, find.text('Ver prévia'));
      expect(tester.takeException(), isNull, reason: 'prévia');
      await _tap(tester, find.byTooltip('Fechar'));
      for (final title in [
        'Questionários',
        'Recursos terapêuticos',
        'Acontecimentos no infográfico',
      ]) {
        await _openItems(tester, title);
        expect(tester.takeException(), isNull, reason: 'folha $title');
        await _tap(tester, find.byTooltip('Fechar'));
      }
    });
  }
}

class _Auth extends AuthController {
  _Auth(UserProfile profile) : super(_Ref()) {
    state = AsyncValue<UserProfile?>.data(profile);
  }

  @override
  Future<void> loadProfile() async {}
}

class _Ref implements Ref {
  @override
  ProviderSubscription<T> listen<T>(
    ProviderListenable<T> provider,
    void Function(T? previous, T next) listener, {
    void Function(Object error, StackTrace stackTrace)? onError,
    bool? fireImmediately,
  }) =>
      _Sub<T>();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sub<T> implements ProviderSubscription<T> {
  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
