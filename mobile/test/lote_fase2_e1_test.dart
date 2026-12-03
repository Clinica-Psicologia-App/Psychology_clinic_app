// Fase 2 Etapa 1 — Renomear rótulos 'Resultados' + overflow chips a 360 px.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:terapia_esquema/features/patient_journey/domain/journey_step.dart';
import 'package:terapia_esquema/features/patient_journey/domain/journey_step_id.dart';
import 'package:terapia_esquema/features/patient_journey/domain/patient_journey_progress.dart';
import 'package:terapia_esquema/shared/widgets/clinical_kpi_chip.dart';

Widget _chipRow({required double width, required double textScale}) {
  return MediaQuery(
    data: MediaQueryData(
      size: Size(width, 800),
      textScaler: TextScaler.linear(textScale),
    ),
    child: MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: width,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ClinicalKpiChip(
                    label: 'Resultados dos questionários',
                    value: '3',
                    icon: Icons.analytics_outlined,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ClinicalKpiChip(
                    label: 'Último check-in',
                    value: 'Hoje',
                    animateFromZero: false,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('Fase 2 E1 — rótulos renomeados', () {
    test('journey_step title é Meus resultados dos questionários', () {
      final steps = buildPatientJourneySteps(
        const PatientJourneyProgress(
          activeQuestionnaireCount: 0,
          completedQuestionnaireCount: 0,
          hasMonitorToday: false,
          releasedResourceCount: 0,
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
      );
      final step = steps.firstWhere((s) => s.id == JourneyStepId.results);
      expect(step.title, 'Meus resultados dos questionários');
    });
  });

  group('Fase 2 E1 — chip "Resultados dos questionários" sem estouro', () {
    testWidgets('sem overflow a 360 px com textScale 1.3', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_chipRow(width: 360, textScale: 1.3));
      await tester.pump();
      expect(tester.takeException(), isNull,
          reason: 'chip Resultados dos questionários sem overflow 360px/1.3');
      expect(find.text('Resultados dos questionários'), findsOneWidget);
    });

    testWidgets('sem overflow a 360 px dark com textScale 1.3', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(
          textScaler: TextScaler.linear(1.3),
          platformBrightness: Brightness.dark,
        ),
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: _chipRow(width: 360, textScale: 1.3),
            ),
          ),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull,
          reason:
              'chip Resultados dos questionários sem overflow dark 360px/1.3');
    });
  });
}
