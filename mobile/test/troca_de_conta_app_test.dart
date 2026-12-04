// Troca de conta com o app e o roteador de verdade, e gravações em voo.
// Só dados fictícios; nenhum acesso a servidor.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:terapia_esquema/app.dart';
import 'package:terapia_esquema/core/errors/app_exception.dart';
import 'package:terapia_esquema/core/errors/error_mapper.dart';
import 'package:terapia_esquema/core/network/edge_api_client.dart';
import 'package:terapia_esquema/core/notifications/notification_providers.dart';
import 'package:terapia_esquema/core/notifications/push_token_repository.dart';
import 'package:terapia_esquema/core/router/app_router.dart';
import 'package:terapia_esquema/core/session/session_scope.dart';
import 'package:terapia_esquema/core/theme/theme_controller.dart';
import 'package:terapia_esquema/features/auth/data/auth_repository.dart';
import 'package:terapia_esquema/features/auth/data/login_prefs_store.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/clinics/data/clinics_repository.dart';
import 'package:terapia_esquema/features/clinics/domain/clinic_summary.dart';
import 'package:terapia_esquema/features/clinics/presentation/clinics_page.dart';
import 'package:terapia_esquema/features/clinics/providers/clinics_providers.dart';
import 'package:terapia_esquema/features/legal/data/legal_consent_repository.dart';
import 'package:terapia_esquema/features/legal/presentation/legal_consent_gate_page.dart';
import 'package:terapia_esquema/features/legal/providers/legal_consent_providers.dart';
import 'package:terapia_esquema/features/onboarding/data/onboarding_store.dart';
import 'package:terapia_esquema/features/onboarding/providers/onboarding_providers.dart';
import 'package:terapia_esquema/features/patients/data/patients_repository.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/domain/update_patient_credentials_request.dart';
import 'package:terapia_esquema/features/patients/presentation/edit_patient_page.dart';
import 'package:terapia_esquema/features/patients/presentation/releases/releases_actions.dart';
import 'package:terapia_esquema/features/patients/presentation/releases/releases_summary.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/personality_assessment/data/personality_assessment_repository.dart';
import 'package:terapia_esquema/features/personality_assessment/providers/personality_assessment_providers.dart';
import 'package:terapia_esquema/features/profile/data/profile_repository.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/providers/profile_providers.dart';
import 'package:terapia_esquema/features/questionnaires/data/questionnaires_repository.dart';
import 'package:terapia_esquema/features/questionnaires/providers/questionnaires_providers.dart';
import 'package:terapia_esquema/features/user_management/data/user_management_repository.dart';
import 'package:terapia_esquema/features/user_management/domain/clinic_user.dart';
import 'package:terapia_esquema/features/user_management/presentation/user_management_page.dart';
import 'package:terapia_esquema/features/user_management/providers/user_management_providers.dart';

const _a = 'conta-a@ficticio.test';
const _b = 'conta-b@ficticio.test';

final _expired = userMessageForCode(AppExceptionCodes.sessionExpired);
const _changed = 'Senha alterada com sucesso.';

Session _session(String email, {int? expiresIn}) => Session(
      accessToken: expiresIn == null ? 'token-ficticio' : _jwt(expiresIn),
      tokenType: 'bearer',
      user: User(
        id: email,
        email: email,
        appMetadata: const {},
        userMetadata: const {},
        aud: 'authenticated',
        createdAt: '2026-01-01T00:00:00Z',
      ),
    );

/// JWT sem valor, só com o vencimento (é de onde sai `expiresAt`).
String _jwt(int seconds) {
  String part(String json) =>
      Uri.dataFromString(json, base64: true).data!.contentText;
  final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + seconds;
  return '${part('{"alg":"none"}')}.${part('{"exp":$exp}')}.x';
}

class _Auth extends Fake implements AuthRepository {
  _Auth([String? logged, int? expiresIn]) {
    _history.add(AuthState(
      AuthChangeEvent.initialSession,
      logged == null ? null : _session(logged, expiresIn: expiresIn),
    ));
  }

  final _events = StreamController<AuthState>.broadcast(sync: true);
  final _history = <AuthState>[];

  /// Segura a parte de rede da saída (o aviso já foi emitido, como no gotrue).
  Completer<void>? signOutNetwork;
  int signOuts = 0;

  /// O gotrue pode encerrar a sessão sozinho quando a renovação falha.
  bool signsOutWhenRefreshFails = false;

  void emit(AuthChangeEvent event, String? email) {
    _history.add(AuthState(event, email == null ? null : _session(email)));
    _events.add(_history.last);
  }

  @override
  Stream<AuthState> get authStateChanges => Stream.multi((out) {
        _history.forEach(out.add);
        final sub = _events.stream.listen(out.add);
        out.onCancel = sub.cancel;
      });

  @override
  Session? get currentSession => _history.last.session;

  @override
  bool get hasSession => currentSession != null;

  @override
  Future<Session?> refreshSession() async {
    if (signsOutWhenRefreshFails) emit(AuthChangeEvent.signedOut, null);
    return null;
  }

  @override
  Future<Session> signInWithEmail({
    required String email,
    required String password,
  }) async {
    emit(AuthChangeEvent.signedIn, email);
    return currentSession!;
  }

  @override
  Future<void> updatePassword(String password) async {}

  @override
  Future<void> signOut() async {
    signOuts++;
    emit(AuthChangeEvent.signedOut, null);
    await signOutNetwork?.future;
  }
}

class _Profiles extends Fake implements ProfileRepository {
  _Profiles(this.auth);
  final _Auth auth;

  ProfileRole role = ProfileRole.patient;

  /// Leitura de quem está nesta chave fica presa até o teste responder.
  final held = <String, Completer<void>>{};

