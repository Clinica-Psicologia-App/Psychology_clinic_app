// Lote D (pré-APK 1.0.1+19), dados fictícios:
// 6. a trilha da paciente respeita o plano da clínica;
// 7. "Check-in hoje" na lista Pacientes só com check-in recente (< 24 h);
// 8. "Convidar paciente" na ficha sem acesso: o convite não leva a ficha.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/clinic_entitlements/domain/clinic_feature_entitlement.dart';
import 'package:terapia_esquema/features/clinic_entitlements/providers/clinic_entitlements_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/patient_invitations/data/patient_invitations_repository.dart';
import 'package:terapia_esquema/features/patient_invitations/domain/create_patient_invitation_request.dart';
import 'package:terapia_esquema/features/patient_invitations/domain/created_patient_invitation.dart';
import 'package:terapia_esquema/features/patient_invitations/providers/patient_invitations_providers.dart';
import 'package:terapia_esquema/features/patient_journey/domain/journey_step.dart';
import 'package:terapia_esquema/features/patient_journey/domain/journey_step_availability.dart';
import 'package:terapia_esquema/features/patient_journey/domain/journey_step_id.dart';
import 'package:terapia_esquema/features/patient_journey/domain/patient_journey_progress.dart';
import 'package:terapia_esquema/features/patient_journey/presentation/patient_journey_page.dart';
import 'package:terapia_esquema/features/patient_journey/presentation/widgets/journey_trail.dart';
import 'package:terapia_esquema/features/patient_journey/providers/patient_journey_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/domain/psychologist_alert.dart';
import 'package:terapia_esquema/features/patients/presentation/patient_details_page.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';

import 'psychologist_desktop_fixtures.dart';

const _phone = Size(390, 844);
const _desktop = Size(1280, 900);
const _patients = '/psychologist/patients';

const _patientProfile = UserProfile(
  id: 'pac-1',
  clinicId: 'c1',
  role: ProfileRole.patient,
  fullName: 'Marina Exemplo',
  email: 'usuario3@example.com',
  isActive: true,
);

const _progress = PatientJourneyProgress(
  activeQuestionnaireCount: 2,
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
);

const _released = Patient(id: 'p3', fullName: 'Marina Exemplo', isActive: true);

const _planLocked = 'Módulo bloqueado pelo plano da clínica.';
const _planUnknown =
    'Indisponível no momento. Puxe a trilha para atualizar.';
const _gated = [
  JourneyStepId.questionnaires,
  JourneyStepId.library,
  JourneyStepId.results,
];

JourneyStep _step(List<JourneyStep> steps, JourneyStepId id) =>
    steps.firstWhere((s) => s.id == id);

