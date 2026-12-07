// T5.1 — modo exemplo (etapa 1: ficha). Dados FICTÍCIOS, nada vai ao banco.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:terapia_esquema/core/errors/error_mapper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/clinic_entitlements/providers/clinic_entitlements_providers.dart';
import 'package:terapia_esquema/features/demo/demo_mode.dart';
import 'package:terapia_esquema/features/demo/fakes/demo_entitlements_resources_repositories.dart';
import 'package:terapia_esquema/features/therapy_resources/providers/therapy_resources_providers.dart';
import 'package:terapia_esquema/features/demo/fakes/demo_patients_repository.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/initial_assessment_context_page.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/initial_assessment_therapist_page.dart';
import 'package:terapia_esquema/features/genogram/presentation/widgets/motor_genogram_diagram.dart';
import 'package:terapia_esquema/features/life_story/presentation/genogram_diagram_page.dart';
import 'package:terapia_esquema/features/patient_timeline/presentation/patient_timeline_page.dart';
import 'package:terapia_esquema/features/mental_map/providers/case_conceptualization_providers.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/patients/presentation/patient_details_page.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/results_release_card.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/questionnaires_page.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/schemas_result_page.dart';
import 'package:terapia_esquema/features/results/presentation/patient_results_page.dart';
import 'package:terapia_esquema/features/results/presentation/patient_result_details_page.dart';
import 'package:terapia_esquema/features/results/domain/ysq_taxonomy.dart';
import 'package:terapia_esquema/shared/widgets/visibility_badge.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';

import 'psychologist_desktop_fixtures.dart';

class _On extends DemoModeNotifier {
  @override
  bool build() => true;
}

void main() {
  authTests();
  etapa2Tests();
  etapa3Tests();
  etapa5Tests();
  ciclo1Tests();
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  test('repositório de exemplo: lê só a paciente fictícia e não grava', () async {
    final repo = DemoPatientsRepository();
    final list = await repo.listPatients();
    expect(list.map((p) => p.id), [kDemoPatientId]);
    expect(list.single.fullName, 'Marina Exemplo');
    expect(await repo.getPatientById('outra'), isNull);
    expect(() => repo.deletePatient(kDemoPatientId),
        throwsA(isA<DemoReadOnly>()));
    expect(() => repo.setResultsReleased(patientId: kDemoPatientId, released: true),
        throwsA(isA<DemoReadOnly>()));
  });

  testWidgets('lista: botão abre o exemplo e liga o modo', (t) async {
    SharedPreferences.setMockInitialValues({
      'coach_seen_tour_home_psicologo': true,
    });
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(psiApp(psiRouter('/psychologist/patients'),
        completion: psiCompletion));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('demo_entry')), findsOneWidget);
    await t.tap(find.byKey(const Key('demo_entry')));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final c = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
    expect(c.read(demoModeProvider), isTrue);
    expect(find.text('Ficha $kDemoPatientId'), findsOneWidget);
  });

  testWidgets('ficha de exemplo: selo Exemplo e nome fictício', (t) async {
    SharedPreferences.setMockInitialValues({
      'coach_seen_tour_home_psicologo': true,
    });
    t.view.physicalSize = const Size(412, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(psiApp(
      psiRouter('/psychologist/patients/$kDemoPatientId',
          ficha: (_, s) => const PatientDetailsPage(
              role: ProfileRole.psychologist, patientId: kDemoPatientId)),
      completion: {kDemoPatientId: psiCompletion['p3']!},
      overrides: [demoModeProvider.overrideWith(_On.new)],
    ));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Marina Exemplo'), findsWidgets);
    expect(find.text('Exemplo'), findsWidgets);
  });
}

