// Mapa mental: o fundo vai até a borda inferior (sem faixa clara sob a barra
// de gestos) na carga, no erro e depois dela; o fim do conteúdo rolável fica
// acima do inset. Dados fictícios.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/errors/app_exception.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_data.dart';
import 'package:terapia_esquema/features/mental_map/presentation/patient_mental_map_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/glass/map_night.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/map_entry_state.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

import 'support_mapa_lab_fixture.dart';

const _ctx = StaffMentalMapContext(
  role: ProfileRole.psychologist,
  patientId: 'pac-1',
);
const _h = 832.0;
const _inset = 24.0;

class _PendingMyMap extends MyMentalMapNotifier {
  _PendingMyMap(this.c);
  final Completer<MentalMapData> c;
  @override
  Future<MentalMapData> build() => c.future;
}

class _FailingMyMap extends MyMentalMapNotifier {
  @override
  Future<MentalMapData> build() async =>
      throw AppException(code: AppExceptionCodes.network, message: 'sem rede');
}

enum _Estado { carga, erro, pronto }

Future<void> _pump(
  WidgetTester t, {
  required bool patient,
  required _Estado estado,
  bool dark = false,
}) async {
  t.view.physicalSize = const Size(412, _h);
  t.view.devicePixelRatio = 1;
  t.view.padding = const FakeViewPadding(top: 24, bottom: _inset);
  t.view.viewPadding = const FakeViewPadding(top: 24, bottom: _inset);
  addTearDown(t.view.reset);
  final pending = Completer<MentalMapData>();
  addTearDown(() {
    if (!pending.isCompleted) pending.complete(fullMapData());
  });
  final profile = patient ? mapPatientProfile : mapPsiProfile;
  await t.pumpWidget(ProviderScope(
    overrides: [
      authControllerProvider.overrideWith((ref) => FakeMapAuth(profile)),
      patientDetailProvider('pac-1').overrideWith(
        (ref) => const Patient(id: 'pac-1', fullName: 'Marina Silveira'),
      ),
      if (patient) ...[
        myPatientIdProvider.overrideWith((ref) => 'pac-1'),
        myMentalMapProvider.overrideWith(() => switch (estado) {
              _Estado.carga => _PendingMyMap(pending),
              _Estado.erro => _FailingMyMap(),
              _Estado.pronto => FakeMyMap(fullMapData()),
            }),
      ] else
        staffMentalMapProvider(_ctx).overrideWith((ref) async {
          switch (estado) {
            case _Estado.carga:
              return pending.future;
            case _Estado.erro:
              throw AppException(
                  code: AppExceptionCodes.network, message: 'sem rede');
            case _Estado.pronto:
              return fullMapData();
          }
        }),
    ],
    child: MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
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

Color _fundoDaTela(WidgetTester t) =>
    t.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor!;

void _sobreOBase(WidgetTester t, {required Color esperado}) {
  // O Scaffold (que aparece sob qualquer faixa) tem a cor do próprio mapa.
  expect(_fundoDaTela(t), esperado);
}

void main() {
  for (final patient in [false, true]) {
    final quem = patient ? 'paciente' : 'psicóloga';

    testWidgets('$quem, carga: o fundo do mapa chega à borda inferior',
        (t) async {
      await _pump(t, patient: patient, estado: _Estado.carga);
      final overlay = t.getRect(find.byKey(const ValueKey('map-overlay')));
      expect(overlay.bottom, _h, reason: 'overlay até a borda inferior');
      expect(overlay.top, 0);
      _sobreOBase(t, esperado: const Color(0xFFEFF6FF));
    });

    testWidgets('$quem, erro: o fundo chega à borda e o botão fica acima',
        (t) async {
      await _pump(t, patient: patient, estado: _Estado.erro);
      final overlay = t.getRect(find.byKey(const ValueKey('map-overlay')));
      expect(overlay.bottom, _h);
      expect(find.byKey(MapEntryGate.errorKey), findsOneWidget);
      expect(t.getRect(find.byKey(MapEntryGate.retryKey)).bottom,
          lessThanOrEqualTo(_h - _inset));
    });

    testWidgets('$quem, depois da carga: base do mapa e fim acima do inset',
        (t) async {
      await _pump(t, patient: patient, estado: _Estado.pronto);
      final lista = find.byType(ListView).first;
      expect(t.getRect(lista).bottom, _h, reason: 'a lista vai até a borda');
      expect(t.getRect(find.byType(ColoredBox).first).bottom, _h);
      _sobreOBase(t, esperado: const Color(0xFFEFF6FF));
      final pos = t.state<ScrollableState>(find.descendant(
              of: lista, matching: find.byType(Scrollable)).first)
          .position;
      pos.jumpTo(pos.maxScrollExtent);
      await t.pump(const Duration(milliseconds: 200));
      expect(t.getRect(find.byType(MapNight).last).bottom,
          lessThanOrEqualTo(_h - _inset),
          reason: 'o último conteúdo não fica sob a barra de gestos');
    });
  }

  // Tema escuro: carga, erro e pronto também chegam à borda, na cor escura.
  for (final estado in _Estado.values) {
    testWidgets('tema escuro, ${estado.name}: base escura, sem faixa clara',
        (t) async {
      await _pump(t, patient: false, estado: estado, dark: true);
      _sobreOBase(t, esperado: kMapNavy);
      if (estado == _Estado.pronto) {
        expect(find.byKey(const ValueKey('map-overlay')), findsNothing);
        expect(t.getRect(find.byType(ListView).first).bottom, _h);
      } else {
        expect(t.getRect(find.byKey(const ValueKey('map-overlay'))).bottom, _h);
      }
    });
  }

  // Ícones da barra do sistema (lidos no topo da tela, como o Flutter faz) em
  // carga e erro, nos dois perfis, claro e escuro.
  for (final patient in [false, true]) {
    for (final dark in [false, true]) {
      for (final estado in [_Estado.carga, _Estado.erro]) {
        final quem = patient ? 'paciente' : 'psicóloga';
        testWidgets(
            '$quem, tema ${dark ? 'escuro' : 'claro'}, ${estado.name}: '
            'ícones da barra de status legíveis', (t) async {
          await _pump(t, patient: patient, estado: estado, dark: dark);
          final estilo = t.binding.renderViews.first.debugLayer
              ?.find<SystemUiOverlayStyle>(const Offset(200, 0));
          // fundo escuro (psicóloga sempre; paciente só no tema escuro):
          // ícones claros; fundo claro: ícones escuros.
          final fundoEscuro = !patient || dark;
          expect(estilo, isNotNull);
          expect(estilo!.statusBarIconBrightness,
              fundoEscuro ? Brightness.light : Brightness.dark);
        });
      }
    }
  }
}
