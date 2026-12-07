// F1 — selo de visibilidade em resultados, hipóteses/necessidades e
// conceitualização. Dados FICTÍCIOS.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/clinical_case_summary.dart';
import 'package:terapia_esquema/features/clinical_dashboard/domain/clinical_dashboard_data.dart';
import 'package:terapia_esquema/features/clinical_dashboard/providers/clinical_dashboard_providers.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/initial_assessment.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/initial_assessment_providers.dart';
import 'package:terapia_esquema/features/life_story/domain/life_story_deepen_enums.dart';
import 'package:terapia_esquema/features/life_story/domain/life_timeline_event.dart';
import 'package:terapia_esquema/features/life_story/presentation/developmental_synthesis_page.dart';
import 'package:terapia_esquema/features/life_story/providers/life_story_providers.dart';
import 'package:terapia_esquema/features/mental_map/domain/case_conceptualization.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_data.dart';
import 'package:terapia_esquema/features/mental_map/presentation/case_conceptualization_page.dart';
import 'package:terapia_esquema/features/mental_map/providers/case_conceptualization_providers.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/results_release_card.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/personality_assessment/providers/personality_assessment_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/questionnaires/domain/questionnaire.dart';
import 'package:terapia_esquema/features/questionnaires/presentation/schemas_result_page.dart';
import 'package:terapia_esquema/features/questionnaires/providers/questionnaires_providers.dart';
import 'package:terapia_esquema/features/results/data/results_repository.dart';
import 'package:terapia_esquema/features/results/domain/patient_response_summary.dart';
import 'package:terapia_esquema/features/results/domain/patient_result_detail.dart';
import 'package:terapia_esquema/features/results/domain/questionnaire_response_status.dart';
import 'package:terapia_esquema/features/results/domain/schema_activation.dart';
import 'package:terapia_esquema/features/results/presentation/patient_result_details_page.dart';
import 'package:terapia_esquema/features/results/presentation/patient_results_page.dart';
import 'package:terapia_esquema/features/results/providers/results_providers.dart';
import 'package:terapia_esquema/shared/widgets/visibility_badge.dart';

import 'psychologist_desktop_fixtures.dart';

const _id = 'p3';

class _ResultsRepo implements ResultsRepository {
  @override
  Future<List<PatientResponseSummary>> listPatientResponses(String id,
          {bool onlyReviewed = false}) async =>
      const [];

  @override
  Future<PatientResultDetail?> getResponseDetail(String id,
          {bool requireReviewed = false}) async =>
      const PatientResultDetail(
        id: 'r1',
        patientId: _id,
        questionnaireId: 'q1',
        questionnaireCode: 'YSQ_S3',
        questionnaireName: 'YSQ-S3 · Esquemas',
        status: QuestionnaireResponseStatus.completed,
        answers: [],
        categoryResults: [],
      );

