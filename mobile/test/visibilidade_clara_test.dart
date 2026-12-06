// Visibilidade clara (V1–V3): selo de quem vê, três tons e situação da paciente.
// Dados FICTÍCIOS.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:terapia_esquema/features/initial_assessment/data/patient_history_repository.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/initial_assessment.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/initial_assessment_context_page.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/initial_assessment_therapist_page.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/timeline_entry.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/widgets/timeline_event_editor.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/initial_assessment_providers.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/patient_history_providers.dart';
import 'package:terapia_esquema/features/patient_invitations/domain/patient_invitation.dart';
import 'package:terapia_esquema/features/patient_invitations/domain/patient_invitation_status.dart';
import 'package:terapia_esquema/features/patient_invitations/providers/patient_invitations_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/domain/patient_situation.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/patient_situation_chip.dart';
import 'package:terapia_esquema/features/patients/providers/patient_situation_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/shared/widgets/visibility_badge.dart';

PatientInvitation _invite(
  String email, {
  PatientInvitationStatus status = PatientInvitationStatus.pending,
  Duration expiresIn = const Duration(days: 3),
}) =>
    PatientInvitation(
      id: 'i-$email',
      email: email,
      status: status,
      expiresAt: DateTime.now().add(expiresIn),
      createdAt: DateTime.now(),
      invitedById: 'psi',
      responsiblePsychologistId: 'psi',
    );

class _Invites extends PatientInvitationsListNotifier {
  _Invites(this.items);
  final List<PatientInvitation> items;
  @override
  Future<List<PatientInvitation>> build() async => items;
}

Patient _p({
  String? email = 'usuario1@example.com',
  bool active = true,
  PatientAccessStatus? access = PatientAccessStatus.noAppAccess,
}) =>
    Patient(
      id: 'p1',
      fullName: 'Marina Exemplo',
      email: email,
      isActive: active,
      accessStatus: access,
    );

class _Repo extends PatientHistoryRepository {
  _Repo()
      : super(
          client: SupabaseClient('https://example.test', 'anon',
              authOptions: const AuthClientOptions(autoRefreshToken: false)),
        );
  @override
  String? get currentUserId => 'psi';
}

Widget _host(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: Scaffold(body: Center(child: child))),
    );

