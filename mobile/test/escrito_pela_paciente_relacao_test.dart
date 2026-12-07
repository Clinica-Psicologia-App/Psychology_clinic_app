// F2: selo "Escrito pela paciente" na relação do genograma (visão da
// psicóloga). Autoria = created_by comparado ao perfil da paciente. FICTÍCIO.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_data.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_relationship.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_relationship_type.dart';
import 'package:terapia_esquema/features/genogram/presentation/genogram_relationship_detail_page.dart';
import 'package:terapia_esquema/features/genogram/providers/genogram_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

const _badge = 'Escrito pela paciente';

GenogramRelationship _rel(String? createdBy) => GenogramRelationship(
      id: 'r1',
      clinicId: 'c',
      patientId: 'p1',
      createdBy: createdBy,
      personAId: 'a',
      personBId: 'b',
      relationshipType: GenogramRelationshipType.parentChild,
      isSensitive: false,
      createdAt: DateTime(2024),
      // editada depois (por quem for): o created_by não muda
      updatedAt: DateTime(2026, 12, 5),
    );

Future<void> _abrir(
  WidgetTester t,
  GenogramRelationship rel,
  Future<Patient?> Function() patient,
) async {
  t.view.physicalSize = const Size(900, 3000);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final router = GoRouter(routes: [
    GoRoute(
      path: '/',
      builder: (_, __) => const GenogramRelationshipDetailPage(
          role: ProfileRole.psychologist,
          relationshipId: 'r1',
          patientId: 'p1'),
    ),
  ]);
  addTearDown(router.dispose);
  await t.pumpWidget(ProviderScope(
    overrides: [
      genogramRelationshipDetailProvider('r1').overrideWith((ref) async => rel),
      staffGenogramProvider(const StaffGenogramContext(
              role: ProfileRole.psychologist, patientId: 'p1'))
          .overrideWith((ref) async =>
              GenogramData(people: const [], relationships: [rel])),
      patientDetailProvider('p1').overrideWith((ref) => patient()),
      patientsDataCompletionProvider.overrideWith((ref) async => const {}),
    ],
    child: MaterialApp.router(routerConfig: router, theme: AppTheme.light),
  ));
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

const _paciente =
    Patient(id: 'p1', fullName: 'Marina Exemplo', profileId: 'prof-paciente');

void main() {
  testWidgets('criada pela paciente (e editada depois): selo', (t) async {
    await _abrir(t, _rel('prof-paciente'), () async => _paciente);
    expect(find.text(_badge), findsOneWidget);
  });

  testWidgets('criada pela psicóloga: sem selo', (t) async {
    await _abrir(t, _rel('prof-psicologa'), () async => _paciente);
    expect(find.text(_badge), findsNothing);
  });

  testWidgets('sem autoria gravada: sem selo', (t) async {
    await _abrir(t, _rel(null), () async => _paciente);
    expect(find.text(_badge), findsNothing);
  });

  testWidgets('paciente sem perfil (convite pendente): sem selo', (t) async {
    await _abrir(t, _rel('prof-paciente'),
        () async => const Patient(id: 'p1', fullName: 'Marina Exemplo'));
    expect(find.text(_badge), findsNothing);
  });

  testWidgets('perfil que carrega DEPOIS da relação faz o selo aparecer',
      (t) async {
    final profile = Completer<Patient?>();
    await _abrir(t, _rel('prof-paciente'), () => profile.future);
    expect(find.text('Pessoas envolvidas'), findsOneWidget);
    expect(find.text(_badge), findsNothing);
    profile.complete(_paciente);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
    expect(find.text(_badge), findsOneWidget);
  });
}