class _Auth extends StateNotifier<AsyncValue<UserProfile?>>
    implements AuthController {
  _Auth(UserProfile? profile) : super(AsyncValue.data(profile));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A trilha ligada ao plano de [plan]; [profile] nulo = perfil ainda sem dado.
ProviderContainer _journey(
  Future<ClinicFeatureEntitlements> Function() plan, {
  UserProfile? profile = _patientProfile,
}) {
  final container = ProviderContainer(overrides: [
    authControllerProvider.overrideWith((ref) => _Auth(profile)),
    patientJourneyProgressProvider.overrideWith((ref) async => _progress),
    myPatientProvider.overrideWith((ref) async => Patient(
          id: _released.id,
          fullName: _released.fullName,
          isActive: true,
          resultsReleasedAt: DateTime(2026, 1, 1),
        )),
    currentClinicEntitlementsProvider.overrideWith((ref) => plan()),
  ]);
  addTearDown(container.dispose);
  container.listen(patientJourneyStepsProvider, (_, __) {});
  return container;
}

/// Os passos depois que o plano terminou de carregar (bem ou mal).
Future<List<JourneyStep>> _load(ProviderContainer container) async {
  try {
    await container.read(currentClinicEntitlementsProvider.future);
  } catch (_) {
    // O erro é um dos casos testados.
  }
  return container.read(patientJourneyStepsProvider.future);
}

void _expectClosed(List<JourneyStep> steps) {
  for (final id in _gated) {
    expect(_step(steps, id).availability, JourneyStepAvailability.blocked,
        reason: '$id');
    expect(_step(steps, id).progressHint, _planUnknown, reason: '$id');
    expect(_step(steps, id).progressFraction, isNull, reason: '$id');
  }
  // O que não depende do plano segue aberto.
  expect(_step(steps, JourneyStepId.checkIn).availability,
      JourneyStepAvailability.available);
}

Future<void> _settle(WidgetTester tester, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void _view(WidgetTester tester, Size size) {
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

class _Invitations implements PatientInvitationsRepository {
  final requests = <CreatePatientInvitationRequest>[];

  @override
  Future<CreatedPatientInvitation> createInvitation(
      CreatePatientInvitationRequest request) {
    requests.add(request);
    // Basta o pedido: a resposta do servidor não interessa aqui.
    throw Exception('fictício');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('6. trilha com o plano da clínica', () {
    test('carregando: nada que dependa do plano é liberado', () async {
      final plan = Completer<ClinicFeatureEntitlements>();
      final container = _journey(() => plan.future);
      _expectClosed(await container.read(patientJourneyStepsProvider.future));

      plan.complete(ClinicFeatureEntitlements.empty);
      final steps = await _load(container);
      expect(_step(steps, JourneyStepId.questionnaires).availability,
          JourneyStepAvailability.available);
    });

    test('erro: fica indisponível, sem derrubar a trilha', () async {
      final container =
          _journey(() async => throw Exception('plano indisponível'));
      _expectClosed(await _load(container));
    });

    test('sem perfil carregado o plano não vale', () async {
      final container = _journey(() async => ClinicFeatureEntitlements.empty,
          profile: null);
      _expectClosed(await _load(container));
    });

    test('plano com restrição: bloqueia com o motivo do plano', () async {
      final steps = await _load(_journey(() async => psiBlocked));
      for (final id in _gated) {
        expect(_step(steps, id).availability, JourneyStepAvailability.blocked,
            reason: '$id');
        expect(_step(steps, id).progressHint, _planLocked, reason: '$id');
      }
      expect(_step(steps, JourneyStepId.checkIn).availability,
          JourneyStepAvailability.available);
    });

    test('plano completo: tudo liberado', () async {
      final steps = await _load(
          _journey(() async => ClinicFeatureEntitlements.empty));
      for (final id in _gated) {
        expect(_step(steps, id).availability,
            isNot(JourneyStepAvailability.blocked),
            reason: '$id');
        expect(_step(steps, id).progressHint, isNot(_planUnknown),
            reason: '$id');
      }
    });

    testWidgets('puxar para atualizar tenta de novo e relê o plano',
        (tester) async {
      _view(tester, _phone);
      ClinicFeatureEntitlements? plan; // nulo = falha ao ler
      var loads = 0;
      final router = GoRouter(initialLocation: '/journey', routes: [
        GoRoute(
            path: '/journey', builder: (_, __) => const PatientJourneyPage()),
      ]);
      await tester.pumpWidget(psiApp(
        router,
        profile: _patientProfile,
        entitlements: () async {
          loads++;
          return plan ?? (throw Exception('plano indisponível'));
        },
        overrides: [
          myPatientIdProvider.overrideWith((ref) async => 'p3'),
          patientDetailProvider.overrideWith((ref, id) async => _released),
          myPatientProvider.overrideWith((ref) async => _released),
          patientJourneyProgressProvider.overrideWith((ref) async => _progress),
        ],
      ));
      await _settle(tester);
      JourneyStep questionnaires() => _step(
          tester.widget<JourneyTrail>(find.byType(JourneyTrail)).steps,
          JourneyStepId.questionnaires);
      Future<void> pull() async {
        final before = loads;
        // Sem await: o provider só recalcula quando os quadros avançam.
        var done = false;
        unawaited(tester
            .widget<RefreshIndicator>(find.byType(RefreshIndicator))
            .onRefresh()
            .whenComplete(() => done = true));
        await _settle(tester);
        expect(done, isTrue, reason: 'o indicador precisa fechar');
        expect(loads, before + 1);
      }

      expect(questionnaires().progressHint, _planUnknown);

      plan = ClinicFeatureEntitlements.empty;
      await pull();
      expect(questionnaires().availability, JourneyStepAvailability.available);

      plan = psiBlocked;
      await pull();
      expect(questionnaires().progressHint, _planLocked);

      // Falhou depois de já ter carregado: volta a ficar indisponível.
      plan = null;
      await pull();
      expect(questionnaires().availability, JourneyStepAvailability.blocked);
      expect(questionnaires().progressHint, _planUnknown);
      expect(tester.takeException(), isNull);
      await _end(tester);
    });
  });

  group('7. check-in recente na lista Pacientes', () {
    const people = [
      Patient(id: 'a', fullName: 'Ana Fictícia', isActive: true),
      Patient(id: 'b', fullName: 'Bia Fictícia', isActive: true),
      Patient(
          id: 'c',
          fullName: 'Caio Fictício',
          accessStatus: PatientAccessStatus.noAppAccess,
          isActive: true),
    ];
    PsychologistAlert recent(String id, int hours) => PsychologistAlert(
        kind: PsychologistAlertKind.recentCheckin,
        patientName: 'Fictício',
        daysCount: hours,
        patientId: id);

    for (final (name, size) in [('celular', _phone), ('desktop', _desktop)]) {
      testWidgets('$name: "Check-in hoje" só para quem tem o aviso recente',
          (tester) async {
        _view(tester, size);
        await tester.pumpWidget(psiApp(
          psiRouter(_patients),
          patients: () async => people,
          // Sem nenhum motivo de atenção.
          pendingRelease: const {},
          alerts: () async => [recent('a', 3), recent('c', 1)],
        ));
        await _settle(tester);
        // Ana fez há 3 h; Bia não tem informação; Caio não tem acesso.
        expect(find.text('Check-in hoje'), findsOneWidget);
        expect(find.text('Sem check-ins ainda'), findsOneWidget);
        expect(find.text('Sem acesso ao app'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _end(tester);
      });
    }

    testWidgets('desktop: resultado a liberar não esconde o check-in de hoje',
        (tester) async {
      _view(tester, _desktop);
      await tester.pumpWidget(psiApp(
        psiRouter(_patients),
        patients: () async => const [
          Patient(id: 'a', fullName: 'Ana Fictícia', isActive: true),
        ],
        pendingRelease: const {'a'},
        alerts: () async => [recent('a', 2)],
      ));
      await _settle(tester);
      expect(find.text('Check-in hoje'), findsOneWidget);
      await _end(tester);
    });
  });

  group('8. convite aberto pela ficha sem acesso', () {
    testWidgets(
        'caracterização: o pedido não leva o id da ficha (o servidor não '
        'aceita e cria outra no aceite)', (tester) async {
      _view(tester, _phone);
      final repository = _Invitations();
      const ficha = Patient(
          id: 'p3',
          fullName: 'Marina Exemplo',
          email: 'usuario3@example.com',
          responsiblePsychologistId: 'psi-1',
          accessStatus: PatientAccessStatus.noAppAccess,
          isActive: true);
      await tester.pumpWidget(psiApp(
        psiRouter('$_patients/p3',
            ficha: (_, __) => const PatientDetailsPage(
                role: ProfileRole.psychologist, patientId: 'p3')),
        overrides: [
          patientDetailProvider.overrideWith((ref, id) async => ficha),
          patientVitalsProvider.overrideWith((ref, id) async => psiVitals),
          patientInvitationsRepositoryProvider.overrideWithValue(repository),
        ],
      ));
      await _settle(tester);
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await _settle(tester, 3);
        await tester.tap(target);
        await _settle(tester);
      }

      await tap(find.byTooltip('Convidar paciente'));
      // 8A: diálogo de aviso — usar tap direto (overlay, sem ensureVisible)
      await tester.tap(find.text('Continuar'));
      await _settle(tester);
      await tap(find.text('Gerar convite'));

      expect(repository.requests, hasLength(1));
      final body = repository.requests.single.toJson();
      expect(body.keys.toSet(),
          {'email', 'responsible_psychologist_id', 'full_name'});
      expect(body.values, isNot(contains('p3')));
      await _end(tester);
    });

    testWidgets('8A: diálogo de aviso aparece ao tocar Convidar paciente',
        (tester) async {
      _view(tester, _phone);
      const ficha = Patient(
          id: 'p4',
          fullName: 'Carla Exemplo',
          email: 'carla@example.com',
          accessStatus: PatientAccessStatus.noAppAccess,
          isActive: true);
      await tester.pumpWidget(psiApp(
        psiRouter('$_patients/p4',
            ficha: (_, __) => const PatientDetailsPage(
                role: ProfileRole.psychologist, patientId: 'p4')),
        overrides: [
          patientDetailProvider.overrideWith((ref, id) async => ficha),
          patientVitalsProvider.overrideWith((ref, id) async => psiVitals),
          patientInvitationsRepositoryProvider
              .overrideWithValue(_Invitations()),
        ],
      ));
      await _settle(tester);
      final btn = find.byTooltip('Convidar paciente');
      await tester.ensureVisible(btn);
      await tester.tap(btn);
      await _settle(tester);
      expect(
          find.text('O convite cria uma nova ficha quando o paciente aceita. '
              'Os dados desta ficha não passam para a nova.'),
          findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);
      expect(find.text('Continuar'), findsOneWidget);
      await _end(tester);
    });

    testWidgets('8A: Cancelar fecha o diálogo sem chamar o convite',
        (tester) async {
      _view(tester, _phone);
      final repo = _Invitations();
      const ficha = Patient(
          id: 'p5',
          fullName: 'Dora Exemplo',
          email: 'dora@example.com',
          accessStatus: PatientAccessStatus.noAppAccess,
          isActive: true);
      await tester.pumpWidget(psiApp(
        psiRouter('$_patients/p5',
            ficha: (_, __) => const PatientDetailsPage(
                role: ProfileRole.psychologist, patientId: 'p5')),
        overrides: [
          patientDetailProvider.overrideWith((ref, id) async => ficha),
          patientVitalsProvider.overrideWith((ref, id) async => psiVitals),
          patientInvitationsRepositoryProvider.overrideWithValue(repo),
        ],
      ));
      await _settle(tester);
      final btn = find.byTooltip('Convidar paciente');
      await tester.ensureVisible(btn);
      await tester.tap(btn);
      await _settle(tester);
      await tester.tap(find.text('Cancelar'));
      await _settle(tester);
      await tester.pumpAndSettle();
      expect(find.text('Cancelar'), findsNothing);
      expect(repo.requests, isEmpty);
      await _end(tester);
    });
  });
}
