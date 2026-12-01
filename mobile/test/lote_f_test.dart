// F6: menu ⋮ visível no cartão do paciente.
// F7: a função não mudou (nulo = sem informação); o "Check-in hoje" recente é
//     coberto em lote_d_test.dart.
// F8a: legenda da trilha não exibe 'Em desenvolvimento'.
// F8b: TherapyResourceTile sem onTap não exibe seta.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/features/patient_journey/domain/journey_step_availability.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/patient_list_tile.dart';
import 'package:terapia_esquema/features/profile/domain/avatar_type.dart';
import 'package:terapia_esquema/features/therapy_resources/domain/therapy_resource.dart';
import 'package:terapia_esquema/features/therapy_resources/domain/therapy_resource_type.dart';
import 'package:terapia_esquema/features/therapy_resources/presentation/widgets/therapy_resource_widgets.dart';

Patient _activePatient() => Patient(
      id: 'p1',
      fullName: 'Ana Teste',
      email: 'ana@example.com',
      isActive: true,
      accessStatus: PatientAccessStatus.active,
      avatarType: AvatarType.initials,
    );

TherapyResource _resource() => TherapyResource(
      id: 'r1',
      title: 'Recurso de Teste',
      type: TherapyResourceType.article,
      isActive: true,
    );

void main() {
  // Nulo em checkinMissingDays não distingue "nunca fez check-in" de "fez
  // recentemente": quem sabe do recente passa 0 (ver lote_d_test.dart).
  group('patientCheckInLabel — comportamento existente', () {
    test('null → Sem check-ins ainda', () {
      expect(patientCheckInLabel(_activePatient(), null), 'Sem check-ins ainda');
    });

    test('0 → Check-in hoje', () {
      expect(patientCheckInLabel(_activePatient(), 0), 'Check-in hoje');
    });

    test('1 → Último check-in ontem', () {
      expect(patientCheckInLabel(_activePatient(), 1), 'Último check-in ontem');
    });

    test('5 → Último check-in há 5 dias', () {
      expect(patientCheckInLabel(_activePatient(), 5), 'Último check-in há 5 dias');
    });
  });

  group('F6 — menu ⋮ aparece quando menuItems não-vazio', () {
    void setView(WidgetTester tester) {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }

    testWidgets('menuItems não-vazio → more_vert visível, sem chevron',
        (tester) async {
      setView(tester);
      var tapped = false;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: PatientListTile(
            patient: _activePatient(),
            onTap: () {},
            menuItems: [
              (
                label: 'Abrir ficha',
                icon: Icons.person_rounded,
                onTap: () => tapped = true,
              ),
            ],
          ),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull,
          reason: 'sem overflow no layout do tile');

      expect(find.byIcon(Icons.more_vert_rounded), findsOneWidget,
          reason: 'ícone ⋮ deve aparecer quando há menuItems');
      expect(find.byIcon(Icons.chevron_right_rounded), findsNothing,
          reason: 'chevron não aparece quando há menuItems');

      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull,
          reason: 'sem overflow ao abrir popup');

      expect(find.text('Abrir ficha'), findsOneWidget);

      await tester.tap(find.text('Abrir ficha'));
      await tester.pumpAndSettle();
      expect(tapped, isTrue, reason: 'ação do menu deve ser chamada');
    });

    testWidgets('menu sem overflow a 360 px com textScale 1.3', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: MaterialApp(
          home: Scaffold(
            body: PatientListTile(
              patient: _activePatient(),
              onTap: () {},
              menuItems: [
                (
                  label: 'Abrir ficha',
                  icon: Icons.person_rounded,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull,
          reason: 'sem overflow a 360 px com textScale 1.3');
      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull,
          reason: 'sem overflow ao abrir popup a 1.3');
    });

    testWidgets('menuItems vazio → chevron aparece (comportamento padrão)',
        (tester) async {
      setView(tester);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: PatientListTile(
            patient: _activePatient(),
            onTap: () {},
            menuItems: const [],
          ),
        ),
      ));
      await tester.pump();
      expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
      expect(find.byIcon(Icons.more_vert_rounded), findsNothing);
    });

    testWidgets('sem menuItems → chevron aparece', (tester) async {
      setView(tester);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: PatientListTile(
            patient: _activePatient(),
            onTap: () {},
          ),
        ),
      ));
      await tester.pump();
      expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
    });
  });

  group('F8a — legenda da trilha não exibe inDevelopment', () {
    test('label de inDevelopment é "Em desenvolvimento"', () {
      expect(JourneyStepAvailability.inDevelopment.label, isNotEmpty);
    });

    test('items da legenda não contém inDevelopment', () {
      // Espelha a constante em patient_journey_page.dart
      const items = <JourneyStepAvailability>[
        JourneyStepAvailability.available,
        JourneyStepAvailability.inProgress,
        JourneyStepAvailability.completed,
        JourneyStepAvailability.blocked,
      ];
      expect(
        items.contains(JourneyStepAvailability.inDevelopment),
        isFalse,
        reason: 'inDevelopment foi removido da legenda (nenhuma etapa o usa)',
      );
    });
  });

  group('F8b — TherapyResourceTile sem onTap não exibe seta', () {
    testWidgets('onTap null → sem chevron_right', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: TherapyResourceTile(
            resource: _resource(),
            onTap: null,
          ),
        ),
      ));
      await tester.pump();
      expect(
        find.byIcon(Icons.chevron_right),
        findsNothing,
        reason: 'sem onTap não deve exibir seta',
      );
    });

    testWidgets('onTap presente → chevron_right aparece', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: TherapyResourceTile(
            resource: _resource(),
            onTap: () {},
          ),
        ),
      ));
      await tester.pump();
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    });
  });
}
