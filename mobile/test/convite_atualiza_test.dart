// Lista de convites atualiza sozinha: ao abrir, ao voltar o app para frente e
// por timer enquanto a tela está visível. Sem rede: repositório falso.
import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/patient_invitations/data/patient_invitations_repository.dart';
import 'package:terapia_esquema/features/patient_invitations/domain/patient_invitation.dart';
import 'package:terapia_esquema/features/patient_invitations/domain/patient_invitation_status.dart';
import 'package:terapia_esquema/features/patient_invitations/presentation/patient_invitations_page.dart';
import 'package:terapia_esquema/features/patient_invitations/providers/patient_invitations_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

import 'psychologist_desktop_fixtures.dart';

class _Repo implements PatientInvitationsRepository {
  List<PatientInvitation> items = [psiInvitation()];
  Object? fail;
  int reads = 0;

  @override
  Future<List<PatientInvitation>> listInvitations() async {
    reads++;
    if (fail != null) throw fail!;
    return items;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _interval = Duration(seconds: 45);

Future<void> _tick(WidgetTester tester, [Duration d = Duration.zero]) async {
  await tester.pump(d);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 50));
}

Future<ProviderContainer> _open(WidgetTester tester, _Repo repo) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final router = GoRouter(routes: [
    GoRoute(
      path: '/',
      builder: (_, __) =>
          const PatientInvitationsPage(role: ProfileRole.psychologist),
    ),
    GoRoute(path: '/outra', builder: (_, __) => const Scaffold(body: Text('x'))),
  ]);
  addTearDown(router.dispose);
  final container = ProviderContainer(
    overrides: [patientInvitationsRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: router),
  ));
  await _tick(tester);
  return container;
}

void main() {
  testWidgets('ao abrir com cache antigo recarrega em silêncio, sem loader',
      (t) async {
    final repo = _Repo();
    final container = ProviderContainer(overrides: [
      patientInvitationsRepositoryProvider.overrideWithValue(repo),
    ]);
    addTearDown(container.dispose);
    // Cache da sessão (os shells mantêm o provider vivo).
    await container.read(patientInvitationsListProvider.future);
    expect(repo.reads, 1);
    repo.items = [psiInvitation(id: 'n', fullName: 'Aceita Fictícia')];

    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 1400);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) =>
            const PatientInvitationsPage(role: ProfileRole.psychologist),
      ),
    ]);
    addTearDown(router.dispose);
    await t.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    // Primeiro quadro: cache antigo, sem loader.
    expect(find.text('Convidada Fictícia'), findsOneWidget);
    expect(container.read(patientInvitationsListProvider).isLoading, isFalse);
    await _tick(t);
    expect(repo.reads, 2);
    expect(find.text('Aceita Fictícia'), findsOneWidget);
  });

  testWidgets('timer de 45 s traz o convite aceito sem piscar a lista',
      (t) async {
    final repo = _Repo();
    final c = await _open(t, repo);
    final before = repo.reads;
    repo.items = [
      psiInvitation(
          id: 'a',
          email: 'usuario8@example.com',
          fullName: 'Aceita Fictícia',
          status: PatientInvitationStatus.accepted),
      ...repo.items,
    ];
    await t.pump(const Duration(seconds: 44));
    expect(repo.reads, before);
    await t.pump(const Duration(seconds: 1));
    // Durante a leitura silenciosa a lista antiga continua e não há loader.
    expect(c.read(patientInvitationsListProvider).isLoading, isFalse);
    await _tick(t);
    expect(repo.reads, before + 1);
    expect(find.text('Aceita Fictícia'), findsOneWidget);
    expect(find.text('Convidada Fictícia'), findsOneWidget);
  });

  testWidgets('voltar o app para frente (resumed) recarrega', (t) async {
    final repo = _Repo();
    await _open(t, repo);
    final before = repo.reads;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await _tick(t);
    expect(repo.reads, before);
    repo.items = [psiInvitation(id: 'n', fullName: 'Nova Fictícia')];
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _tick(t);
    expect(repo.reads, before + 1);
    expect(find.text('Nova Fictícia'), findsOneWidget);
  });

  testWidgets('timer não roda com o app em segundo plano nem com a tela coberta',
      (t) async {
    final repo = _Repo();
    final c = await _open(t, repo);
    var before = repo.reads;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await _tick(t);
    await t.pump(_interval * 2);
    expect(repo.reads, before);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _tick(t);
    before = repo.reads;

    // Tela coberta por outra rota.
    GoRouter.of(t.element(find.byType(PatientInvitationsPage))).push('/outra');
    await _tick(t, const Duration(seconds: 1));
    await t.pump(_interval * 2);
    expect(repo.reads, before);
    expect(c.read(patientInvitationsListProvider).valueOrNull, isNotNull);
  });

  testWidgets('erro no recarregamento mantém a lista e avisa uma vez',
      (t) async {
    final repo = _Repo();
    final c = await _open(t, repo);
    repo.fail = Exception('rede');
    await t.pump(_interval);
    await _tick(t);
    final s = c.read(patientInvitationsListProvider);
    expect(s.hasError, isTrue);
    expect(s.valueOrNull, isNotNull);
    expect(find.text('Convidada Fictícia'), findsOneWidget);
    expect(find.text('Nenhum convite'), findsNothing);
    const aviso =
        'Não foi possível atualizar agora. Mostrando os dados anteriores.';
    expect(find.text(aviso), findsOneWidget);

    // Falha de novo: não repete o aviso (a lista segue na tela).
    await t.pump(const Duration(seconds: 10));
    await t.pump(_interval);
    await _tick(t);
    expect(find.text(aviso), findsOneWidget);

    // Voltando a rede, a lista atualiza e o erro some.
    repo.fail = null;
    repo.items = [psiInvitation(id: 'z', fullName: 'Voltou Fictícia')];
    await t.pump(_interval);
    await _tick(t);
    expect(c.read(patientInvitationsListProvider).hasError, isFalse);
    expect(find.text('Voltou Fictícia'), findsOneWidget);
  });

  testWidgets('sem dados e com erro continua mostrando o painel de erro',
      (t) async {
    final repo = _Repo()..fail = Exception('rede');
    await _open(t, repo);
    expect(find.text('Não conseguimos carregar os convites. Tente novamente.'),
        findsOneWidget);
  });
}