  @override
  Future<UserProfile> fetchCurrentProfile() async {
    final email = auth.currentSession!.user.id;
    final hold = held[email];
    if (hold != null) await hold.future;
    return UserProfile(
      id: email,
      clinicId: 'clinica-ficticia',
      role: role,
      fullName: 'Pessoa Fictícia',
      email: email,
      isActive: true,
    );
  }
}

class _Consent extends Fake implements LegalConsentRepository {
  _Consent(this.auth, this.accepted);
  final _Auth auth;
  final Set<String> accepted;
  final asked = <String>[];

  @override
  Future<bool> hasAcceptedCurrent() async {
    final email = auth.currentSession!.user.id;
    asked.add(email);
    return accepted.contains(email);
  }
}

class _Onboarding extends OnboardingStore {
  const _Onboarding();

  @override
  Future<bool> hasSeen() async => true;
}

/// O aparelho: um token, que muda quando é invalidado.
class _Device implements PushTokenSource {
  String token = 'token-1';
  int forgets = 0;
  Completer<void>? holdForget;
  bool failForget = false;
  int asked = 0;
  Completer<void>? holdToken;
  final renewed = StreamController<String>.broadcast(sync: true);

  Future<void> forget() async {
    forgets++;
    await holdForget?.future;
    if (failForget) throw StateError('sem rede (ficticio)');
    token = 'token-${forgets + 1}';
  }

  @override
  Future<String?> current() async {
    asked++;
    final answer = token;
    await holdToken?.future;
    return answer;
  }

  @override
  Stream<String> get renewals => renewed.stream;
}

class _PushRepo extends Fake implements PushTokenRepository {
  _PushRepo(this.auth);
  final _Auth auth;
  final sent = <String>[];
  final saved = <String>[];
  final removed = <String>[];
  final log = <String>[];

  /// Registro desta conta fica em voo até o teste responder.
  final holdUpsert = <String, Completer<void>>{};
  bool failDelete = false;
  Completer<void>? holdDelete;

  @override
  Future<void> upsertToken(String token) async {
    final owner = auth.currentSession?.user.id;
    sent.add('$owner $token');
    await holdUpsert.remove(owner)?.future;
    saved.add('$owner $token');
    log.add('grava $owner $token');
  }

  @override
  Future<void> deleteToken(String token) async {
    final owner = auth.currentSession?.user.id;
    await holdDelete?.future;
    if (failDelete) throw StateError('recusa ficticia');
    removed.add('$owner $token');
    log.add('apaga $owner $token');
  }
}

Future<void> _settle(WidgetTester tester, [int frames = 15]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void _prepare(WidgetTester tester, {bool pendingForget = false}) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_home_paciente': true,
    if (pendingForget) 'push_token_invalidation_pending': true,
  });
}

Future<bool?> _pending() async => (await SharedPreferences.getInstance())
    .getBool('push_token_invalidation_pending');

/// Anota o que existe no instante em que a árvore da conta é montada.
class _Probe extends StatefulWidget {
  const _Probe(this.onMount);
  final VoidCallback onMount;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

/// O app inteiro, como em main.dart.
class _App {
  _App(
    this.tester, {
    String? logged,
    Set<String>? accepted,
    int? expiresIn,
    this.pendingForget = false,
  }) {
    auth = _Auth(logged, expiresIn);
    profiles = _Profiles(auth);
    consent = _Consent(auth, accepted ?? {});
    push = _PushRepo(auth);
  }

  final WidgetTester tester;
  final bool pendingForget;
  final device = _Device();
  final prefs = _LoginPrefs();
  late final _Auth auth;
  late final _Profiles profiles;
  late final _Consent consent;
  late final _PushRepo push;

  Future<void> open() async {
    _prepare(tester, pendingForget: pendingForget);
    await tester.pumpWidget(SessionScope(
      loginPrefs: prefs,
      auth: auth,
      tokenSource: device,
      forgetDeviceToken: device.forget,
      overrides: [
        profileRepositoryProvider.overrideWithValue(profiles),
        legalConsentRepositoryProvider.overrideWithValue(consent),
        onboardingStoreProvider.overrideWithValue(const _Onboarding()),
        pushTokenRepositoryProvider.overrideWithValue(push),
      ],
      child: const TerapiaEsquemaApp(),
    ));
    await _settle(tester);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });
  }

  ProviderContainer get container => ProviderScope.containerOf(
        tester.element(find.byType(TerapiaEsquemaApp)),
      );

  String get location => container
      .read(appRouterProvider)
      .routerDelegate
      .currentConfiguration
      .last
      .matchedLocation;

  Future<void> emit(AuthChangeEvent event, String? email) async {
    auth.emit(event, email);
    await _settle(tester);
  }

  Future<void> tapSair() async {
    final sair = find.text('Sair');
    await tester.ensureVisible(sair);
    await _settle(tester, 3);
    await tester.tap(sair);
    await _settle(tester);
  }
}

