// Avatar do cabeçalho da ficha acompanha o anel de preenchimento: círculo
// (iniciais, foto e ilustrado) com folga uniforme até a borda interna do anel.
// O cabeçalho compacto (>= 1024) não muda. Dados FICTÍCIOS.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/domain/patient_data_completion.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/patient_context_header.dart';
import 'package:terapia_esquema/features/patients/providers/patient_situation_providers.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/avatar_config.dart';
import 'package:terapia_esquema/features/profile/domain/avatar_type.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/presentation/widgets/avatar_artwork.dart';
import 'package:terapia_esquema/features/profile/presentation/widgets/user_avatar.dart';
import 'package:terapia_esquema/shared/widgets/app_header/app_header_scroll.dart';

Future<void> _abre(WidgetTester t, double largura,
    {AvatarType tipo = AvatarType.initials}) async {
  t.view.physicalSize = Size(largura, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await t.pumpWidget(ProviderScope(
    overrides: [
      patientDetailProvider.overrideWith((ref, id) async => Patient(
            id: 'p1',
            fullName: 'Elisa Moura',
            avatarType: tipo,
            avatarConfig:
                tipo == AvatarType.custom ? AvatarConfig.initial : null,
          )),
      patientsDataCompletionProvider.overrideWith((ref) async => {
            'p1': const PatientDataCompletion(
                patientId: 'p1',
                perfil: true,
                queixa: true,
                areas: true,
                historia: true,
                familia: true,
                questionarios: true),
          }),
      pendingInviteEmailsProvider.overrideWithValue(const <String>{}),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: AppHeaderScroll(
          header: const PatientContextHeader(
            patientId: 'p1',
            pageTitle: 'Linha do Tempo',
            role: ProfileRole.psychologist,
          ),
          body: ListView(children: const [SizedBox(height: 600)]),
        ),
      ),
    ),
  ));
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Finder get _avatar => find.descendant(
    of: find.byType(AppHeaderRing), matching: find.byType(UserAvatar));

void main() {
  for (final largura in const [412.0, 900.0]) {
    testWidgets('${largura.toInt()}: iniciais em círculo, folga >= 3 px',
        (t) async {
      await _abre(t, largura);
      expect(find.text('100'), findsOneWidget);
      final anel = t.getRect(find.byType(AppHeaderRing));
      final avatar = t.getRect(_avatar);
      expect(anel.size, const Size(68, 68));
      expect(avatar.size, const Size(50, 50));
      expect((avatar.center - anel.center).distance, lessThan(0.01));
      // Forma: o Container do UserAvatar é círculo (sem borderRadius).
      final caixa = t.widget<Container>(find
          .descendant(of: _avatar, matching: find.byType(Container))
          .first);
      final deco = caixa.decoration! as BoxDecoration;
      expect(deco.shape, BoxShape.circle);
      expect(deco.borderRadius, isNull);
      expect(find.descendant(of: _avatar, matching: find.text('EM')),
          findsOneWidget);
      // Borda interna do anel (geometria do AppHeaderRingPainter: raio 18 e
      // traço 2,6 numa grade de 40).
      final unit = anel.shortestSide / 40;
      final bordaInterna = 18 * unit - 1.3 * unit;
      final folga = bordaInterna - avatar.width / 2;
      expect(folga, greaterThanOrEqualTo(3));
      expect(folga, lessThan(4));
    });
  }

  testWidgets('412: avatar ilustrado continua círculo no anel', (t) async {
    await _abre(t, 412, tipo: AvatarType.custom);
    expect(t.getSize(_avatar), const Size(50, 50));
    expect(
        find.descendant(
            of: find.byType(AvatarArtwork), matching: find.byType(ClipOval)),
        findsOneWidget);
  });

  testWidgets('1280: cabeçalho compacto sem anel e sem mudança', (t) async {
    await _abre(t, 1280);
    expect(find.byType(AppHeaderRing), findsNothing);
    final avatar = t.widget<UserAvatar>(find.byType(UserAvatar));
    expect(avatar.size, 48);
    expect(avatar.borderRadius, BorderRadius.circular(10));
  });
}