void main() {
  group('selo de visibilidade', () {
    testWidgets('três tons: texto + ícone (nunca só cor)', (t) async {
      await t.pumpWidget(_host(const Column(children: [
        VisibilityBadge(Visibilidade.soEquipe),
        VisibilityBadge(Visibilidade.pacienteVe),
        VisibilityBadge(Visibilidade.escritoPelaPaciente, compact: true),
      ])));
      expect(find.text('Só você vê'), findsOneWidget);
      expect(find.text('A paciente vê'), findsOneWidget);
      expect(find.text('Escrito pela paciente'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
      expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
      expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
      // Cores distintas entre os três tons.
      final cores = {
        for (final v in Visibilidade.values) v.color(Brightness.light),
      };
      expect(cores, hasLength(3));
    });

    test('compartilhado(bool) escolhe o tom certo', () {
      expect(Visibilidade.compartilhado(true), Visibilidade.pacienteVe);
      expect(Visibilidade.compartilhado(false), Visibilidade.soEquipe);
    });

    testWidgets('360 com texto 1,3: sem estouro', (t) async {
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(MediaQuery(
        data: const MediaQueryData(
            size: Size(360, 800), textScaler: TextScaler.linear(1.3)),
        child: _host(const SizedBox(
          width: 200,
          child: Column(children: [
            VisibilityBadge(Visibilidade.escritoPelaPaciente),
            PatientStatusChip(SituacaoPaciente.convitePendente),
          ]),
        )),
      ));
      expect(t.takeException(), isNull);
    });
  });

  group('situação da paciente', () {
    test('os quatro estados', () {
      expect(patientSituation(_p(access: PatientAccessStatus.active)),
          SituacaoPaciente.appAtivo);
      expect(patientSituation(_p()), SituacaoPaciente.semAcesso);
      expect(
          patientSituation(_p(),
              pendingInviteEmails: const {'usuario1@example.com'}),
          SituacaoPaciente.convitePendente);
      expect(patientSituation(_p(active: false)), SituacaoPaciente.inativa);
      expect(patientSituation(_p(access: PatientAccessStatus.inactive)),
          SituacaoPaciente.inativa);
    });

    test('convite pendente liga por e-mail, sem diferenciar maiúsculas', () {
      expect(
          patientSituation(_p(email: ' Usuario1@Example.com '),
              pendingInviteEmails: const {'usuario1@example.com'}),
          SituacaoPaciente.convitePendente);
      expect(
          patientSituation(_p(email: null),
              pendingInviteEmails: const {'usuario1@example.com'}),
          SituacaoPaciente.semAcesso);
      // Quem já tem o app ativo não vira "convite pendente".
      expect(
          patientSituation(_p(access: PatientAccessStatus.active),
              pendingInviteEmails: const {'usuario1@example.com'}),
          SituacaoPaciente.appAtivo);
    });

    test('só conta convite pendente e dentro do prazo', () async {
      final container = ProviderContainer(overrides: [
        patientInvitationsListProvider.overrideWith(() => _Invites([
              _invite('Pendente@Example.com'),
              _invite('vencido@example.com',
                  expiresIn: const Duration(days: -1)),
              _invite('aceito@example.com',
                  status: PatientInvitationStatus.accepted),
              _invite('revogado@example.com',
                  status: PatientInvitationStatus.revoked),
            ])),
      ]);
      addTearDown(container.dispose);
      await container.read(patientInvitationsListProvider.future);
      expect(container.read(pendingInviteEmailsProvider),
          {'pendente@example.com'});
    });

    for (final c in [
      ('App ativo', PatientAccessStatus.active, true, 'usuario1@example.com'),
      (
        'Sem acesso',
        PatientAccessStatus.noAppAccess,
        true,
        'outro@example.com'
      ),
      (
        'Convite pendente',
        PatientAccessStatus.noAppAccess,
        true,
        'usuario1@example.com'
      ),
      (
        'Inativa',
        PatientAccessStatus.noAppAccess,
        false,
        'usuario1@example.com'
      ),
    ]) {
      testWidgets('chip mostra "${c.$1}"', (t) async {
        await t.pumpWidget(_host(
          PatientSituationChip(
              _p(access: c.$2, active: c.$3, email: 'usuario1@example.com')),
          overrides: [
            patientInvitationsListProvider
                .overrideWith(() => _Invites([_invite(c.$4)])),
          ],
        ));
        await t.pump();
        await t.pump();
        expect(find.text(c.$1), findsOneWidget);
      });
    }

    testWidgets('chip sem a lista de convites carregada cai em Sem acesso',
        (t) async {
      await t.pumpWidget(_host(PatientSituationChip(_p()), overrides: [
        patientInvitationsListProvider.overrideWith(() => _FailingInvites()),
      ]));
      await t.pump();
      await t.pump();
      expect(find.text('Sem acesso'), findsOneWidget);
    });
  });

  _telasDaPsicologa();

  group('editor do acontecimento (tom muda ao ligar/desligar)', () {
    testWidgets('o selo acompanha o botão "Mostrar ao paciente"', (t) async {
      t.view.physicalSize = const Size(900, 2200);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
          patientHistoryRepositoryProvider.overrideWithValue(_Repo()),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showTimelineEventEditor(
                context: context,
                ctx: const InitialAssessmentContext(
                    role: ProfileRole.psychologist, patientId: 'pat-1'),
                entry: TimelineEntry.fromJson(const {
                  'id': 'e1',
                  'clinic_id': 'c1',
                  'patient_id': 'pat-1',
                  'created_by': 'psi',
                  'title': 'Acontecimento fictício',
                  'life_chapter': 'childhood',
                  'is_sensitive': false,
                  'shared_with_patient': false,
                  'created_at': '2026-12-06T00:00:00Z',
                  'updated_at': '2026-12-06T00:00:00Z',
                }),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ));
      await t.tap(find.text('abrir'));
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final badge = find.byKey(const Key('timeline_visibility_badge'));
      await t.ensureVisible(badge);
      expect(find.descendant(of: badge, matching: find.text('Só você vê')),
          findsOneWidget);
      await t.tap(find.text('Mostrar ao paciente'));
      await t.pump();
      expect(find.descendant(of: badge, matching: find.text('A paciente vê')),
          findsOneWidget);
      await t.tap(find.text('Mostrar ao paciente'));
      await t.pump();
      expect(find.descendant(of: badge, matching: find.text('Só você vê')),
          findsOneWidget);
    });
  });
}

void _telasDaPsicologa() {
  group('campos só da equipe levam o selo "Só você vê"', () {
    Future<void> abrir(WidgetTester t, Widget page) async {
      t.view.physicalSize = const Size(412, 4000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      const ctx = InitialAssessmentContext(
          role: ProfileRole.psychologist, patientId: 'p1');
      await t.pumpWidget(ProviderScope(
        overrides: [
          initialAssessmentProvider(ctx).overrideWith(
              (ref) async => const InitialAssessment(patientId: 'p1')),
          patientDetailProvider
              .overrideWith((ref, id) async => _p(access: null)),
        ],
        child: MaterialApp(home: page),
      ));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('Avaliação inicial: um selo por campo clínico (7)', (t) async {
      await abrir(
          t,
          const InitialAssessmentTherapistPage(
              role: ProfileRole.psychologist, patientId: 'p1'));
      expect(find.text('Só você vê'), findsNWidgets(7));
      // O aviso solto antigo saiu.
      expect(find.text('Só você vê este campo'), findsNothing);
    });

    testWidgets('Contexto de vida: comentário clínico de cada área', (t) async {
      await abrir(
          t,
          const InitialAssessmentContextPage(
              role: ProfileRole.psychologist, patientId: 'p1'));
      final comments = find.text('Comentário clínico');
      expect(comments, findsWidgets);
      expect(
          find.text('Só você vê'), findsNWidgets(comments.evaluate().length));
    });
  });
}

class _FailingInvites extends PatientInvitationsListNotifier {
  @override
  Future<List<PatientInvitation>> build() async => throw Exception('falhou');
}
