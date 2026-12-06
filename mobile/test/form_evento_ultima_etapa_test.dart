// Formulário de novo evento: botões da última etapa. Dados fictícios.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_data.dart';
import 'package:terapia_esquema/features/genogram/providers/genogram_providers.dart';
import 'package:terapia_esquema/features/patient_timeline/data/patient_timeline_repository.dart';
import 'package:terapia_esquema/features/patient_timeline/domain/patient_timeline_event.dart';
import 'package:terapia_esquema/features/patient_timeline/domain/patient_timeline_event_input.dart';
import 'package:terapia_esquema/features/patient_timeline/presentation/patient_timeline_event_form_page.dart';
import 'package:terapia_esquema/features/patient_timeline/providers/patient_timeline_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

import 'psychologist_desktop_fixtures.dart';

class _Repo implements PatientTimelineRepository {
  final created = <PatientTimelineEventInput>[];

  PatientTimelineEvent _fake(String id, PatientTimelineEventInput i) =>
      PatientTimelineEvent(
        id: id,
        clinicId: 'c1',
        patientId: 'p1',
        title: i.title.trim(),
        isSensitive: false,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

  @override
  Future<List<PatientTimelineEvent>> listForPatient(String patientId) async =>
      [];

  @override
  Future<PatientTimelineEvent?> getById(String id) async => null;

  @override
  Future<({String patientId, String clinicId})> resolvePatientContext({
    String? patientId,
  }) async =>
      (patientId: patientId ?? 'p1', clinicId: 'c1');

  @override
  Future<PatientTimelineEvent> create({
    required String clinicId,
    required String patientId,
    required PatientTimelineEventInput input,
    String? createdBy,
  }) async {
    created.add(input);
    return _fake('novo', input);
  }

  @override
  Future<PatientTimelineEvent> update({
    required String id,
    required PatientTimelineEventInput input,
  }) async =>
      _fake(id, input);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Repo que pausa em resolvePatientContext até [gate] ser completado.
class _SlowRepo extends _Repo {
  _SlowRepo(this.gate);
  final Completer<void> gate;

  @override
  Future<({String patientId, String clinicId})> resolvePatientContext({
    String? patientId,
  }) async {
    await gate.future;
    return (patientId: patientId ?? 'p1', clinicId: 'c1');
  }
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _openForm(WidgetTester t, _Repo repo) async {
  t.view.physicalSize = const Size(412, 915);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  const ctx = StaffGenogramContext(
    role: ProfileRole.psychologist,
    patientId: 'p1',
  );
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => const PatientTimelineEventFormPage(
          role: ProfileRole.psychologist,
          patientId: 'p1',
        ),
      ),
    ],
  );
  await t.pumpWidget(psiApp(
    router,
    overrides: [
      patientTimelineRepositoryProvider.overrideWithValue(repo),
      staffGenogramProvider(ctx).overrideWith(
        (ref) async => const GenogramData(people: [], relationships: []),
      ),
    ],
  ));
  await _settle(t);
}

/// Preenche o mínimo obrigatório e avança até a última etapa.
Future<void> _goToLastStep(WidgetTester t) async {
  // etapa da vida (chip) + título
  await t.tap(find.byKey(const ValueKey('psy-stage-Infância')));
  await _settle(t);
  await t.enterText(find.byKey(const ValueKey('psy-title')), 'Evento teste');
  await _settle(t);
  for (var i = 0; i < PatientTimelineEventForm.stepCount - 1; i++) {
    await t.tap(find.byKey(const ValueKey('psy-flow-next')));
    await _settle(t);
  }
}

void main() {
  Finder key(String k) => find.byKey(ValueKey(k));

  testWidgets('etapa inicial (0): Salvar + Avançar, sem Concluir', (t) async {
    final repo = _Repo();
    await _openForm(t, repo);
    expect(key('psy-flow-save'), findsOneWidget);
    expect(key('psy-flow-next'), findsOneWidget);
    expect(key('psy-flow-finish'), findsNothing);
  });

  testWidgets('última etapa (5): Concluir sem Avançar nem Salvar', (t) async {
    final repo = _Repo();
    await _openForm(t, repo);
    for (var i = 0; i < PatientTimelineEventForm.stepCount - 1; i++) {
      await t.tap(key('psy-flow-next'));
      await _settle(t);
    }
    expect(key('psy-flow-finish'), findsOneWidget);
    expect(key('psy-flow-next'), findsNothing);
    expect(key('psy-flow-save'), findsNothing);
  });

  testWidgets('Concluir chama o repositório e salva o evento', (t) async {
    final repo = _Repo();
    await _openForm(t, repo);
    await _goToLastStep(t);
    await t.tap(key('psy-flow-finish'));
    await _settle(t);
    expect(repo.created, hasLength(1));
    expect(repo.created.first.title, 'Evento teste');
  });

  testWidgets('Concluir fica bloqueado durante a gravação', (t) async {
    final gate = Completer<void>();
    final repo = _SlowRepo(gate);
    await _openForm(t, repo);
    await _goToLastStep(t);
    await t.tap(key('psy-flow-finish'));
    await t.pump(); // inicia _save; setState(_saving=true) + await resolvePatientContext
    expect(
      t.widget<FilledButton>(key('psy-flow-finish')).onPressed,
      isNull,
      reason: 'botão deve estar desabilitado enquanto salva',
    );
    gate.complete();
    await _settle(t);
    expect(repo.created, hasLength(1));
  });
}
