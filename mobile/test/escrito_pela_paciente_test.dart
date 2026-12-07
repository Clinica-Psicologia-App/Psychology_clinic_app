// R3: terceiro tom da visibilidade clara ("Escrito pela paciente") nas telas
// reais da psicóloga. Só leitura da autoria já gravada. Dados FICTÍCIOS.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_data.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_gender.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_person.dart';
import 'package:terapia_esquema/features/genogram/presentation/genogram_person_detail_page.dart';
import 'package:terapia_esquema/features/genogram/providers/genogram_providers.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/initial_assessment.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/life_area.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/life_area_assessment.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/life_chapter.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/patient_history.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/timeline_entry.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/initial_assessment_context_page.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/initial_assessment_history_therapist_page.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/initial_assessment_providers.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/patient_history_providers.dart';
import 'package:terapia_esquema/features/patient_timeline/providers/patient_timeline_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

const _badge = 'Escrito pela paciente';
const _ctx =
    InitialAssessmentContext(role: ProfileRole.psychologist, patientId: 'p1');

Future<void> _settle(WidgetTester t, [int n = 12]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

void _tall(WidgetTester t) {
  // largo: a fonte de teste é mais larga que a real e estoura o selo da média
  // da roda (widget que não é desta tarefa).
  t.view.physicalSize = const Size(900, 4000);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

void main() {
  group('Contexto de vida (Roda da vida)', () {
    Future<void> abrir(WidgetTester t, InitialAssessment data) async {
      _tall(t);
      await t.pumpWidget(ProviderScope(
        overrides: [
          initialAssessmentProvider(_ctx).overrideWith((ref) async => data),
          patientDetailProvider.overrideWith((ref, id) async =>
              const Patient(id: 'p1', fullName: 'Marina Exemplo')),
        ],
        child: const MaterialApp(
          home: InitialAssessmentContextPage(
              role: ProfileRole.psychologist, patientId: 'p1'),
        ),
      ));
      await _settle(t);
    }

    testWidgets(
        'área preenchida pela paciente leva o selo; a da psicóloga '
        'e a vazia não', (t) async {
      await abrir(
        t,
        const InitialAssessment(patientId: 'p1', lifeAreas: [
          LifeAreaAssessment(
              area: LifeArea.family,
              score: 7,
              guidedAnswer: 'Resposta fictícia da paciente',
              filledByRole: 'patient'),
          LifeAreaAssessment(
              area: LifeArea.friends, score: 4, filledByRole: 'psychologist'),
          LifeAreaAssessment(area: LifeArea.workCareer),
        ]),
      );
      expect(find.text(_badge), findsOneWidget);
      // o comentário clínico continua "Só você vê"
      expect(find.text('Só você vê'), findsWidgets);
    });

    testWidgets('paciente sem nota nem resposta: sem selo', (t) async {
      await abrir(
        t,
        const InitialAssessment(patientId: 'p1', lifeAreas: [
          LifeAreaAssessment(area: LifeArea.family, filledByRole: 'patient'),
        ]),
      );
      expect(find.text(_badge), findsNothing);
    });
  });

  group('Histórico (linha do tempo)', () {
    // `filled_by_role` é regravado a cada edição; a autoria é o created_by.
    TimelineEntry e(String id, String title, String? createdBy, String? by) =>
        TimelineEntry(
          id: id,
          patientId: 'p1',
          lifeChapter: LifeChapter.childhood,
          title: title,
          description: 'Descrição fictícia',
          emotionalImpact: 6,
          createdBy: createdBy,
          filledByRole: by,
        );

    Future<void> abrir(WidgetTester t) async {
      _tall(t);
      await t.pumpWidget(ProviderScope(
        overrides: [
          patientHistoryProvider(_ctx).overrideWith((ref) async =>
              PatientHistory(patientId: 'p1', entries: [
                // criado pela paciente e EDITADO pela psicóloga: mantém o selo
                e('e1', 'Mudança de escola', 'prof-paciente', 'psychologist'),
                // criado pela psicóloga: sem selo
                e('e2', 'Separação dos pais', 'prof-psicologa', 'psychologist'),
                // sem autoria gravada: sem selo
                e('e3', 'Sem autoria', null, 'patient'),
              ])),
          patientDetailProvider.overrideWith((ref, id) async => const Patient(
              id: 'p1',
              fullName: 'Marina Exemplo',
              profileId: 'prof-paciente')),
        ],
        child: const MaterialApp(
          home: InitialAssessmentHistoryTherapistPage(
              role: ProfileRole.psychologist, patientId: 'p1'),
        ),
      ));
      await _settle(t);
    }

    testWidgets(
        'criado pela paciente e editado pela psicóloga mantém o selo; criado '
        'pela psicóloga não mostra', (t) async {
      await abrir(t);
      expect(find.text('Mudança de escola'), findsOneWidget);
      expect(find.text('Separação dos pais'), findsOneWidget);
      expect(find.text(_badge), findsOneWidget);
      final card = find.ancestor(
          of: find.text('Mudança de escola'), matching: find.byType(InkWell));
      expect(find.descendant(of: card.first, matching: find.text(_badge)),
          findsOneWidget);
    });

    testWidgets('perfil que carrega DEPOIS do histórico faz o selo aparecer',
        (t) async {
      _tall(t);
      final profile = Completer<Patient?>();
      await t.pumpWidget(ProviderScope(
        overrides: [
          patientHistoryProvider(_ctx).overrideWith((ref) async =>
              PatientHistory(patientId: 'p1', entries: [
                e('e1', 'Mudança de escola', 'prof-paciente', 'psychologist'),
              ])),
          patientDetailProvider.overrideWith((ref, id) => profile.future),
        ],
        child: const MaterialApp(
          home: InitialAssessmentHistoryTherapistPage(
              role: ProfileRole.psychologist, patientId: 'p1'),
        ),
      ));
      await _settle(t);
      // histórico na tela, perfil ainda carregando: sem selo
      expect(find.text('Mudança de escola'), findsOneWidget);
      expect(find.text(_badge), findsNothing);
      profile.complete(const Patient(
          id: 'p1', fullName: 'Marina Exemplo', profileId: 'prof-paciente'));
      await _settle(t);
      expect(find.text(_badge), findsOneWidget);
    });

    testWidgets('a folha de detalhe repete o selo só no da paciente',
        (t) async {
      await abrir(t);
      await t.tap(find.text('Mudança de escola'));
      await _settle(t);
      // lista + folha
      expect(find.text(_badge), findsNWidgets(2));
      await t.tapAt(const Offset(10, 10));
      await _settle(t);
      await t.tap(find.text('Separação dos pais'));
      await _settle(t);
      // só o da lista (a folha da psicóloga não leva)
      expect(find.text(_badge), findsOneWidget);
    });
  });

  group('Genograma: pessoa cadastrada pela paciente', () {
    GenogramPerson person(String id, String name, String? createdBy) =>
        GenogramPerson(
          id: id,
          clinicId: 'c',
          patientId: 'p1',
          createdBy: createdBy,
          fullName: name,
          relationshipToPatient: 'mother',
          gender: GenogramGender.female,
          isDeceased: false,
          isSensitive: false,
          createdAt: DateTime(2024),
          updatedAt: DateTime(2024),
        );

    Future<void> abrir(WidgetTester t, GenogramPerson p,
        {String? patientProfileId = 'prof-paciente'}) async {
      _tall(t);
      final data = GenogramData(people: [p], relationships: const []);
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => GenogramPersonDetailPage(
              role: ProfileRole.psychologist, personId: p.id, patientId: 'p1'),
        ),
      ]);
      addTearDown(router.dispose);
      await t.pumpWidget(ProviderScope(
        overrides: [
          staffGenogramProvider(const StaffGenogramContext(
                  role: ProfileRole.psychologist, patientId: 'p1'))
              .overrideWith((ref) async => data),
          genogramPersonDetailProvider(p.id).overrideWith((ref) async => p),
          timelineEventsForPersonProvider(TimelineEventsForPersonContext(
                  patientId: 'p1', personId: p.id))
              .overrideWith((ref) async => const []),
          patientDetailProvider('p1').overrideWith((ref) async => Patient(
              id: 'p1',
              fullName: 'Marina Exemplo',
              profileId: patientProfileId)),
          patientsDataCompletionProvider.overrideWith((ref) async => const {}),
        ],
        child: MaterialApp.router(routerConfig: router, theme: AppTheme.light),
      ));
      await _settle(t);
    }

    testWidgets('criada pela paciente: selo e frase', (t) async {
      await abrir(t, person('a', 'Ana Exemplo', 'prof-paciente'));
      expect(find.text(_badge), findsOneWidget);
      expect(find.byKey(const Key('genogram_written_by_patient_text')),
          findsOneWidget);
    });

    testWidgets('criada pela equipe: sem selo', (t) async {
      await abrir(t, person('b', 'Bia Exemplo', 'prof-psicologa'));
      expect(find.text(_badge), findsNothing);
    });

    testWidgets('sem autoria gravada: sem selo', (t) async {
      await abrir(t, person('c', 'Cris Exemplo', null));
      expect(find.text(_badge), findsNothing);
    });

    testWidgets('paciente sem perfil (convite pendente): sem selo', (t) async {
      await abrir(t, person('d', 'Duda Exemplo', 'prof-paciente'),
          patientProfileId: null);
      expect(find.text(_badge), findsNothing);
    });
  });
}
