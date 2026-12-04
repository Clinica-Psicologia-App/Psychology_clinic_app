// Mapa mental: ao abrir, o palco é a tela inteira (nada abaixo dele), com o
// cabeçalho, os círculos e o bloco de baixo sem se tocar; ícones da barra de
// status legíveis. Dados fictícios.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/mental_map/presentation/patient_mental_map_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/constellation/constellation_stage.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/glass/map_night.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

import 'support_mapa_lab_fixture.dart';

const _ctx = StaffMentalMapContext(
  role: ProfileRole.psychologist,
  patientId: 'pac-1',
);

Future<void> _pump(
  WidgetTester t, {
  required Size size,
  double scale = 1.0,
  double inset = 0,
  bool patient = false,
  bool dark = false,
  bool reduce = false,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.view.padding = FakeViewPadding(top: 24, bottom: inset);
  t.view.viewPadding = FakeViewPadding(top: 24, bottom: inset);
  addTearDown(t.view.reset);
  final profile = patient ? mapPatientProfile : mapPsiProfile;
  await t.pumpWidget(ProviderScope(
    overrides: [
      authControllerProvider.overrideWith((ref) => FakeMapAuth(profile)),
      patientDetailProvider('pac-1').overrideWith(
        (ref) => const Patient(id: 'pac-1', fullName: 'Marina Silveira'),
      ),
      if (patient) ...[
        myPatientIdProvider.overrideWith((ref) => 'pac-1'),
        myMentalMapProvider.overrideWith(() => FakeMyMap(fullMapData())),
      ] else
        staffMentalMapProvider(_ctx).overrideWith((ref) async => fullMapData()),
    ],
    child: MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: reduce,
        ),
        child: child!,
      ),
      home: patient
          ? const PatientMentalMapPage()
          : const StaffPatientMentalMapPage(
              role: ProfileRole.psychologist,
              patientId: 'pac-1',
            ),
    ),
  ));
  for (var i = 0; i < 40; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Estilo do sistema no topo da tela (o mesmo ponto que o Flutter consulta).
Brightness? statusNoTopo(WidgetTester t, double w) {
  final layer = t.binding.renderViews.first.debugLayer;
  return layer
      ?.find<SystemUiOverlayStyle>(Offset(w / 2, 0))
      ?.statusBarIconBrightness;
}

void main() {
  // Mede por retângulos: bloco de baixo (resumo e pílulas) dentro do palco,
  // acima da barra de gestos e sem tocar círculo, rótulo ou cabeçalho.
  void conferir(WidgetTester t, Size size, double inset,
      {required bool patient}) {
    expect(t.takeException(), isNull);
    final stageF = find.byType(MentalMapConstellationStage);
    final palco = t.getRect(stageF);
    expect(palco.top, 0);
    expect(palco.bottom, greaterThanOrEqualTo(size.height),
        reason: 'o palco cobre a tela');
    final lista = t.widget<ListView>(find.byType(ListView).first);
    expect((lista.childrenDelegate as SliverChildListDelegate).children,
        hasLength(1),
        reason: 'nada abaixo do mapa');
    final hudName = find.descendant(
        of: stageF, matching: find.textContaining('áreas ativas'));
    expect(hudName, findsOneWidget);
    final pills =
        find.descendant(of: stageF, matching: find.byType(MapLayerPill));
    var hud = t.getRect(hudName);
    for (var i = 0; i < 3; i++) {
      hud = hud.expandToInclude(t.getRect(pills.at(i)));
    }
    expect(hud.bottom, lessThanOrEqualTo(palco.bottom - inset),
        reason: 'bloco de baixo acima da barra de gestos');
    final zoom = t.getRect(find.descendant(
        of: stageF, matching: find.byIcon(Icons.filter_center_focus)));
    final nodes = t.widget<MentalMapConstellationStage>(stageF).nodes;
    var medidos = 0;
    for (final n in nodes) {
      for (final label in {n.title, if (!patient) n.subtitle}) {
        final f = find.descendant(of: stageF, matching: find.text(label));
        for (var i = 0; i < f.evaluate().length; i++) {
          if (find
              .ancestor(of: f.at(i), matching: find.byType(MapLayerPill))
              .evaluate()
              .isNotEmpty) {
            continue;
          }
          final r = t.getRect(f.at(i));
          medidos++;
          expect(r.overlaps(hud), isFalse,
              reason: '"$label" $r toca o bloco de baixo $hud');
          expect(r.top, greaterThanOrEqualTo(zoom.bottom - 4),
              reason: '"$label" $r sobe no cabeçalho $zoom');
          expect(r.left, greaterThanOrEqualTo(-.5), reason: label);
          expect(r.right, lessThanOrEqualTo(size.width + .5), reason: label);
        }
      }
    }
    expect(medidos, greaterThanOrEqualTo(9));
  }

  const tamanhos = [
    Size(360, 800),
    Size(412, 915),
    Size(1280, 800),
    Size(360, 640),
    Size(800, 360),
    Size(800, 1280),
    Size(1024, 1366),
  ];
  for (final patient in [false, true]) {
    for (final size in tamanhos) {
      for (final scale in const [1.0, 1.3]) {
        for (final inset in const [0.0, 24.0]) {
          testWidgets(
              '${patient ? 'paciente' : 'psicóloga'} '
              '${size.width.toInt()}x${size.height.toInt()}, texto $scale, '
              'inset ${inset.toInt()}: palco cobre a tela sem sobreposição',
              (t) async {
            await _pump(t,
                size: size, scale: scale, inset: inset, patient: patient);
            conferir(t, size, inset, patient: patient);
          });
        }
      }
    }
  }

  testWidgets('psicóloga: ícones claros no mapa escuro', (t) async {
    await _pump(t, size: const Size(412, 915));
    expect(statusNoTopo(t, 412), Brightness.light);
  });

  testWidgets('paciente (claro) usa ícones escuros', (t) async {
    await _pump(t, size: const Size(412, 915), patient: true);
    expect(statusNoTopo(t, 412), Brightness.dark);
  });

  testWidgets('paciente no tema escuro usa ícones claros', (t) async {
    await _pump(t, size: const Size(412, 915), patient: true, dark: true);
    expect(statusNoTopo(t, 412), Brightness.light);
  });
}