void main() {
  group('app e roteador de verdade', () {
    testWidgets(
        'saída manual: login sem "sessão expirada", tema mantido, '
        'container novo', (tester) async {
      final app = _App(tester, logged: _a);
      await app.open();
      expect(find.byType(LegalConsentGatePage), findsOneWidget);
      await app.container
          .read(themeModeProvider.notifier)
          .setMode(ThemeMode.dark);
      final before = app.container;

      await app.tapSair();

      expect(app.location, AppRoutes.login);
      expect(app.container, isNot(same(before)));
      expect(app.container.read(themeModeProvider), ThemeMode.dark);
      expect(find.text(_expired), findsNothing);
      expect(app.device.forgets, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sessão encerrada pelo servidor: login com o aviso',
        (tester) async {
      final app = _App(tester, logged: _a);
      await app.open();

      await app.emit(AuthChangeEvent.signedOut, null);

      expect(app.location, AppRoutes.login);
      expect(find.text(_expired), findsWidgets);
      expect(app.device.forgets, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('abertura com sessão vencida: login com o aviso',
        (tester) async {
      final app = _App(tester, logged: _a, expiresIn: -60);
      await app.open();
      await _settle(tester);

      expect(app.location, AppRoutes.login);
      expect(find.text(_expired), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a chamada de saída termina depois da troca sem lançar',
        (tester) async {
      final app = _App(tester, logged: _a);
      await app.open();
      app.auth.signOutNetwork = Completer<void>();

      await app.tapSair();
      expect(app.location, AppRoutes.login);
      app.auth.signOutNetwork!.complete();
      await _settle(tester);

      expect(tester.takeException(), isNull);
    });

    testWidgets('quem entra depois responde pelos próprios Termos',
        (tester) async {
      final app = _App(tester, logged: _a, accepted: {_a});
      await app.open();
      expect(app.location, AppRoutes.patientHome);

      await app.emit(AuthChangeEvent.signedOut, null);
      await app.emit(AuthChangeEvent.signedIn, _b);

      expect(app.location, AppRoutes.legalConsent);
      expect(app.consent.asked.last, _b);
      // As telas descartadas podem ter erros próprios de repositório sem
      // servidor; aqui importa quem o portão consultou.
      tester.takeException();
    });

    testWidgets('link de recuperação sem sessão abre a nova senha',
        (tester) async {
      final app = _App(tester);
      await app.open();
      final before = app.container;

      await app.emit(AuthChangeEvent.passwordRecovery, _a);

      expect(app.location, AppRoutes.updatePassword);
      expect(app.container, same(before));
      expect(app.device.forgets, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('link de recuperação de outra conta troca e abre a nova senha',
        (tester) async {
      final app = _App(tester, logged: _a);
      await app.open();
      final before = app.container;

      await app.emit(AuthChangeEvent.passwordRecovery, _b);

      expect(app.location, AppRoutes.updatePassword);
      expect(app.container, isNot(same(before)));
      expect(app.device.forgets, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('senha alterada: login com a confirmação', (tester) async {
      final app = _App(tester);
      await app.open();
      await app.emit(AuthChangeEvent.passwordRecovery, _a);
      app.auth.signOutNetwork = Completer<void>();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'SenhaFicticia1');
      await tester.enterText(fields.at(1), 'SenhaFicticia1');
      final submit = find.byType(FilledButton).last;
      await tester.ensureVisible(submit);
      await _settle(tester, 3);
      await tester.tap(submit);
      await _settle(tester);
      app.auth.signOutNetwork!.complete();
      await _settle(tester);

      expect(app.location, AppRoutes.login);
      expect(app.push.removed, ['$_a token-1']);
      expect(find.text(_changed), findsWidgets);
      expect(find.text(_expired), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'push: o token de quem saiu é invalidado antes de registrar o próximo',
        (tester) async {
      final app = _App(tester, logged: _a, accepted: {_a, _b});
      await app.open();
      expect(app.push.saved, ['$_a token-1']);
      app.device.holdForget = Completer<void>();

      await app.emit(AuthChangeEvent.signedIn, _b);
      // Enquanto o token antigo não morre, B não registra nada.
      expect(app.push.saved, ['$_a token-1']);
      app.device.holdForget!.complete();
      await _settle(tester);

      expect(app.device.forgets, 1);
      expect(app.push.saved, ['$_a token-1', '$_b token-2']);
      app.device.renewed.add('token-3');
      await _settle(tester, 3);
      // Só a conta atual escuta as renovações.
      expect(app.push.saved.sublist(2), ['$_b token-3']);
      tester.takeException();
    });

    testWidgets(
        'push: se a invalidação falha, quem entra registra mesmo assim (o '
        'servidor tira a linha anterior)', (tester) async {
      final app = _App(tester, logged: _a, accepted: {_a, _b});
      await app.open();
      app.device.failForget = true;

      await app.emit(AuthChangeEvent.signedIn, _b);

      expect(app.device.forgets, 1);
      // O aparelho segue com o mesmo token.
      expect(app.push.saved, ['$_a token-1', '$_b token-1']);
      tester.takeException();
    });

    testWidgets('push: falha na saída, o próximo login registra',
        (tester) async {
      final app = _App(tester, logged: _a, accepted: {_a, _b});
      await app.open();
      app.device.failForget = true;

      await app.emit(AuthChangeEvent.signedOut, null);
      await app.emit(AuthChangeEvent.signedIn, _b);

      expect(app.device.forgets, 1);
      expect(app.push.saved, ['$_a token-1', '$_b token-1']);
      tester.takeException();
    });

    for (final fails in [false, true]) {
      testWidgets(
          'push: invalidação que passa de 10 s: quem entra registra, e '
          'registra de novo quando ela ${fails ? 'falha' : 'conclui'}',
          (tester) async {
        final app = _App(tester, logged: _a, accepted: {_a, _b});
        await app.open();
        final slow = app.device.holdForget = Completer<void>();
        app.device.failForget = fails;

        await app.emit(AuthChangeEvent.signedOut, null);
        // Outras entradas e saídas enquanto a primeira não termina.
        await app.emit(AuthChangeEvent.signedIn, _b);
        await app.emit(AuthChangeEvent.signedOut, null);
        await app.emit(AuthChangeEvent.signedIn, _b);
        expect(app.push.saved, ['$_a token-1']);

        await tester.pump(const Duration(seconds: 10));
        await _settle(tester);
        expect(app.push.saved, ['$_a token-1', '$_b token-1']);
        expect(app.device.forgets, 1);

        app.device.holdForget = null;
        slow.complete();
        await _settle(tester);

        expect(app.device.forgets, 1);
        expect(
          app.push.saved,
          ['$_a token-1', '$_b token-1', '$_b token-${fails ? 1 : 2}'],
        );
        tester.takeException();
      });
    }

    for (final fails in [false, true]) {
      testWidgets(
          'push: registro de quem saiu ainda em voo '
          '(${fails ? 'com erro' : 'com sucesso'}): o seguinte só envia depois',
          (tester) async {
        final app = _App(tester, logged: _a, accepted: {_a, _b});
        final slow = Completer<void>();
        app.push.holdUpsert[_a] = slow;
        await app.open();
        expect(app.push.sent, ['$_a token-1']);

        await app.emit(AuthChangeEvent.signedIn, _b);
        await tester.pump(const Duration(minutes: 5));
        app.device.renewed.add('token-renovado');
        await _settle(tester, 3);
        expect(app.push.sent, ['$_a token-1']);

        fails
            ? slow.completeError(StateError('falha ficticia'))
            : slow.complete();
        await _settle(tester);

        // O último registro gravado é o da conta atual.
        expect(app.push.saved.last, '$_b token-2');
        expect(app.push.sent, ['$_a token-1', '$_b token-2']);
        tester.takeException();
      });
    }

    testWidgets('push: Sair com o próprio registro em voo apaga depois dele',
        (tester) async {
      final app = _App(tester, logged: _a, accepted: {_a});
      final slow = Completer<void>();
      app.push.holdUpsert[_a] = slow;
      await app.open();

      unawaited(app.container.read(authControllerProvider.notifier).signOut());
      await tester.pump(const Duration(seconds: 1));
      expect(app.push.removed, isEmpty);
      slow.complete();
      await _settle(tester);

      expect(app.push.log, ['grava $_a token-1', 'apaga $_a token-1']);
      expect(app.auth.signOuts, 1);
      tester.takeException();
    });

    testWidgets('push: invalidação que falhou na saída fica anotada',
        (tester) async {
      final app = _App(tester, logged: _a);
      await app.open();
      app.device.failForget = true;

      await app.emit(AuthChangeEvent.signedOut, null);

      expect(await _pending(), isTrue);
      expect(tester.takeException(), isNull);
    });

    for (final (name, logged, works, calls, left) in [
      ('sem sessão e com rede: repete e limpa', null, true, 1, false),
      (
        'sem sessão e sem rede: repete e continua anotada',
        null,
        false,
        1,
        true
      ),
      ('com sessão: não repete', _a, true, 0, true),
    ]) {
      testWidgets('push: abertura com pendência, $name', (tester) async {
        final app = _App(tester, logged: logged, pendingForget: true);
        app.device.failForget = !works;
        await app.open();

        expect(app.device.forgets, calls);
        expect(await _pending(), left);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('push: abertura sem pendência não invalida nada',
        (tester) async {
      final app = _App(tester);
      await app.open();

      expect(app.device.forgets, 0);
    });

    testWidgets('push: repetição que não termina não segura quem entra',
        (tester) async {
      final app = _App(tester, accepted: {_b}, pendingForget: true);
      final slow = app.device.holdForget = Completer<void>();
      await app.open();

      await app.emit(AuthChangeEvent.signedIn, _b);
      expect(app.push.saved, isEmpty);
      await tester.pump(const Duration(seconds: 10));
      await _settle(tester);
      expect(app.push.saved, ['$_b token-1']);

      app.device.holdForget = null;
      slow.complete();
      await _settle(tester);
      expect(app.push.saved, ['$_b token-1', '$_b token-2']);
      tester.takeException();
    });

    testWidgets('push: uma falha imediata não trava a invalidação seguinte',
        (tester) async {
      _prepare(tester);
      final server = _Auth(_a);
      var calls = 0;
      await tester.pumpWidget(SessionScope(
        auth: server,
        loginPrefs: _LoginPrefs(),
        forgetDeviceToken: () {
          calls++;
          throw StateError('falha imediata (ficticio)');
        },
        child: const SizedBox(),
      ));
      await _settle(tester, 3);

      for (final next in [null, _b, null]) {
        server.emit(AuthChangeEvent.signedIn, next);
        await _settle(tester, 3);
      }

      expect(calls, 2);
      expect(tester.takeException(), isNull);
    });

    group('saída pedida pela pessoa', () {
      testWidgets('botão Sair: apaga a própria linha antes de sair',
          (tester) async {
        final app = _App(tester, logged: _a, accepted: {_a});
        await app.open();
        final controller = app.container.read(authControllerProvider.notifier);

        unawaited(controller.signOut());
        await _settle(tester);

        // Apagada ainda com a sessão de quem saiu.
        expect(app.push.removed, ['$_a token-1']);
        expect(app.auth.signOuts, 1);
        expect(app.location, AppRoutes.login);
        tester.takeException();
      });

      for (final hangs in [false, true]) {
        testWidgets(
            'servidor que ${hangs ? 'não responde' : 'recusa'}: a saída '
            'acontece${hangs ? ' em 3 s' : ''}', (tester) async {
          final app = _App(tester, logged: _a, accepted: {_a});
          await app.open();
          hangs
              ? app.push.holdDelete = Completer<void>()
              : app.push.failDelete = true;
          final controller =
              app.container.read(authControllerProvider.notifier);

          unawaited(controller.signOut());
          await tester.pump(const Duration(milliseconds: 100));
          if (hangs) {
            await tester.pump(const Duration(milliseconds: 2700));
            expect(app.auth.signOuts, 0);
            await tester.pump(const Duration(milliseconds: 300));
          }
          expect(app.auth.signOuts, 1);
          await _settle(tester);

          expect(app.location, AppRoutes.login);
          tester.takeException();
        });
      }

      for (final (name, wait, next) in [
        ('que chega depois do prazo', const Duration(seconds: 4), _a),
        ('que chega já em outra sessão', const Duration(seconds: 1), _b),
      ]) {
        testWidgets('token $name não apaga nada', (tester) async {
          final server = _Auth(_a);
          final device = _Device();
          final slow = device.holdToken = Completer<void>();
          final push = _PushRepo(server);
          // Só o controller, sem o escopo por conta (que também barra isso).
          final container = ProviderContainer(overrides: [
            authRepositoryProvider.overrideWithValue(server),
            profileRepositoryProvider.overrideWithValue(_Profiles(server)),
            pushTokenSourceProvider.overrideWithValue(device),
            pushTokenRepositoryProvider.overrideWithValue(push),
          ]);
          addTearDown(container.dispose);

          unawaited(container
              .read(authControllerProvider.notifier)
              .removePushRegistration());
          await tester.pump(wait);
          if (next != _a) server.emit(AuthChangeEvent.signedIn, next);
          slow.complete();
          await tester.pump(const Duration(seconds: 5));

          expect(device.asked, 1);
          expect(push.removed, isEmpty);
        });
      }

      testWidgets('troca de conta durante a espera: a nova não é derrubada',
          (tester) async {
        final app = _App(tester, logged: _a, accepted: {_a, _b});
        await app.open();
        final slow = app.push.holdDelete = Completer<void>();
        final controller = app.container.read(authControllerProvider.notifier);

        unawaited(controller.signOut());
        await tester.pump(const Duration(milliseconds: 100));
        app.auth.emit(AuthChangeEvent.signedIn, _b);
        // A conta já trocou, mas o container antigo ainda não foi descartado.
        await tester.idle();
        slow.complete();
        await tester.idle();
        await _settle(tester);

        expect(app.auth.signOuts, 0);
        expect(app.auth.currentSession!.user.id, _b);
        tester.takeException();
      });

      testWidgets('sem aceite: sai sem pedir o token', (tester) async {
        final app = _App(tester, logged: _a);
        await app.open();

        await app.tapSair();

        expect(app.device.asked, 0);
        expect(app.push.removed, isEmpty);
        expect(app.auth.signOuts, 1);
        expect(tester.takeException(), isNull);
      });

      testWidgets('sessão encerrada pelo servidor: nada é apagado lá',
          (tester) async {
        final app = _App(tester, logged: _a, accepted: {_a});
        await app.open();

        await app.emit(AuthChangeEvent.signedOut, null);

        expect(app.push.removed, isEmpty);
        expect(app.device.forgets, 1);
        tester.takeException();
      });
    });

    testWidgets('401 atrasado da conta antiga não derruba a sessão nova',
        (tester) async {
      final app = _App(tester);
      final late = Completer<void>();
      app.profiles.held[_a] = late;
      await app.open();
      await app.emit(AuthChangeEvent.signedIn, _a);
      final old = app.container;
      // O controller antigo existe e está carregando o perfil de A.
      expect(old.read(authControllerProvider).isLoading, isTrue);

      app.auth.emit(AuthChangeEvent.signedIn, _b);
      // Sem quadro: o container antigo ainda não foi descartado.
      late.completeError(
        AppException(
          code: AppExceptionCodes.sessionExpired,
          message: 'expirada (ficticio)',
        ),
      );
      await _settle(tester);

      expect(app.auth.signOuts, 0);
      expect(app.auth.currentSession!.user.id, _b);
      expect(app.location, AppRoutes.legalConsent);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'renovação que falha e o auth encerra a sessão: login com o aviso',
        (tester) async {
      final app = _App(tester, logged: _a, expiresIn: -60);
      app.auth.signsOutWhenRefreshFails = true;
      await app.open();
      await _settle(tester);

      expect(app.location, AppRoutes.login);
      expect(find.text(_expired), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    for (final path in [
      '/accept-invitation?token=convite-ficticio',
      '/terms',
    ]) {
      testWidgets('troca direta mantém o link de entrada aberto: $path',
          (tester) async {
        final app = _App(tester, logged: _a);
        await app.open();
        app.container.read(appRouterProvider).go(path);
        await _settle(tester);
        final before = app.container;

        await app.emit(AuthChangeEvent.signedIn, _b);

        expect(app.container, isNot(same(before)));
        expect(
          app.container
              .read(appRouterProvider)
              .routerDelegate
              .currentConfiguration
              .uri
              .toString(),
          path,
        );
        tester.takeException();
      });
    }

    testWidgets('saída com link de entrada aberto vai para o login',
        (tester) async {
      final app = _App(tester, logged: _a);
      await app.open();
      app.container.read(appRouterProvider).go('/terms');
      await _settle(tester);

      await app.emit(AuthChangeEvent.signedOut, null);

      expect(app.location, AppRoutes.login);
      expect(tester.takeException(), isNull);
    });

    testWidgets('o primeiro quadro da conta nova não encontra imagem da antiga',
        (tester) async {
      _prepare(tester);
      final server = _Auth(_a);
      const key = 'foto-ficticia';
      final cache = PaintingBinding.instance.imageCache;
      final seen = <bool>[];
      await tester.pumpWidget(SessionScope(
        loginPrefs: _LoginPrefs(),
        auth: server,
        forgetDeviceToken: () async {},
        child: _Probe(() => seen.add(cache.containsKey(key))),
      ));
      await _settle(tester, 3);
      cache.putIfAbsent(
        key,
        () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future),
      );

      server.emit(AuthChangeEvent.signedIn, _b);
      await _settle(tester, 3);

      // Uma montagem por conta: antes de guardar a imagem e depois da troca.
      expect(seen, [false, false]);
    });

    for (final (how, leave) in <(String, Future<void> Function(_App))>[
      ('saída manual', (app) => app.tapSair()),
      ('sessão expirada', (app) => app.emit(AuthChangeEvent.signedOut, null)),
      ('troca direta', (app) => app.emit(AuthChangeEvent.signedIn, _b)),
    ]) {
      testWidgets('o e-mail lembrado é apagado: $how', (tester) async {
        final app = _App(tester, logged: _a);
        await app.open();
        expect(app.prefs.clears, 0);

        await leave(app);

        expect(app.prefs.clears, 1);
        expect(app.prefs.email, isNull);
        tester.takeException();
      });
    }

    testWidgets('entrar ou renovar a sessão não apaga o e-mail',
        (tester) async {
      final app = _App(tester);
      await app.open();

      await app.emit(AuthChangeEvent.signedIn, _a);
      await app.emit(AuthChangeEvent.tokenRefreshed, _a);
      await app.emit(AuthChangeEvent.userUpdated, _a);

      expect(app.prefs.clears, 0);
      tester.takeException();
    });

    testWidgets('imagem que chega entre a troca e o descarte também sai',
        (tester) async {
      _prepare(tester);
      final server = _Auth(_a);
      const key = 'foto-atrasada-ficticia';
      final cache = PaintingBinding.instance.imageCache;
      var mounts = 0;
      var present = false;
      await tester.pumpWidget(SessionScope(
        auth: server,
        loginPrefs: _LoginPrefs(),
        forgetDeviceToken: () async {},
        // A árvore da conta nova monta depois da primeira limpeza e antes de o
        // container antigo ser descartado.
        child: _Probe(() {
          if (++mounts < 2) return;
          cache.putIfAbsent(
            key,
            () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future),
          );
          present = cache.containsKey(key);
        }),
      ));
      await _settle(tester, 3);

      server.emit(AuthChangeEvent.signedOut, null);
      await _settle(tester, 3);

      expect(present, isTrue);
      expect(cache.containsKey(key), isFalse);
    });

    testWidgets('imagens guardadas em memória são descartadas', (tester) async {
      final app = _App(tester, logged: _a);
      await app.open();
      const key = 'foto-ficticia';
      final cache = PaintingBinding.instance.imageCache;
      cache.putIfAbsent(
        key,
        () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future),
      );
      expect(cache.containsKey(key), isTrue);

      await app.emit(AuthChangeEvent.signedOut, null);

      expect(cache.containsKey(key), isFalse);
    });
  });

  group('chamada de Edge em voo que volta com sessão expirada', () {
    for (final (name, next, expected) in [
      ('outra conta já entrou: ninguém é derrubado', _b, 0),
      ('a conta saiu e ninguém entrou: nada a derrubar', null, 0),
      ('a mesma conta: sai como antes', _a, 1),
    ]) {
      test(name, () async {
        final functions = _Functions();
        final gotrue = _GoTrue(_a);
        final api = EdgeApiClient(client: _Client(functions, gotrue));

        final call = expectLater(
          api.invoke('funcao-ficticia'),
          throwsA(
            isA<AppException>().having(
              (e) => e.code,
              'code',
              AppExceptionCodes.sessionExpired,
            ),
          ),
        );
        gotrue.userId = next;
        functions.answer.complete(const FunctionResponse(
          status: 200,
          data: {
            'ok': false,
            'error': {'code': 'SESSION_EXPIRED', 'message': 'ficticio'},
          },
        ));
        await call;

        expect(gotrue.signOuts, expected);
      });
    }
  });

  test('e-mail lembrado: o arquivo some e a leitura espera o apagamento',
      () async {
    final dir = Directory.systemTemp.createTempSync('login_prefs_ficticio');
    addTearDown(() => dir.deleteSync(recursive: true));
    var slow = false;
    final store = LoginPrefsStore(directory: () async {
      if (slow) {
        slow = false;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      return dir;
    });
    await store.saveLastEmail('ficticio@ficticio.test');
    expect(await store.lastEmail(), 'ficticio@ficticio.test');

    // Sem esperar, como na troca de conta: quem lê em seguida já não vê.
    // O apagamento demora mais que a leitura.
    slow = true;
    unawaited(store.clear());
    expect(await store.lastEmail(), isNull);
    expect(dir.listSync(), isEmpty);

    await store.saveLastEmail('outro@ficticio.test');
    expect(await store.lastEmail(), 'outro@ficticio.test');
  });

  test('e-mail lembrado: gravação pedida antes do apagamento não volta',
      () async {
    final dir = Directory.systemTemp.createTempSync('login_prefs_ficticio');
    addTearDown(() => dir.deleteSync(recursive: true));
    var slow = true;
    final store = LoginPrefsStore(directory: () async {
      if (slow) {
        slow = false;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      return dir;
    });

    // A gravação demora mais que o apagamento pedido em seguida.
    final writing = store.saveLastEmail('conta-a@ficticio.test');
    final clearing = store.clear();
    await Future.wait([writing, clearing]);

    expect(await store.lastEmail(), isNull);
    expect(dir.listSync(), isEmpty);
  });

  group('registro do token: colisão no índice único', () {
    for (final (name, answers, posts, fails) in [
      ('colide uma vez: a segunda grava', [409, 201], 2, false),
      ('colide duas vezes: desiste em silêncio', [409, 409], 2, false),
      ('outro erro continua subindo', [500], 1, true),
    ]) {
      test(name, () async {
        // O teste de widgets bloqueia HTTP; aqui o servidor é local e falso.
        final blocked = HttpOverrides.current;
        HttpOverrides.global = null;
        addTearDown(() => HttpOverrides.global = blocked);
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        var received = 0;
        server.listen((request) async {
          await request.drain<void>();
          final status = answers[received++];
          request.response
            ..statusCode = status
            ..headers.contentType = ContentType.json
            ..write(status == 201
                ? ''
                : '{"code":"${status == 409 ? '23505' : 'XX000'}",'
                    '"message":"ficticio"}');
          await request.response.close();
        });
        final client = SupabaseClient(
          'http://127.0.0.1:${server.port}',
          'chave-ficticia',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        );
        addTearDown(client.dispose);

        final write =
            PushTokenRepository(client: client).upsertToken('token-ficticio');
        if (fails) {
          await expectLater(write, throwsA(isA<PostgrestException>()));
        } else {
          await write;
        }

        expect(received, posts);
      });
    }
  });

  group('gravação em voo quando a conta sai', () {
    for (final kind in [
      ReleaseKind.personality,
      ReleaseKind.questionnaires,
      ReleaseKind.results,
    ]) {
      for (final fails in [false, true]) {
        testWidgets(
            'liberação (${kind.name}, ${fails ? 'erro' : 'sucesso'}): '
            'sem aviso e sem exceção', (tester) async {
          _prepare(tester);
          final auth = _Auth(_a);
          final server = Completer<void>();
          final notices = <ReleaseNotice?>[];
          await tester.pumpWidget(SessionScope(
            loginPrefs: _LoginPrefs(),
            auth: auth,
            forgetDeviceToken: () async {},
            overrides: [
              personalityAssessmentRepositoryProvider
                  .overrideWithValue(_Personality(server)),
              questionnairesRepositoryProvider
                  .overrideWithValue(_Questionnaires(server)),
              patientsRepositoryProvider.overrideWithValue(_Patients(server)),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () async => notices.add(await confirmAndApply(
                      context,
                      patientId: 'paciente-ficticio',
                      kind: kind,
                      item: const ReleaseItem(
                        id: 'item',
                        title: 'Item fictício',
                        released: false,
                      ),
                    )),
                    child: const Text('abrir'),
                  ),
                ),
              ),
            ),
          ));
          await _settle(tester, 3);
          await tester.tap(find.text('abrir'));
          await _settle(tester);
          if (kind == ReleaseKind.results) {
            await tester.tap(find.byType(Checkbox));
            await _settle(tester, 3);
          }
          await tester.tap(find.text('Confirmar liberação'));
          await _settle(tester);
          expect(notices, isEmpty);

          auth.emit(AuthChangeEvent.signedOut, null);
          await _settle(tester);
          fails
              ? server.completeError(StateError('falha ficticia'))
              : server.complete();
          await _settle(tester);

          expect(notices, [null]);
          expect(find.byType(SnackBar), findsNothing);
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final fails in [false, true]) {
      for (final page in ['clínicas', 'usuários']) {
        testWidgets(
            'ativar/inativar em $page (${fails ? 'erro' : 'sucesso'}): '
            'sem aviso e sem exceção', (tester) async {
          _prepare(tester);
          final auth = _Auth(_a);
          final server = Completer<void>();
          final clinics = _Clinics(server);
          final users = _Users(server);
          await tester.pumpWidget(SessionScope(
            loginPrefs: _LoginPrefs(),
            auth: auth,
            forgetDeviceToken: () async {},
            overrides: [
              profileRepositoryProvider.overrideWithValue(_Profiles(auth)),
              clinicsRepositoryProvider.overrideWithValue(clinics),
              userManagementRepositoryProvider.overrideWithValue(users),
            ],
            child: MaterialApp(
              home: page == 'clínicas'
                  ? const ClinicsPage()
                  : const UserManagementPage(),
            ),
          ));
          await _settle(tester);
          await tester.tap(find.byType(Switch).first);
          await _settle(tester);
          await tester.tap(find.widgetWithText(FilledButton, 'Inativar'));
          await _settle(tester);
          expect(clinics.writes + users.writes, 1);

          auth.emit(AuthChangeEvent.signedOut, null);
          await _settle(tester);
          fails
              ? server.completeError(StateError('falha ficticia'))
              : server.complete();
          await _settle(tester);

          expect(find.byType(SnackBar), findsNothing);
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final page in ['clínicas', 'usuários']) {
      for (final action in ['inativar', 'excluir']) {
        testWidgets(
            '$page, $action: confirmação que chega depois da saída não grava',
            (tester) async {
          _prepare(tester);
          final auth = _Auth(_a);
          final server = Completer<void>();
          final clinics = _Clinics(server);
          final users = _Users(server)..active = action != 'excluir';
          await tester.pumpWidget(SessionScope(
            loginPrefs: _LoginPrefs(),
            auth: auth,
            forgetDeviceToken: () async {},
            overrides: [
              profileRepositoryProvider.overrideWithValue(
                  _Profiles(auth)..role = ProfileRole.platformAdmin),
              clinicsRepositoryProvider.overrideWithValue(clinics),
              userManagementRepositoryProvider.overrideWithValue(users),
            ],
            child: MaterialApp(
              home: page == 'clínicas'
                  ? const ClinicsPage()
                  : const UserManagementPage(),
            ),
          ));
          await _settle(tester);
          if (action == 'inativar') {
            await tester.tap(find.byType(Switch).first);
          } else {
            await tester.tap(find.byTooltip('Ações').last);
            await _settle(tester);
            await tester.tap(find.textContaining('Excluir').last);
          }
          await _settle(tester);
          // A fonte de teste é mais larga e estoura o diálogo; não é o assunto.
          tester.takeException();
          if (action == 'excluir' && page == 'clínicas') {
            await tester.enterText(
              find.byType(TextField).last,
              'Clínica Fictícia',
            );
            await _settle(tester, 3);
          }
          final confirm = tester.widget<ButtonStyleButton>(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.byWidgetPredicate((w) => w is FilledButton),
            ),
          );

          // A confirmação chega no mesmo instante da saída, antes do quadro.
          auth.emit(AuthChangeEvent.signedOut, null);
          confirm.onPressed!();
          await _settle(tester);

          expect(clinics.writes + users.writes, 0);
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final fails in [false, true]) {
      testWidgets(
          'acesso do paciente (${fails ? 'erro' : 'sucesso'}): sem exceção',
          (tester) async {
        _prepare(tester);
        tester.view.physicalSize = const Size(900, 4000);
        final auth = _Auth(_a);
        final server = Completer<void>();
        final repo = _Patients(server);
        await tester.pumpWidget(SessionScope(
          loginPrefs: _LoginPrefs(),
          auth: auth,
          forgetDeviceToken: () async {},
          overrides: [
            patientsRepositoryProvider.overrideWithValue(repo),
            psychologistsOptionsProvider.overrideWith((ref) async => const []),
          ],
          child: const MaterialApp(
            home: EditPatientPage(
              role: ProfileRole.psychologist,
              patient: Patient(
                id: 'p1',
                fullName: 'Pessoa Fictícia',
                email: 'ficha@ficticio.test',
                profileId: 'perfil-ficticio',
              ),
            ),
          ),
        ));
        await _settle(tester);
        await tester.enterText(
          find.widgetWithText(TextFormField, 'E-mail de acesso'),
          'outro@ficticio.test',
        );
        await tester.tap(find.text('Atualizar acesso'));
        await _settle(tester, 3);
        expect(repo.updates, 1);

        auth.emit(AuthChangeEvent.signedOut, null);
        await _settle(tester);
        fails
            ? server.completeError(StateError('falha ficticia'))
            : server.complete();
        await _settle(tester);

        expect(find.text('Acesso do paciente atualizado.'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

class _Personality extends Fake implements PersonalityAssessmentRepository {
  _Personality(this.server);
  final Completer<void> server;

  @override
  Future<void> setShared({required String id, required bool shared}) =>
      server.future;
}

class _Questionnaires extends Fake implements QuestionnairesRepository {
  _Questionnaires(this.server);
  final Completer<void> server;

  @override
  Future<void> assignQuestionnaire({
    required String patientId,
    required String questionnaireId,
    String? message,
  }) =>
      server.future;
}

class _Patients extends Fake implements PatientsRepository {
  _Patients(this.server);
  final Completer<void> server;
  int updates = 0;

  @override
  Future<Patient> setResultsReleased({
    required String patientId,
    required bool released,
  }) async {
    await server.future;
    return const Patient(id: 'p1', fullName: 'Pessoa Fictícia');
  }

  @override
  Future<void> updatePatientCredentials(
    UpdatePatientCredentialsRequest request,
  ) {
    updates++;
    return server.future;
  }
}

class _Clinics extends Fake implements ClinicsRepository {
  _Clinics(this.server);
  final Completer<void> server;
  int writes = 0;

  @override
  Future<List<ClinicSummary>> listClinics() async => const [
        ClinicSummary(
          id: 'c1',
          name: 'Clínica Fictícia',
          clinicType: 'clinic',
          isActive: true,
          createdAt: null,
          userCount: 0,
          patientCount: 0,
        ),
      ];

  @override
  Future<void> setClinicActive({
    required String clinicId,
    required bool isActive,
  }) {
    writes++;
    return server.future;
  }

  @override
  Future<void> deleteClinic({
    required String clinicId,
    required String confirmationName,
  }) {
    writes++;
    return server.future;
  }
}

class _Users extends Fake implements UserManagementRepository {
  _Users(this.server);
  final Completer<void> server;
  int writes = 0;

  /// Só quem está inativo pode ser excluído.
  bool active = true;

  @override
  Future<List<ClinicUser>> listClinicUsers() async => [
        ClinicUser(
          id: 'u1',
          clinicId: 'c1',
          clinicName: 'Clínica Fictícia',
          clinicType: 'clinic',
          clinicIsActive: true,
          fullName: 'Usuário Fictício',
          email: 'usuario@ficticio.test',
          role: ProfileRole.psychologist,
          isActive: active,
        ),
      ];

  @override
  Future<void> setUserActive({
    required String profileId,
    required bool isActive,
  }) {
    writes++;
    return server.future;
  }

  @override
  Future<void> deleteUser(String profileId) {
    writes++;
    return server.future;
  }
}

class _Functions extends FunctionsClient {
  _Functions() : super('http://localhost', const {});

  final answer = Completer<FunctionResponse>();

  @override
  Future<FunctionResponse> invoke(
    String functionName, {
    Map<String, String>? headers,
    Object? body,
    Iterable<MultipartFile>? files,
    Map<String, dynamic>? queryParameters,
    HttpMethod method = HttpMethod.post,
    String? region,
    Future<void>? abortSignal,
  }) =>
      answer.future;
}

class _GoTrue extends Fake implements GoTrueClient {
  _GoTrue(this.userId);
  String? userId;
  int signOuts = 0;

  @override
  User? get currentUser => userId == null ? null : _session(userId!).user;

  @override
  Future<void> signOut({SignOutScope scope = SignOutScope.local}) async {
    signOuts++;
  }
}

class _Client extends Fake implements SupabaseClient {
  _Client(this.functions, this.auth);

  @override
  final FunctionsClient functions;

  @override
  final GoTrueClient auth;
}

/// O e-mail lembrado, em memória (o de verdade grava no aparelho).
class _LoginPrefs implements LoginPrefsStore {
  String? email = 'conta-a@ficticio.test';
  int clears = 0;

  @override
  Future<Directory> Function() get directory => throw UnimplementedError();

  @override
  Future<String?> lastEmail() async => email;

  @override
  Future<void> saveLastEmail(String value) async => email = value;

  @override
  Future<void> clear() async {
    clears++;
    email = null;
  }
}
