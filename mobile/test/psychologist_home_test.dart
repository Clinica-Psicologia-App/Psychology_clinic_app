import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/features/auth/presentation/role_home_shell.dart';
import 'package:terapia_esquema/features/auth/presentation/widgets/home_library_section.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/clinic_entitlements/domain/clinic_feature_entitlement.dart';
import 'package:terapia_esquema/features/clinic_entitlements/providers/clinic_entitlements_providers.dart';
import 'package:terapia_esquema/features/patient_invitations/domain/patient_invitation.dart';
import 'package:terapia_esquema/features/patient_invitations/domain/patient_invitation_status.dart';
import 'package:terapia_esquema/features/patient_invitations/providers/patient_invitations_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/avatar_config.dart';
import 'package:terapia_esquema/features/profile/domain/avatar_type.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';
import 'package:terapia_esquema/features/profile/presentation/widgets/avatar_artwork.dart';

/// A home do profissional já quebrou por inteiro por um erro de layout
/// (`CrossAxisAlignment.stretch` num Row de altura ilimitada dentro do
/// ListView), deixando a tela em branco. Estes testes renderizam a tela de
/// verdade para que uma falha dessas apareça aqui, e não no aparelho.
void main() {
  testWidgets('home do psicólogo renderiza sem erro de layout', (tester) async {
    await _pumpHome(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Meus pacientes'), findsOneWidget);
    expect(find.text('Avaliação e recursos'), findsNothing);
    expect(find.textContaining('Carteira'), findsNothing);
  });

  testWidgets('pacientes já aparecem, com resumo e "Ver todos"',
      (tester) async {
    await _pumpHome(tester);

    expect(find.text('2 pacientes · 1 convite'), findsOneWidget);
    expect(find.text('Ver todos'), findsOneWidget);
    expect(find.text('Roberto Paciente'), findsOneWidget);
    expect(find.text('Maria Paciente'), findsOneWidget);
    // O menu antigo saiu; os recursos só aparecem na Biblioteca do fim.
    expect(find.text('Resultados'), findsNothing);
    _onlyInLibrary('Recursos terapêuticos');
  });

  testWidgets('"Liberar para paciente" não está mais na tela inicial',
      (tester) async {
    await _pumpHome(tester);

    expect(find.text('Liberar para paciente'), findsNothing);
    expect(find.text('Meus questionários'), findsNothing);
  });

  testWidgets('o quadro da semana e o painel de números saíram',
      (tester) async {
    await _pumpHome(tester);

    // Rótulos do painel antigo e as iniciais dos dias da semana.
    _onlyInLibrary('Questionários');
    expect(find.text('D'), findsNothing);
    expect(find.text('T'), findsNothing);
  });

  testWidgets('saudação usa o primeiro nome do profissional', (tester) async {
    await _pumpHome(tester);

    expect(find.textContaining('Bruno'), findsWidgets);
    // O cartão institucional antigo expunha o e-mail sem necessidade.
    expect(find.textContaining('psicologo@example.com'), findsNothing);
  });

  // O cabeçalho já desenhou um círculo com a inicial na mão, e por isso
  // ignorava a foto e o avatar geométrico que o usuário tinha escolhido.
  testWidgets('cabeçalho exibe o avatar escolhido, não a inicial',
      (tester) async {
    await _pumpHome(tester, avatarConfig: const AvatarConfig());

    expect(find.byType(AvatarArtwork), findsWidgets);
  });
}

/// [text] aparece uma única vez, como atalho da Biblioteca.
void _onlyInLibrary(String text) {
  expect(find.text(text), findsOneWidget);
  expect(
      find.descendant(
          of: find.byType(HomeLibrarySection), matching: find.text(text)),
      findsOneWidget);
}

/// O início tem movimento contínuo no cabeçalho: `pumpAndSettle` não
/// terminaria. Avança o bastante para as animações de entrada.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pumpHome(
  WidgetTester tester, {
  AvatarConfig? avatarConfig,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(
          (ref) => _FakeAuthController(
            UserProfile(
              id: 'psi-1',
              clinicId: 'clinic-1',
              role: ProfileRole.psychologist,
              fullName: 'Bruno Psicólogo',
              email: 'psicologo@example.com',
              isActive: true,
              avatarType: avatarConfig == null
                  ? AvatarType.initials
                  : AvatarType.custom,
              avatarConfig: avatarConfig,
            ),
          ),
        ),
        patientsListProvider.overrideWith(_FakePatientsNotifier.new),
        patientInvitationsListProvider.overrideWith(
          _FakeInvitationsNotifier.new,
        ),
        psychologistAlertsProvider.overrideWith((ref) async => const []),
        patientsPendingResultsReleaseProvider
            .overrideWith((ref) async => <String>{}),
        patientsDataCompletionProvider.overrideWith((ref) async => const {}),
        currentClinicEntitlementsProvider.overrideWith(
          (ref) async => ClinicFeatureEntitlements.empty,
        ),
      ],
      child: const MaterialApp(
        home: RoleHomeShell(
          title: 'EsquemaCore',
          subtitle: 'Área do profissional',
          role: ProfileRole.psychologist,
        ),
      ),
    ),
  );
  // Dá tempo para as animações com atraso (MotionReveal) terminarem.
  await tester.pump(const Duration(seconds: 1));
  await _settle(tester);
}

class _FakePatientsNotifier extends PatientsListNotifier {
  @override
  Future<List<Patient>> build() async => const [
        Patient(id: 'p-1', fullName: 'Roberto Paciente'),
        Patient(id: 'p-2', fullName: 'Maria Paciente'),
      ];
}

class _FakeInvitationsNotifier extends PatientInvitationsListNotifier {
  @override
  Future<List<PatientInvitation>> build() async => [
        PatientInvitation(
          id: 'inv-1',
          email: 'novo@example.com',
          status: PatientInvitationStatus.pending,
          expiresAt: DateTime(2030, 1, 1),
          createdAt: DateTime(2026, 1, 1),
          invitedById: 'psi-1',
          responsiblePsychologistId: 'psi-1',
        ),
      ];
}

class _FakeAuthController extends AuthController {
  _FakeAuthController(UserProfile profile) : super(_DummyRef()) {
    _profile = profile;
    state = AsyncValue.data(profile);
  }

  late final UserProfile _profile;

  @override
  Future<void> signOut() async {
    state = const AsyncValue.data(null);
  }

  @override
  Future<void> loadProfile() async {
    state = AsyncValue.data(_profile);
  }
}

class _DummyRef implements Ref {
  @override
  ProviderSubscription<T> listen<T>(
    ProviderListenable<T> provider,
    void Function(T? previous, T next) listener, {
    void Function(Object error, StackTrace stackTrace)? onError,
    bool? fireImmediately,
  }) {
    return _DummyProviderSubscription<T>();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DummyProviderSubscription<T> implements ProviderSubscription<T> {
  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
