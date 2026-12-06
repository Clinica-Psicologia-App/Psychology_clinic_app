// Etapa 1.4, "toques sem saída" (dados fictícios): etapa bloqueada com o
// motivo, a "Biblioteca" do paciente, o chip de liberação com confirmação,
// "Liberar para paciente" abrindo Liberações e a tela "Liberar recurso".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/errors/app_exception.dart';
import 'package:terapia_esquema/core/router/app_router.dart';
import 'package:terapia_esquema/features/auth/presentation/role_home_shell.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/clinic_entitlements/domain/clinic_feature_entitlement.dart';
import 'package:terapia_esquema/features/clinic_entitlements/providers/clinic_entitlements_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/legal/providers/legal_consent_providers.dart';
import 'package:terapia_esquema/features/patient_check_ins/domain/patient_check_in.dart';
import 'package:terapia_esquema/features/patient_check_ins/providers/patient_check_ins_providers.dart';
import 'package:terapia_esquema/features/patient_invitations/providers/patient_invitations_providers.dart';
import 'package:terapia_esquema/features/patient_journey/domain/journey_step.dart';
import 'package:terapia_esquema/features/patient_journey/domain/journey_step_id.dart';
import 'package:terapia_esquema/features/patient_journey/domain/patient_journey_progress.dart';
import 'package:terapia_esquema/features/patient_journey/presentation/patient_journey_route_helpers.dart';
import 'package:terapia_esquema/features/patient_journey/presentation/widgets/journey_trail.dart';
import 'package:terapia_esquema/features/patient_journey/providers/patient_journey_providers.dart';
import 'package:terapia_esquema/features/patient_library/presentation/patient_library_hub_page.dart';
import 'package:terapia_esquema/features/patient_library/presentation/patient_library_page.dart';
import 'package:terapia_esquema/features/patient_library/presentation/patient_library_routes.dart';
import 'package:terapia_esquema/features/patient_library/providers/patient_library_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/domain/psychologist_alert.dart';
import 'package:terapia_esquema/features/patients/presentation/patient_picker_page.dart';
import 'package:terapia_esquema/features/patients/presentation/patient_routes.dart';
import 'package:terapia_esquema/features/patients/presentation/releases/releases_page.dart';
import 'package:terapia_esquema/features/patients/presentation/releases/releases_sheets.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';
import 'package:terapia_esquema/features/questionnaires/data/questionnaires_repository.dart';
import 'package:terapia_esquema/features/questionnaires/domain/questionnaire.dart';
import 'package:terapia_esquema/features/questionnaires/domain/questionnaire_patient_status.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/questionnaire_routes.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/questionnaires_page.dart';
import 'package:terapia_esquema/features/questionnaires/providers/questionnaires_providers.dart';
import 'package:terapia_esquema/features/results/domain/patient_response_summary.dart';
import 'package:terapia_esquema/features/results/providers/results_providers.dart';
import 'package:terapia_esquema/features/therapy_goals/domain/therapy_goal.dart';
import 'package:terapia_esquema/features/therapy_goals/providers/therapy_goals_providers.dart';
import 'package:terapia_esquema/features/therapy_resources/data/therapy_resources_repository.dart';
import 'package:terapia_esquema/features/therapy_resources/domain/patient_resource_access.dart';
import 'package:terapia_esquema/features/therapy_resources/domain/therapy_resource.dart';
import 'package:terapia_esquema/features/therapy_resources/domain/therapy_resource_type.dart';
import 'package:terapia_esquema/features/therapy_resources/presentation/assign_resource_to_patient_page.dart';
import 'package:terapia_esquema/features/therapy_resources/presentation/patient_resources_page.dart';
import 'package:terapia_esquema/features/therapy_resources/presentation/therapy_resource_route_helpers.dart';
import 'package:terapia_esquema/features/therapy_resources/providers/therapy_resources_providers.dart';

import 'psychologist_desktop_fixtures.dart';

const _phone = Size(412, 915);
const _p = 'p3';
const _marina = Patient(id: _p, fullName: 'Marina Exemplo', isActive: true);
const _patientProfile = UserProfile(
  id: 'pac-1',
  clinicId: 'c1',
  role: ProfileRole.patient,
  fullName: 'Marina Exemplo',
  email: 'usuario3@example.com',
  isActive: true,
);

const _oldMessage = 'Funcionalidade prevista para próxima versão.';

late GoRouter _router;

String _location() =>
    _router.routerDelegate.currentConfiguration.last.matchedLocation;

Future<void> _settle(WidgetTester tester, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _settle(tester, 3);
  await tester.tap(finder);
  await _settle(tester);
}

