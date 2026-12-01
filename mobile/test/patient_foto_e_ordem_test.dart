// F2: foto do paciente em círculo perfeito dentro do anel de progresso.
// F3: cartão "Liberações" aparece antes de Idade/Nascimento na ficha.
// F5: avatar de personagem (custom) também em círculo dentro do anel.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:terapia_esquema/features/patients/presentation/patient_details_page.dart';
import 'package:terapia_esquema/features/patients/presentation/releases/releases_entry_card.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/patient_registration_widgets.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/avatar_config.dart';
import 'package:terapia_esquema/features/profile/domain/avatar_type.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/presentation/widgets/user_avatar.dart';

import 'psychologist_desktop_fixtures.dart';

const _phone = Size(360, 780);
const _inset = 32.0;

void _view(WidgetTester tester) {
  tester.view.physicalSize = _phone;
  tester.view.devicePixelRatio = 1.0;
  tester.view.padding = const FakeViewPadding(top: _inset);
  tester.view.viewPadding = const FakeViewPadding(top: _inset);
  addTearDown(tester.view.reset);
}

Future<void> _settle(WidgetTester tester, [int n = 15]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('F2 — foto do paciente em círculo e cache correto', () {
    testWidgets('foto: BoxShape.circle, cacheWidth usa densidade, sem cacheHeight',
        (tester) async {
      // Densidade 3× (típico celular moderno) para conferir o cálculo de px.
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      const avatarSize = 48.0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UserAvatar.parts(
            fullName: 'Marina Exemplo',
            initials: 'ME',
            role: ProfileRole.patient,
            avatarType: AvatarType.photo,
            photoUrl: 'https://cdn.exemplo.com/foto.jpg',
            avatarConfig: null,
            size: avatarSize,
            borderRadius: BorderRadius.circular(99), // ignorado para foto
          ),
        ),
      ));

      // Container externo deve usar BoxShape.circle.
      final container = tester.firstWidget<Container>(
        find.descendant(
          of: find.byType(UserAvatar),
          matching: find.byType(Container),
        ),
      );
      expect(
        (container.decoration! as BoxDecoration).shape,
        BoxShape.circle,
        reason: 'foto sempre em círculo, independente do borderRadius',
      );

      // Image.network com cacheWidth cria ResizeImage wrapping NetworkImage.
      // Verifica width = size × density × 1.5 e height = null (sem distorção).
      final img = tester.firstWidget<Image>(find.byType(Image));
      final provider = img.image;
      expect(provider, isA<ResizeImage>(),
          reason: 'cacheWidth deve ser passado como ResizeImage');
      final resize = provider as ResizeImage;
      expect(resize.width, (avatarSize * 3.0 * 1.5).round(),
          reason: 'cacheWidth deve incluir a densidade do dispositivo');
      expect(resize.height, isNull,
          reason: 'height null para não distorcer foto não-quadrada');
    });

    testWidgets('iniciais respeitam o borderRadius passado', (tester) async {
      const br = BorderRadius.all(Radius.circular(14));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UserAvatar.parts(
            fullName: 'Marina Exemplo',
            initials: 'ME',
            role: ProfileRole.patient,
            avatarType: AvatarType.initials,
            size: 48,
            borderRadius: br,
          ),
        ),
      ));

      final container = tester.firstWidget<Container>(
        find.descendant(
          of: find.byType(UserAvatar),
          matching: find.byType(Container),
        ),
      );
      expect(
        (container.decoration! as BoxDecoration).borderRadius,
        br,
        reason: 'iniciais mantêm o borderRadius — sem mudança de comportamento',
      );
    });
  });

  group('F5 — avatar de personagem (custom) é sempre círculo', () {
    testWidgets('custom ignora borderRadius e usa BoxShape.circle', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UserAvatar.parts(
            fullName: 'Marina Exemplo',
            initials: 'ME',
            role: ProfileRole.patient,
            avatarType: AvatarType.custom,
            avatarConfig: AvatarConfig.initial, // personagem padrão
            size: 48,
            borderRadius: BorderRadius.circular(99), // deve ser ignorado para custom
          ),
        ),
      ));

      final container = tester.firstWidget<Container>(
        find.descendant(
          of: find.byType(UserAvatar),
          matching: find.byType(Container),
        ),
      );
      expect(
        (container.decoration! as BoxDecoration).shape,
        BoxShape.circle,
        reason: 'personagem sempre em círculo, igual à foto',
      );
    });

    testWidgets('custom sem borderRadius também usa BoxShape.circle', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UserAvatar.parts(
            fullName: 'Marina Exemplo',
            initials: 'ME',
            role: ProfileRole.patient,
            avatarType: AvatarType.custom,
            avatarConfig: AvatarConfig.initial,
            size: 48,
          ),
        ),
      ));

      final container = tester.firstWidget<Container>(
        find.descendant(
          of: find.byType(UserAvatar),
          matching: find.byType(Container),
        ),
      );
      expect((container.decoration! as BoxDecoration).shape, BoxShape.circle);
    });
  });

  group('F3 — ordem dos cartões na ficha da psicóloga', () {
    testWidgets('"Liberações" aparece acima de Idade/Nascimento', (tester) async {
      _view(tester);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

      await tester.pumpWidget(psiApp(
        GoRouter(routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => const PatientDetailsPage(
              role: ProfileRole.psychologist,
              patientId: 'p3',
            ),
          ),
        ]),
        completion: psiCompletion,
        overrides: [
          patientDetailProvider.overrideWith((ref, id) async => psiMarina()),
          patientVitalsProvider.overrideWith(
              (ref, id) async => psiVitals),
        ],
      ));
      await _settle(tester, 20);
      expect(tester.takeException(), isNull);

      // Ambos os widgets devem estar presentes sem rolar.
      expect(find.byType(ReleasesEntryCard), findsOneWidget);
      expect(find.byType(PatientIdentificationSummary), findsOneWidget);

      final relY = tester.getTopLeft(find.byType(ReleasesEntryCard)).dy;
      final idY = tester.getTopLeft(find.byType(PatientIdentificationSummary)).dy;

      expect(
        relY,
        lessThan(idY),
        reason: '"Liberações" deve vir antes de Idade/Nascimento na ficha',
      );
    });
  });
}
