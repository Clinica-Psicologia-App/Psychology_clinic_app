// Modo apresentação (T5.7): ocultar nome, Esc fecha, paciente não vê o botão.
// Dados fictícios.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/initial_assessment.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/patient_basics.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/initial_assessment_providers.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_case_map.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_case_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_clinical_core.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_data.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_genogram_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_history_links.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_therapy_plan.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_validation_summary.dart';
import 'package:terapia_esquema/features/mental_map/presentation/case_conceptualization_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/patient_mental_map_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/presentation_mode_shell.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

import 'mental_map_tree_stage_test.dart' show treeData;
import 'support_mapa_lab_fixture.dart';

void _phone(WidgetTester t) {
  t.view.physicalSize = const Size(412, 915);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Future<void> _settle(WidgetTester t, [int frames = 22]) async {
  for (var i = 0; i < frames; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Widget _mapApp(ProfileRole role) {
  final ctx = StaffMentalMapContext(role: role, patientId: 'pac-1');
  final profile =
      role == ProfileRole.patient ? mapPatientProfile : mapPsiProfile;
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith((ref) => FakeMapAuth(profile)),
      patientDetailProvider('pac-1').overrideWith(
        (ref) => const Patient(id: 'pac-1', fullName: 'Marina Silveira'),
      ),
      staffMentalMapProvider(ctx).overrideWith((ref) async => treeData()),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: StaffPatientMentalMapPage(
        role: role,
        patientId: 'pac-1',
      ),
    ),
  );
}

Widget _ccApp() {
  const pid = 'pac-cc';
  const role = ProfileRole.psychologist;
  const ctx = StaffMentalMapContext(role: role, patientId: pid);
  const assessCtx = InitialAssessmentContext(role: role, patientId: pid);
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith((ref) => FakeMapAuth(mapPsiProfile)),
      patientDetailProvider(pid).overrideWith(
        (ref) => const Patient(id: pid, fullName: 'Paciente Teste'),
      ),
      staffMentalMapProvider(ctx).overrideWith((ref) async => const MentalMapData(
            patientName: 'Paciente Teste',
            caseMap: MentalCaseMap.empty,
            caseSummary: MentalMapCaseSummary.empty,
            validationSummary: MentalMapValidationSummary.empty,
            clinicalCore: MentalMapClinicalCore.empty,
            historyLinks: MentalMapHistoryLinks.empty,
            therapyPlan: MentalMapTherapyPlan.empty,
            questionnaires: [],
            activeProblems: [],
            activeGoals: [],
            recentMonitors: [],
            recentTimelineEvents: [],
            genogram: MentalMapGenogramSummary.empty,
          )),
      initialAssessmentProvider(assessCtx).overrideWith(
        (ref) async => InitialAssessment(
          patientId: pid,
          basics: PatientBasics(
            fullName: 'Paciente Teste',
            preferredName: 'P. Teste',
            birthDate: DateTime(1990, 4, 3),
            livesWith: 'Mora com Joana',
            hasChildren: true,
            childrenNotes: 'Filho Pedro',
          ),
        ),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: const CaseConceptualizationPage(
        role: role,
        patientId: pid,
      ),
    ),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('PresentationModeShell', () {
    testWidgets('nome some quando o interruptor é ativado', (t) async {
      _phone(t);
      await t.pumpWidget(MaterialApp(
        home: PresentationModeShell(
          builder: (_, hide) =>
              Text(hide ? 'Paciente' : 'Marina Silveira'),
        ),
      ));
      await t.pump();

      expect(find.text('Marina Silveira'), findsOneWidget);
      expect(find.text('Paciente'), findsNothing);

      await t.tap(find.byType(Switch));
      await t.pump();

      expect(find.text('Marina Silveira'), findsNothing);
      expect(find.text('Paciente'), findsOneWidget);
    });

    testWidgets('Esc fecha a tela de apresentação', (t) async {
      _phone(t);
      final navKey = GlobalKey<NavigatorState>();
      await t.pumpWidget(MaterialApp(
        navigatorKey: navKey,
        home: const Text('home'),
      ));
      await t.pump();

      navKey.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => PresentationModeShell(
          builder: (_, __) => const Text('apresentando'),
        ),
      ));
      await t.pump();
      await t.pump();

      expect(find.byType(PresentationModeShell), findsOneWidget);

      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pump();
      await t.pump();

      expect(find.byType(PresentationModeShell), findsNothing);
    });
  });

  group('botão Apresentar', () {
    void desktop(WidgetTester t) {
      t.view.physicalSize = const Size(1440, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
    }

    testWidgets('paciente não vê o botão Apresentar', (t) async {
      desktop(t);
      await t.pumpWidget(_mapApp(ProfileRole.patient));
      await _settle(t);

      expect(find.text('Apresentar'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('psicóloga vê o botão Apresentar', (t) async {
      desktop(t);
      await t.pumpWidget(_mapApp(ProfileRole.psychologist));
      await _settle(t);

      expect(find.text('Apresentar'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('mapa mental real: nome some com o interruptor ligado',
        (t) async {
      desktop(t);
      await t.pumpWidget(_mapApp(ProfileRole.psychologist));
      await _settle(t);

      await t.tap(find.text('Apresentar'));
      await _settle(t);

      expect(find.byType(PresentationModeShell), findsOneWidget);
      final shell = find.byType(PresentationModeShell);

      expect(
        find.descendant(
            of: shell, matching: find.text('Marina Silveira')),
        findsWidgets,
      );

      await t.tap(find.byType(Switch));
      await t.pump();

      expect(
        find.descendant(
            of: shell, matching: find.text('Marina Silveira')),
        findsNothing,
      );
      expect(t.takeException(), isNull);
    });
  });

  group('CaseConceptualizationPage - modo apresentação', () {
    Future<void> openPresentation(WidgetTester t) async {
      await t.tap(find.byIcon(Icons.more_vert_rounded));
      await t.pumpAndSettle();
      await t.tap(find.text('Apresentar'));
      await _settle(t);
      expect(find.byType(PresentationModeShell), findsOneWidget);
    }

    testWidgets('1000×900 (desktop): interruptor oculta seção básicos e mostra aviso',
        (t) async {
      // 1000 < 1024 → header mostra actions; 1000 >= 900 → _basicsDoc renderiza.
      t.view.physicalSize = const Size(1000, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);

      await t.pumpWidget(_ccApp());
      await _settle(t);
      await openPresentation(t);

      final shell = find.byType(PresentationModeShell);

      // Toggle OFF: nome, nome preferido, data visíveis; aviso ausente.
      expect(find.descendant(of: shell, matching: find.textContaining('Paciente Teste')), findsWidgets);
      expect(find.descendant(of: shell, matching: find.textContaining('P. Teste')), findsWidgets);
      expect(find.descendant(of: shell, matching: find.textContaining('03/04/1990')), findsWidgets);
      expect(find.descendant(of: shell, matching: find.textContaining('revise antes de apresentar')), findsNothing);

      // Toggle ON: todos ocultados; aviso aparece.
      await t.tap(find.byType(Switch));
      await t.pump();

      expect(find.descendant(of: shell, matching: find.textContaining('Paciente Teste')), findsNothing);
      expect(find.descendant(of: shell, matching: find.textContaining('P. Teste')), findsNothing);
      expect(find.descendant(of: shell, matching: find.textContaining('03/04/1990')), findsNothing);
      expect(find.descendant(of: shell, matching: find.textContaining('Joana')), findsNothing);
      expect(find.descendant(of: shell, matching: find.textContaining('Pedro')), findsNothing);
      expect(find.descendant(of: shell, matching: find.textContaining('revise antes de apresentar')), findsWidgets);

      expect(t.takeException(), isNull);
    });

    testWidgets('600×900 (mobile): interruptor oculta seção básicos e mostra aviso',
        (t) async {
      // 600 < 900 → _BasicInfoSection (mobile); livesWith e childrenNotes visíveis.
      t.view.physicalSize = const Size(600, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);

      await t.pumpWidget(_ccApp());
      await _settle(t);
      await openPresentation(t);

      final shell = find.byType(PresentationModeShell);

      // Toggle OFF: nome preferido, idade, livesWith, childrenNotes visíveis; aviso ausente.
      // Mobile usa _BasicInfoSection: mostra a idade ('36 anos'), não a data formatada.
      expect(find.descendant(of: shell, matching: find.textContaining('P. Teste')), findsWidgets);
      expect(find.descendant(of: shell, matching: find.textContaining(' anos')), findsWidgets);
      expect(find.descendant(of: shell, matching: find.textContaining('Joana')), findsWidgets);
      expect(find.descendant(of: shell, matching: find.textContaining('Pedro')), findsWidgets);
      expect(find.descendant(of: shell, matching: find.textContaining('revise antes de apresentar')), findsNothing);

      // Toggle ON: todos ocultados; aviso aparece.
      await t.tap(find.byType(Switch));
      await t.pump();

      expect(find.descendant(of: shell, matching: find.textContaining('Paciente Teste')), findsNothing);
      expect(find.descendant(of: shell, matching: find.textContaining('P. Teste')), findsNothing);
      expect(find.descendant(of: shell, matching: find.textContaining('03/04/1990')), findsNothing);
      expect(find.descendant(of: shell, matching: find.textContaining(' anos')), findsNothing);
      expect(find.descendant(of: shell, matching: find.textContaining('Joana')), findsNothing);
      expect(find.descendant(of: shell, matching: find.textContaining('Pedro')), findsNothing);
      expect(find.descendant(of: shell, matching: find.textContaining('revise antes de apresentar')), findsWidgets);

      expect(t.takeException(), isNull);
    });
  });
}