void _start(WidgetTester tester, [Size size = _phone]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    for (final id in const [
      'tour_esquemas_paciente',
      'tour_esquemas_entrada',
      'tour_ficha_paciente',
      'tour_home_paciente',
      'tour_home_psicologo',
      'tour_pacientes',
    ])
      'coach_seen_$id': true,
  });
}

Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

// ── Paciente fictícia ───────────────────────────────────────────────────────

class _Resources extends MyReleasedResourcesNotifier {
  @override
  Future<List<PatientResourceAccess>> build() async => [];
}

class _Goals extends MyTherapyGoalsNotifier {
  @override
  Future<List<TherapyGoal>> build() async => [];
}

class _CheckIns extends MyPatientCheckInsNotifier {
  @override
  Future<List<PatientCheckIn>> build() async => [];
}

class _Results extends PatientResultsListNotifier {
  @override
  Future<List<PatientResponseSummary>> build(PatientResultsContext arg) async =>
      [];
}

/// Nenhum questionário, resultados não liberados.
List<JourneyStep> _steps(
        {ClinicFeatureEntitlements plan = ClinicFeatureEntitlements.empty,
        bool released = false,
        int questionnaires = 0}) =>
    buildPatientJourneySteps(
      PatientJourneyProgress(
        activeQuestionnaireCount: questionnaires,
        completedQuestionnaireCount: 0,
        hasMonitorToday: false,
        releasedResourceCount: 2,
        completedResourceCount: 0,
        activeTherapyGoalCount: 0,
        completedTherapyGoalCount: 0,
        totalProblemCount: 0,
        openProblemCount: 0,
        hasCheckInToday: false,
        timelineEventCount: 0,
        genogramPeopleCount: 0,
        genogramRelationshipCount: 0,
        checkInCount: 0,
        dailyMonitorCount: 0,
        hasYsqStructuredResult: false,
        hasYamiStructuredResult: false,
      ),
      entitlements: plan,
      resultsReleased: released,
    );

Future<void> _pumpPatient(
  WidgetTester tester,
  String location, {
  List<JourneyStep>? steps,
}) async {
  _start(tester);
  _router = GoRouter(initialLocation: location, routes: [
    GoRoute(
      path: '/patient',
      builder: (_, __) => const RoleHomeShell(
        title: 'EsquemaCore',
        subtitle: 'Sua jornada terapêutica',
        role: ProfileRole.patient,
      ),
      routes: [
        ...patientJourneyRoutes(),
        ...patientTherapyResourceRoutes(),
        ...patientLibraryRoutes(),
      ],
    ),
  ]);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(psiApp(
    _router,
    profile: _patientProfile,
    overrides: [
      myPatientIdProvider.overrideWith((ref) async => _p),
      patientDetailProvider.overrideWith((ref, id) async => _marina),
      patientJourneyStepsProvider
          .overrideWith((ref) async => steps ?? _steps()),
      myLibraryContentProvider.overrideWith((ref) async => null),
      myReleasedResourcesProvider.overrideWith(_Resources.new),
      questionnairePatientIdProvider.overrideWith((ref, ctx) async => _p),
      questionnairesListProvider.overrideWith((ref, ctx) async => []),
      questionnairePatientStatusProvider.overrideWith((ref, id) async => {}),
      todayCheckInProvider.overrideWith((ref) async => null),
      myTherapyGoalsProvider.overrideWith(_Goals.new),
      myPatientCheckInsProvider.overrideWith(_CheckIns.new),
      patientResultsListProvider.overrideWith(_Results.new),
    ],
  ));
  await _settle(tester);
}

// ── Psicóloga ───────────────────────────────────────────────────────────────

class _Questionnaires implements QuestionnairesRepository {
  final assigned = <String>{'q1'};
  final calls = <String>[];
  Object? fail;

  @override
  Future<List<Questionnaire>> listVisibleQuestionnaires({
    required ProfileRole role,
    required String patientId,
  }) async =>
      const [
        Questionnaire(
            id: 'q1', code: 'FICT_A', name: 'Fictício A', isActive: true),
        Questionnaire(
            id: 'q2', code: 'FICT_B', name: 'Fictício B', isActive: true),
      ];

  @override
  Future<Set<String>> listActiveAssignmentQuestionnaireIds(
          String patientId) async =>
      {...assigned};

  @override
  Future<Map<String, QuestionnairePatientStatus>> getPatientResponseStatuses(
          String patientId) async =>
      {};

