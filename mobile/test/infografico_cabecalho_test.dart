import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/shared/widgets/app_header/app_back_button.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/patient_infographic/domain/authorized_timeline_entry.dart';
import 'package:terapia_esquema/features/patient_infographic/domain/patient_infographic_data.dart';
import 'package:terapia_esquema/features/patient_infographic/presentation/infographic_pdf_preview_page.dart';
import 'package:terapia_esquema/features/patient_infographic/presentation/own_infographic_page.dart';
import 'package:terapia_esquema/features/patient_infographic/presentation/patient_infographic_page.dart';
import 'package:terapia_esquema/features/patient_infographic/providers/own_infographic_providers.dart';
import 'package:terapia_esquema/features/patient_infographic/providers/patient_infographic_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

const _pid = 'pat';

const _data = PatientInfographicData(
  header: InfographicHeader(
    name: 'Marina Exemplo',
    avatarInitials: 'ME',
    facts: [InfographicFact(Icons.person_outline, '34 anos')],
  ),
  timeline: [
    InfographicTimelineEntry(
        periodLabel: '2010', description: 'Mudou-se de cidade.'),
  ],
  closingLine: 'Material de apoio.',
);

const _entries = [
  AuthorizedTimelineEntry(
      id: 'a', title: 'Mudança de cidade (fictício)', periodLabel: '2010'),
];

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(360, 760),
  double scale = 1.3,
  VoidCallback? onRefresh,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      patientInfographicProvider.overrideWith((ref, ctx) {
        onRefresh?.call();
        return _data;
      }),
      ownInfographicTimelineProvider(_pid).overrideWith((ref) async => _entries),
      myPatientIdProvider.overrideWith((ref) async => _pid),
      patientDetailProvider(_pid).overrideWith((ref) async =>
          const Patient(id: _pid, fullName: 'Marina Exemplo')),
      patientsDataCompletionProvider.overrideWith((ref) async => const {}),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: page,
    ),
  ));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  setUpAll(() async {
    for (final f in ['Regular', 'Bold']) {
      await ui.loadFontFromList(
          File('assets/fonts/Poppins-$f.ttf').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  const psi =
      PatientInfographicPage(role: ProfileRole.psychologist, patientId: _pid);
  final sizes = {
    '360': const Size(360, 760),
    '412': const Size(412, 860),
    '1280': const Size(1280, 800),
  };

  for (final e in sizes.entries) {
    testWidgets('psicóloga ${e.key}: título, paciente e voltar no cabeçalho',
        (tester) async {
      await _pump(tester, psi, size: e.value);
      expect(find.text('Infográfico'), findsOneWidget);
      expect(find.text('Marina Exemplo'), findsWidgets);
      expect(find.byType(AppBackButton), findsOneWidget);
      // Conteúdo e exportação continuam.
      expect(find.text('Material de apoio'), findsOneWidget);
      expect(find.text('Imagem'), findsOneWidget);
      expect(find.text('PDF'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('paciente ${e.key}: cabeçalho padrão sem estouro',
        (tester) async {
      await _pump(tester, const OwnInfographicPage(), size: e.value);
      // Na web larga o cabeçalho é a barra compacta (nome do paciente, sem
      // título), igual às demais telas do paciente.
      if (e.value.width < 1024) {
        expect(find.text('Meu infográfico'), findsOneWidget);
      } else {
        expect(find.text('Marina Exemplo'), findsWidgets);
      }
      expect(find.byType(AppBackButton), findsOneWidget);
      expect(find.text('Linha do tempo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('psicóloga: "Atualizar" no cabeçalho recarrega o infográfico',
      (tester) async {
    var loads = 0;
    await _pump(tester, psi, onRefresh: () => loads++);
    final before = loads;
    await tester.tap(find.byTooltip('Atualizar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(loads, greaterThan(before));
  });

  testWidgets('prévia do PDF: cabeçalho padrão só com o título',
      (tester) async {
    await _pump(
      tester,
      InfographicPdfPreviewPage(
        pdfBytes: Uint8List(0),
        fileName: 'x',
        viewerBuilder: (_, __) => const Center(child: Text('visualizador')),
      ),
    );
    expect(find.text('Prévia do PDF'), findsOneWidget);
    expect(find.text('Marina Exemplo'), findsNothing);
    expect(find.byType(AppBackButton), findsOneWidget);
    expect(find.text('Compartilhar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
