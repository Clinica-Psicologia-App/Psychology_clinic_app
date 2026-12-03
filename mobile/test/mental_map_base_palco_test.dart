// Base do palco da constelação: o bloco de baixo (Paciente · N áreas ativas,
// resumo e as três camadas) não pode ficar por cima dos nós. Dados fictícios.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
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

Future<void> _pump(WidgetTester t, double w, double scale, bool dark) async {
  t.view.physicalSize = Size(w, 4200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final data = fullMapData();
  await t.pumpWidget(ProviderScope(
    overrides: [
      authControllerProvider.overrideWith((ref) => FakeMapAuth(mapPsiProfile)),
      patientDetailProvider('pac-1').overrideWith(
        (ref) => const Patient(id: 'pac-1', fullName: 'Marina Silveira'),
      ),
      staffMentalMapProvider(_ctx).overrideWith((ref) async => data),
    ],
    child: MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: const StaffPatientMentalMapPage(
        role: ProfileRole.psychologist,
        patientId: 'pac-1',
      ),
    ),
  ));
  for (var i = 0; i < 22; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  for (final dark in [false, true]) {
    for (final w in [360.0, 412.0]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets(
            'base do palco sem sobreposição: $w px, texto $scale, '
            '${dark ? 'escuro' : 'claro'}', (t) async {
          await _pump(t, w, scale, dark);
          expect(t.takeException(), isNull);
          final stage = find.byType(MentalMapConstellationStage);
          final texts = find.descendant(of: stage, matching: find.byType(Text));
          Rect rectOf(Finder f) => t.getRect(f.first);

          final hudName = texts.evaluate().where((e) {
            final d = (e.widget as Text).data ?? '';
            return d.startsWith('Paciente ') && d.contains('áreas ativas');
          });
          expect(hudName, isNotEmpty);
          final hudTop = hudName
              .map((e) => t.getRect(find.byWidget(e.widget)).top)
              .reduce((a, b) => a < b ? a : b);

          // nenhum texto de nó (título/legenda) toca o bloco de baixo
          final pillsAll =
              find.descendant(of: stage, matching: find.byType(MapLayerPill));
          final hudBottom = [
            for (var i = 0; i < 3; i++) t.getRect(pillsAll.at(i)).bottom
          ].reduce((a, b) => a > b ? a : b);
          final nodes = t.widget<MentalMapConstellationStage>(stage).nodes;
          for (final n in nodes) {
            for (final label in [n.title, n.subtitle]) {
              final f = find.descendant(of: stage, matching: find.text(label));
              for (var i = 0; i < f.evaluate().length; i++) {
                // "Esquemas" também é o nome de uma camada (pílula)
                if (find
                    .ancestor(
                        of: f.at(i), matching: find.byType(MapLayerPill))
                    .evaluate()
                    .isNotEmpty) {
                  continue;
                }
                final r = t.getRect(f.at(i));
                final overlaps = r.bottom > hudTop - 2 && r.top < hudBottom;
                expect(overlaps, isFalse,
                    reason: '"$label" $r invade o bloco de baixo '
                        '($hudTop..$hudBottom)');
              }
            }
          }
          // as três pílulas ficam numa só linha, dentro da largura
          final pills = find.byType(MapLayerPill);
          final inStage = find.descendant(of: stage, matching: pills);
          expect(inStage, findsNWidgets(3));
          final tops = [for (var i = 0; i < 3; i++) rectOf(inStage.at(i)).top];
          expect(tops.toSet().length, 1, reason: 'pílulas em linhas diferentes');
          for (var i = 0; i < 3; i++) {
            final r = rectOf(inStage.at(i));
            expect(r.left, greaterThanOrEqualTo(0));
            expect(r.right, lessThanOrEqualTo(w));
          }
        });
      }
    }
  }

  testWidgets('os anéis não anunciam NÚCLEO/HISTÓRIA/PLANO ao leitor de tela',
      (t) async {
    final handle = t.ensureSemantics();
    await _pump(t, 360, 1.0, false);
    for (final nome in ['NÚCLEO', 'HISTÓRIA', 'PLANO']) {
      expect(find.bySemanticsLabel(RegExp('^$nome\$', caseSensitive: false)),
          findsNothing);
      expect(find.textContaining(nome), findsNothing);
    }
    handle.dispose();
  });
}