  @override
  Future<void> assignQuestionnaire({
    required String patientId,
    required String questionnaireId,
    String? message,
  }) async {
    calls.add('assign $questionnaireId');
    if (fail != null) throw fail!;
    assigned.add(questionnaireId);
  }

  @override
  Future<void> cancelPatientAssignment({
    required String patientId,
    required String questionnaireId,
  }) async {
    calls.add('cancel $questionnaireId');
    if (fail != null) throw fail!;
    assigned.remove(questionnaireId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends AuthController {
  _Auth() : super(_Ref()) {
    state = const AsyncValue.data(psiProfile);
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

class _Patients extends PatientsListNotifier {
  @override
  Future<List<Patient>> build() async => [_marina];
}

class _Invitations extends PatientInvitationsListNotifier {
  @override
  Future<List<Never>> build() async => [];
}

/// O app com o roteador de verdade e a psicóloga logada.
Future<void> _pumpApp(
  WidgetTester tester,
  _Questionnaires repo, {
  Size size = _phone,
  ClinicFeatureEntitlements plan = ClinicFeatureEntitlements.empty,
}) async {
  _start(tester, size);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authControllerProvider.overrideWith((ref) => _Auth()),
      // Já aceitou os Termos: o portão não entra neste teste.
      legalConsentProvider.overrideWith((ref, id) => true),
      patientsListProvider.overrideWith(_Patients.new),
      patientInvitationsListProvider.overrideWith(_Invitations.new),
      psychologistAlertsProvider
          .overrideWith((ref) async => <PsychologistAlert>[]),
      patientsDataCompletionProvider.overrideWith((ref) async => {}),
      patientsPendingResultsReleaseProvider.overrideWith((ref) async => {}),
      psychologistQuestionnairesProvider
          .overrideWith((ref) async => psiCatalog()),
      currentClinicEntitlementsProvider.overrideWith((ref) async => plan),
      patientDetailProvider.overrideWith((ref, id) async => _marina),
      patientVitalsProvider.overrideWith((ref, id) async => psiVitals),
      questionnairesRepositoryProvider.overrideWithValue(repo),
      questionnairePatientIdProvider.overrideWith((ref, ctx) async => _p),
    ],
    child: Consumer(builder: (context, ref, _) {
      _router = ref.watch(appRouterProvider);
      return MaterialApp.router(routerConfig: _router);
    }),
  ));
  await _settle(tester);
}

Future<void> _pickMarina(WidgetTester tester) async {
  _router.go(QuestionnaireRoutes.psychologistCatalog);
  await _settle(tester);
  await _tap(tester, find.text('Liberar para paciente'));
  expect(find.byType(PatientPickerPage), findsOneWidget);
  await _tap(tester, find.text('Marina Exemplo'));
}

Future<void> _pumpStaffTab(WidgetTester tester, _Questionnaires repo) async {
  _start(tester);
  _router = GoRouter(initialLocation: '/x', routes: [
    GoRoute(
      path: '/x',
      builder: (_, __) => const QuestionnairesPage(
          role: ProfileRole.psychologist, patientId: _p),
    ),
  ]);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(psiApp(_router, overrides: [
    patientDetailProvider.overrideWith((ref, id) async => _marina),
    questionnairesRepositoryProvider.overrideWithValue(repo),
    questionnairePatientIdProvider.overrideWith((ref, ctx) async => _p),
  ]));
  await _settle(tester);
  await _tap(tester, find.text('Esquemas').last);
}

// ── Recurso ─────────────────────────────────────────────────────────────────

class _ResourcesRepo implements TherapyResourcesRepository {
  int reads = 0;
  final calls = <String>[];

  @override
  Future<TherapyResource?> getResourceById(String id) async {
    reads++;
    // Como uma resposta de rede.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return const TherapyResource(
        id: 'r1',
        title: 'Material fictício de respiração',
        type: TherapyResourceType.other,
        isActive: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _lock =
    find.byWidgetPredicate((w) => w is Icon && w.semanticLabel == 'Bloqueado');

void main() {
  group('caso 1: etapa bloqueada', () {
    testWidgets('mostra o motivo da própria etapa e volta à trilha',
        (tester) async {
      for (final (route, reason) in const [
        ('questionnaires', 'Nenhum instrumento foi liberado para você.'),
        ('results', 'Aguardando a liberação do seu psicólogo.'),
        ('mentalMap', 'Aguardando a liberação do seu psicólogo.'),
      ]) {
        await _pumpPatient(tester, '/patient/journey/upcoming/$route');
        expect(find.text(reason), findsOneWidget, reason: route);
        expect(find.text(_oldMessage), findsNothing);
        expect(find.byIcon(Icons.construction_outlined), findsNothing);
        expect(_lock, findsOneWidget, reason: route);
        await _tap(tester, find.text('Voltar à trilha'));
        expect(_location(), '/patient/journey', reason: route);
        expect(tester.takeException(), isNull);
      }
      await _end(tester);
    });

    testWidgets('fora do plano: o motivo do plano', (tester) async {
      final steps = _steps(plan: psiBlocked);
      await _pumpPatient(
          tester, '/patient/journey/upcoming/${JourneyStepId.library.routeKey}',
          steps: steps);
      expect(
          find.text('Módulo bloqueado pelo plano da clínica.'), findsOneWidget);
      await _end(tester);
    });

    testWidgets('o nó de apoio bloqueado tem cadeado', (tester) async {
      _start(tester, const Size(390, 2400));
      Future<void> pump(List<JourneyStep> steps) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: JourneyTrail(steps: steps, onStepTap: (_) {})),
        ));
        await _settle(tester);
      }

      await pump(_steps(plan: psiBlocked, released: true, questionnaires: 1));
      final node = find.byIcon(Icons.menu_book_outlined);
      await tester.ensureVisible(node.first);
      await _settle(tester, 3);
      expect(_lock, findsOneWidget);
      expect((tester.getCenter(_lock) - tester.getCenter(node.first)).distance,
          lessThan(40));
      await pump(_steps(released: true, questionnaires: 1));
      expect(_lock, findsNothing);
      await _end(tester);
    });
  });