  @override
  Future<List<SchemaActivation>> listSchemaActivations(String r,
          {bool includeObservation = false}) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ClinicalDashboardData _empty() => const ClinicalDashboardData(
    patientName: 'Marina Exemplo',
    caseSummary: ClinicalCaseSummary.empty,
    callouts: [],
    history: []);

bool _released = false;

Future<void> _pump(WidgetTester t, Widget page,
    {bool released = false, List<Override> extra = const []}) async {
  _released = released;
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_home_psicologo': true,
  });
  t.view.physicalSize = const Size(412, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  addTearDown(() async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });
  final router = GoRouter(
    initialLocation: '/x/$_id',
    routes: [GoRoute(path: '/x/:patientId', builder: (_, __) => page)],
  );
  await t.pumpWidget(psiApp(router, completion: psiCompletion, overrides: [
    resultsRepositoryProvider.overrideWithValue(_ResultsRepo()),
    staffClinicalDashboardProvider.overrideWith((ref, ctx) async => _empty()),
    questionnairesListProvider
        .overrideWith((ref, ctx) async => const <Questionnaire>[]),
    patientDetailProvider.overrideWith((ref, id) async => Patient(
          id: _id,
          fullName: 'Marina Exemplo',
          isActive: true,
          resultsReleasedAt: _released ? DateTime(2026, 12, 1) : null,
        )),
    ...extra,
  ]));
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Finder _badge(String label) => find.widgetWithText(VisibilityBadge, label);

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  group('resultado dos esquemas (psicóloga)', () {
    const page =
        SchemasResultPage(role: ProfileRole.psychologist, patientId: _id);

    testWidgets('antes de liberar: Só você vê', (t) async {
      await _pump(t, page);
      expect(_badge('Só você vê'), findsOneWidget);
      expect(_badge('A paciente vê'), findsNothing);
    });

    testWidgets('depois de liberar: A paciente vê', (t) async {
      await _pump(t, page, released: true);
      expect(_badge('A paciente vê'), findsOneWidget);
      expect(_badge('Só você vê'), findsNothing);
    });
  });

  group('resultados dos questionários', () {
    testWidgets('psicóloga: selo conforme a liberação', (t) async {
      await _pump(
          t,
          const PatientResultsPage(
              role: ProfileRole.psychologist, patientId: _id));
      expect(find.byKey(const Key('results_visibility_badge')), findsOneWidget);
      expect(_badge('Só você vê'), findsOneWidget);
    });

    testWidgets('psicóloga com resultado liberado', (t) async {
      await _pump(
          t,
          const PatientResultsPage(
              role: ProfileRole.psychologist, patientId: _id),
          released: true);
      expect(_badge('A paciente vê'), findsOneWidget);
    });

    testWidgets('detalhe da resposta: selo da psicóloga', (t) async {
      await _pump(
          t,
          const PatientResultDetailsPage(
              role: ProfileRole.psychologist,
              patientId: _id,
              responseId: 'r1'));
      expect(find.byKey(const Key('detail_visibility_badge')), findsOneWidget);
      expect(_badge('Só você vê'), findsOneWidget);
    });

    testWidgets('detalhe liberado: A paciente vê', (t) async {
      await _pump(
          t,
          const PatientResultDetailsPage(
              role: ProfileRole.psychologist, patientId: _id, responseId: 'r1'),
          released: true);
      expect(_badge('A paciente vê'), findsOneWidget);
    });
  });

  group('card de liberação', () {
    testWidgets('não liberado: Só você vê', (t) async {
      await _pump(
          t,
          const Scaffold(
              body: SingleChildScrollView(
                  child: ResultsReleaseCard(patientId: _id))));
      expect(find.byKey(const Key('release_card_visibility_badge')),
          findsOneWidget);
      expect(_badge('Só você vê'), findsOneWidget);
    });

    testWidgets('liberado: A paciente vê', (t) async {
      await _pump(
          t,
          const Scaffold(
              body: SingleChildScrollView(
                  child: ResultsReleaseCard(patientId: _id))),
          released: true);
      expect(_badge('A paciente vê'), findsOneWidget);
    });
  });

  group('síntese: necessidades e hipóteses', () {
    testWidgets('os dois blocos dizem Só você vê', (t) async {
      await _pump(
        t,
        const DevelopmentalSynthesisPage(patientId: _id),
        extra: [
          timelineForPatientProvider.overrideWith((ref, id) async => const [
                LifeTimelineEvent(
                    id: 'e1',
                    patientId: _id,
                    title: 'Mudança de escola',
                    needs: [EmotionalNeed.safety]),
              ]),
          familyForPatientProvider.overrideWith((ref, id) async => const []),
          hypothesesForPatientProvider
              .overrideWith((ref, id) async => const []),
        ],
      );
      expect(find.text('Necessidades emocionais'), findsOneWidget);
      expect(find.text('Hipóteses para Conceitualização'), findsOneWidget);
      expect(_badge('Só você vê'), findsNWidgets(2));
    });
  });

  group('conceitualização', () {
    testWidgets('selo Só você vê no alto', (t) async {
      t.view.physicalSize = const Size(412, 2600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      const role = ProfileRole.psychologist;
      const ctx = StaffMentalMapContext(role: role, patientId: _id);
      await t.pumpWidget(ProviderScope(
        overrides: [
          staffMentalMapProvider(ctx)
              .overrideWith((ref) async => MentalMapData.empty),
          caseConceptualizationProvider(_id)
              .overrideWith((ref) async => CaseConceptualization.empty()),
          initialAssessmentProvider(
                  const InitialAssessmentContext(role: role, patientId: _id))
              .overrideWith(
                  (ref) async => const InitialAssessment(patientId: _id)),
          personalityIntegrationsProvider(_id).overrideWith((ref) async => []),
          personalityAssessmentsProvider(_id).overrideWith((ref) async => []),
        ],
        child: MaterialApp.router(
            routerConfig: GoRouter(routes: [
          GoRoute(
              path: '/',
              builder: (_, __) =>
                  const CaseConceptualizationPage(role: role, patientId: _id)),
        ])),
      ));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('conceptualization_visibility_badge')),
          findsOneWidget);
      expect(_badge('Só você vê'), findsOneWidget);
    });
  });
}