Future<void> _pumpDemo(WidgetTester t, Widget page) async {
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_home_psicologo': true,
    'coach_seen_tour_esquemas_entrada': true,
    'coach_seen_tour_esquemas_paciente': true,
  });
  t.view.physicalSize = const Size(412, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(psiApp(
    psiRouter('/psychologist/patients/$kDemoPatientId',
        ficha: (_, s) => page),
    completion: {kDemoPatientId: psiCompletion['p3']!},
    overrides: [demoModeProvider.overrideWith(_On.new)],
  ));
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void etapa2Tests() {
  testWidgets('questionários: lista de exemplo', (t) async {
    await _pumpDemo(
        t,
        const QuestionnairesPage(
            role: ProfileRole.psychologist, patientId: kDemoPatientId));
    expect(find.textContaining('YSQ-S3'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('resultado de Esquemas: dados de exemplo e selo', (t) async {
    await _pumpDemo(
        t,
        const SchemasResultPage(
            role: ProfileRole.psychologist, patientId: kDemoPatientId));
    expect(find.text('Só você vê'), findsWidgets);
    expect(find.textContaining(kYsqSchemas[0].name), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('resultados e detalhe da resposta abrem', (t) async {
    await _pumpDemo(
        t,
        const PatientResultsPage(
            role: ProfileRole.psychologist, patientId: kDemoPatientId));
    expect(find.text('Perfil consolidado'), findsWidgets);
    expect(t.takeException(), isNull);
    await _pumpDemo(
        t,
        const PatientResultDetailsPage(
            role: ProfileRole.psychologist,
            patientId: kDemoPatientId,
            responseId: 'dr1'));
    expect(find.textContaining('YSQ-S3'), findsWidgets);
    expect(find.byType(VisibilityBadge), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('liberar resultados no exemplo: não abre confirmação', (t) async {
    await _pumpDemo(
        t,
        const Scaffold(
            body: SingleChildScrollView(
                child: ResultsReleaseCard(patientId: kDemoPatientId))));
    await t.tap(find.text('Liberar resultados para o paciente'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Liberar resultados?'), findsNothing);
    expect(t.takeException(), isNull);
  });
}

void etapa3Tests() {
  testWidgets('linha do tempo de exemplo', (t) async {
    await _pumpDemo(
        t,
        const StaffPatientTimelinePage(
            role: ProfileRole.psychologist, patientId: kDemoPatientId));
    expect(find.text('Mudança de cidade'), findsWidgets);
    expect(find.text('Primeiro emprego'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('genograma de exemplo', (t) async {
    await _pumpDemo(t, const GenogramDiagramPage(patientId: kDemoPatientId));
    expect(find.byType(MotorGenogramDiagram), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('dados iniciais e contexto de vida de exemplo', (t) async {
    await _pumpDemo(
        t,
        const InitialAssessmentTherapistPage(
            role: ProfileRole.psychologist, patientId: kDemoPatientId));
    expect(find.textContaining('ansiedade'), findsWidgets);
    expect(t.takeException(), isNull);
    await _pumpDemo(
        t,
        const InitialAssessmentContextPage(
            role: ProfileRole.psychologist, patientId: kDemoPatientId));
    expect(find.textContaining('Contexto de Vida'), findsWidgets);
    expect(t.takeException(), isNull);
  });
}

void etapa5Tests() {
  test('DemoReadOnly: o tratador comum mostra só o aviso do exemplo', () {
    expect(userMessageFor(DemoReadOnly()), kDemoNotice);
    expect(mapToAppException(DemoReadOnly()).message, kDemoNotice);
  });

  testWidgets('aviso do exemplo aparece num SnackBar', (t) async {
    await t.pumpWidget(MaterialApp(
      scaffoldMessengerKey: demoMessengerKey,
      home: const Scaffold(body: SizedBox()),
    ));
    showDemoNotice();
    await t.pump();
    expect(find.text(kDemoNotice), findsOneWidget);
  });

  for (final (nome, rotulo, build) in <(String, String, Widget Function())>[
    (
      'Dados iniciais (conceitualização)',
      'Salvar conceitualização',
      () => const InitialAssessmentTherapistPage(
          role: ProfileRole.psychologist, patientId: kDemoPatientId)
    ),
    (
      'Contexto de vida',
      'Salvar contexto',
      () => const InitialAssessmentContextPage(
          role: ProfileRole.psychologist, patientId: kDemoPatientId)
    ),
  ]) {
    testWidgets('salvar em $nome: sem erro genérico, nada gravado', (t) async {
      await _pumpDemo(t, build());
      final botao = find.textContaining(rotulo);
      expect(botao, findsOneWidget, reason: rotulo);
      await t.ensureVisible(botao);
      await t.tap(botao);
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(MaterialBanner), findsNothing);
      expect(find.textContaining('Ocorreu um erro'), findsNothing);
      expect(find.textContaining('Algo não saiu'), findsNothing);
      expect(find.textContaining('Não foi possível'), findsNothing);
      expect(find.text('Conceitualização salva.'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  test('mapa mental e conceitualização de exemplo carregam sem rede', () async {
    final c = ProviderContainer(overrides: [
      demoModeProvider.overrideWith(_On.new),
    ]);
    addTearDown(c.dispose);
    final map = await c.read(staffMentalMapProvider(const StaffMentalMapContext(
            role: ProfileRole.psychologist, patientId: kDemoPatientId))
        .future);
    expect(map.patientName, 'Marina Exemplo');
    expect(map.hasRelevantData, isTrue);
    final cc = await c.read(caseConceptualizationProvider(kDemoPatientId).future);
    expect(cc, isNotNull);
  });
}

void ciclo1Tests() {
  test('modo exemplo: recursos e permissões da clínica vêm de fakes', () async {
    final c = ProviderContainer(overrides: [
      authStateChangesProvider.overrideWith((ref) => const Stream.empty()),
      authControllerProvider.overrideWith((ref) => _Auth(ref)),
      demoModeProvider.overrideWith(_On.new),
    ]);
    addTearDown(c.dispose);
    (c.read(authControllerProvider.notifier) as _Auth).as_('u1');
    expect(c.read(clinicEntitlementsRepositoryProvider),
        isA<DemoClinicEntitlementsRepository>());
    expect(c.read(therapyResourcesRepositoryProvider),
        isA<DemoTherapyResourcesRepository>());
    final ent = await c.read(currentClinicEntitlementsProvider.future);
    expect(ent.isEnabled('qualquer'), isTrue);
    final bundle = await c.read(staffTherapyBundleProvider(const StaffTherapyContext(
            role: ProfileRole.psychologist, patientId: 'outro-id'))
        .future);
    expect(bundle.library, isEmpty);
    expect(bundle.assigned, isEmpty);
  });

  test('mapa mental: com o modo ligado o repositório nunca consulta o banco',
      () {
    final c = ProviderContainer(overrides: [
      demoModeProvider.overrideWith(_On.new),
    ]);
    addTearDown(c.dispose);
    expect(c.read(mentalMapRepositoryProvider).demoMode, isTrue);
  });
}

class _Auth extends AuthController {
  _Auth(super.ref);
  void as_(String? id) => state = AsyncValue<UserProfile?>.data(id == null
      ? null
      : UserProfile(
          id: id,
          clinicId: 'c1',
          role: ProfileRole.psychologist,
          fullName: 'Psicóloga Exemplo',
          email: 'psi@example.com',
          isActive: true));
}

void authTests() {
  ProviderContainer make() {
    final c = ProviderContainer(overrides: [
      authStateChangesProvider.overrideWith((ref) => const Stream.empty()),
      authControllerProvider.overrideWith((ref) => _Auth(ref)),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  test('sair da conta desliga o modo exemplo', () {
    final c = make();
    final auth = c.read(authControllerProvider.notifier) as _Auth;
    auth.as_('u1');
    c.read(demoModeProvider.notifier).enter();
    expect(c.read(demoModeProvider), isTrue);
    auth.as_(null);
    expect(c.read(demoModeProvider), isFalse);
  });

  test('trocar de usuário desliga o modo exemplo', () {
    final c = make();
    final auth = c.read(authControllerProvider.notifier) as _Auth;
    auth.as_('u1');
    c.read(demoModeProvider.notifier).enter();
    auth.as_('u2');
    expect(c.read(demoModeProvider), isFalse);
  });

  test('o modo nunca é salvo em disco: reabrir o app = desligado', () async {
    SharedPreferences.setMockInitialValues({});
    final c = make();
    (c.read(authControllerProvider.notifier) as _Auth).as_('u1');
    c.read(demoModeProvider.notifier).enter();
    expect(c.read(demoModeProvider), isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
    final reaberto = make(); // novo contêiner = app reaberto
    expect(reaberto.read(demoModeProvider), isFalse);
  });
}