  group('caso 2: a Biblioteca do paciente', () {
    for (final (from, location) in const [
      ('cartão do início', '/patient'),
      ('"Biblioteca terapêutica" da trilha', '/patient/journey'),
    ]) {
      testWidgets('$from abre as duas entradas', (tester) async {
        await _pumpPatient(tester, location);
        final target = location == '/patient'
            ? find.text('Biblioteca')
            : find.byIcon(Icons.menu_book_outlined);
        // A tela é preguiçosa: rola até o alvo existir.
        for (var i = 0; i < 40 && target.evaluate().isEmpty; i++) {
          await tester.drag(
              find.byType(Scrollable).last, const Offset(0, -200));
          await _settle(tester, 3);
        }
        await _tap(tester, target.first);
        expect(_location(), PatientLibraryRoutes.hub);
        expect(find.byType(PatientLibraryHubPage), findsOneWidget);

        await _tap(tester, find.text('Meus recursos'));
        expect(find.byType(PatientResourcesPage), findsOneWidget);
        _router.pop();
        await _settle(tester);
        await _tap(tester, find.text('Filmes e séries'));
        expect(find.byType(PatientLibraryPage), findsOneWidget);
        _router.pop();
        await _settle(tester);
        expect(_location(), PatientLibraryRoutes.hub);
        expect(tester.takeException(), isNull);
        await _end(tester);
      });
    }
  });

  group('caso 3: chip de liberação', () {
    testWidgets('revogar e liberar pedem confirmação', (tester) async {
      final repo = _Questionnaires();
      await _pumpStaffTab(tester, repo);

      await _tap(tester, find.text('Cancelar o envio'));
      expect(find.text('Revogar liberação?'), findsOneWidget);
      expect(repo.calls, isEmpty);
      await _tap(tester, find.text('Cancelar'));
      expect(repo.calls, isEmpty);
      expect(find.text('Cancelar o envio'), findsOneWidget);

      await _tap(tester, find.text('Cancelar o envio'));
      await _tap(tester, find.text('Revogar liberação'));
      expect(repo.calls, ['cancel q1']);
      expect(find.text('Liberação revogada.'), findsOneWidget);
      expect(find.text('Cancelar o envio'), findsNothing);
      await _settle(tester, 50);

      await _tap(tester, find.text('Enviar para a paciente responder').first);
      expect(find.text('Liberar “Fictício A”?'), findsOneWidget);
      expect(repo.calls, ['cancel q1']);
      await _tap(tester, find.text('Confirmar liberação'));
      expect(repo.calls, ['cancel q1', 'assign q1']);
      expect(find.text('Liberado para o paciente.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _end(tester);
    });

    testWidgets('a falha aparece, nunca como sucesso', (tester) async {
      final repo = _Questionnaires()
        ..fail = AppException(
            code: AppExceptionCodes.unknown,
            message: 'Falha fictícia ao gravar.');
      await _pumpStaffTab(tester, repo);
      await _tap(tester, find.text('Cancelar o envio'));
      await _tap(tester, find.text('Revogar liberação'));
      expect(repo.calls, ['cancel q1']);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Liberação revogada.'), findsNothing);
      expect(
          find.descendant(
              of: find.byType(SnackBar),
              matching: find.text('Falha fictícia ao gravar.')),
          findsOneWidget);
      expect(find.text('Cancelar o envio'), findsOneWidget);
      await _end(tester);
    });

    testWidgets('a falha ao liberar aparece e o item segue não liberado',
        (tester) async {
      final repo = _Questionnaires()
        ..fail = AppException(
            code: AppExceptionCodes.unknown,
            message: 'Falha fictícia ao gravar.');
      await _pumpStaffTab(tester, repo);
      // Só o Fictício B está por liberar.
      expect(find.text('Enviar para a paciente responder'), findsOneWidget);
      await _tap(tester, find.text('Enviar para a paciente responder'));
      expect(find.text('Liberar “Fictício B”?'), findsOneWidget);
      expect(repo.calls, isEmpty);
      await _tap(tester, find.text('Confirmar liberação'));
      expect(repo.calls, ['assign q2']);
      expect(
          find.descendant(
              of: find.byType(SnackBar),
              matching: find.text('Falha fictícia ao gravar.')),
          findsOneWidget);
      expect(find.text('Liberado para o paciente.'), findsNothing);
      // Continua "não liberado": o botão "Liberar", sem carregando.
      expect(repo.assigned, {'q1'});
      expect(find.text('Enviar para a paciente responder'), findsOneWidget);
      expect(find.text('Cancelar o envio'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      // E dá para tentar de novo.
      await _tap(tester, find.text('Enviar para a paciente responder'));
      expect(find.text('Liberar “Fictício B”?'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _end(tester);
    });
  });

  group('caso 4: "Liberar para paciente"', () {
    testWidgets('abre Liberações com a folha Questionários', (tester) async {
      final repo = _Questionnaires();
      await _pumpApp(tester, repo);
      await _pickMarina(tester);
      expect(find.byType(ReleasesPage), findsOneWidget);
      final sheet = find.byType(ReleaseItemsSheet);
      expect(sheet, findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('Questionários')),
          findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('Fictício B')),
          findsOneWidget);
      expect(repo.calls, isEmpty);

      // Voltar fecha a folha e, depois, a tela; não reabre sozinha.
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(sheet, findsNothing);
      expect(find.byType(ReleasesPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.byType(ReleasesPage), findsNothing);
      expect(find.byType(PatientPickerPage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _end(tester);
    });

    testWidgets('sem questionários no plano: a tela mostra o bloqueio',
        (tester) async {
      await _pumpApp(tester, _Questionnaires(), plan: psiBlocked);
      _router.go(PatientRoutes.releasesWithQuestionnaires(
          ProfileRole.psychologist, _p));
      await _settle(tester);
      expect(find.byType(ReleasesPage), findsOneWidget);
      expect(find.byType(ReleaseItemsSheet), findsNothing);
      await _end(tester);
    });

    testWidgets('a ficha continua abrindo Liberações sem folha',
        (tester) async {
      await _pumpApp(tester, _Questionnaires());
      _router.go(PatientRoutes.releases(ProfileRole.psychologist, _p));
      await _settle(tester);
      expect(find.byType(ReleasesPage), findsOneWidget);
      expect(find.byType(ReleaseItemsSheet), findsNothing);
      await _end(tester);
    });

    testWidgets('a partir de 768 px segue como era', (tester) async {
      await _pumpApp(tester, _Questionnaires(), size: const Size(1366, 900));
      await _pickMarina(tester);
      expect(find.byType(QuestionnairesPage), findsOneWidget);
      expect(find.byType(ReleasesPage), findsNothing);
      await _end(tester);
    });
  });

  group('extra E1: "Liberar recurso"', () {
    testWidgets('lê o recurso uma vez e mostra a confirmação', (tester) async {
      _start(tester);
      final repo = _ResourcesRepo();
      _router = GoRouter(initialLocation: '/x', routes: [
        GoRoute(
          path: '/x',
          builder: (_, __) => const AssignResourceToPatientPage(
              role: ProfileRole.psychologist, patientId: _p, resourceId: 'r1'),
        ),
      ]);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(psiApp(_router, overrides: [
        patientDetailProvider.overrideWith((ref, id) async => _marina),
        therapyResourcesRepositoryProvider.overrideWithValue(repo),
      ]));
      await _settle(tester, 30);
      expect(repo.reads, 1);
      expect(find.text('Confirmar liberação'), findsOneWidget);
      expect(find.text('Material fictício de respiração'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _end(tester);
    });
  });
}
