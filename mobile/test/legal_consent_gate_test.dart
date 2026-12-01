// Aceite dos Termos e da Política no acesso: o app só abre com o aceite das
// versões vigentes (todos os papéis). Só dados fictícios.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:terapia_esquema/core/errors/app_exception.dart';
import 'package:terapia_esquema/core/legal/legal_documents.dart';
import 'package:terapia_esquema/core/notifications/notification_providers.dart';
import 'package:terapia_esquema/core/notifications/push_token_repository.dart';
import 'package:terapia_esquema/core/router/app_router.dart';
import 'package:terapia_esquema/core/router/route_access.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/legal/data/legal_consent_repository.dart';
import 'package:terapia_esquema/features/legal/presentation/legal_consent_gate_page.dart';
import 'package:terapia_esquema/features/legal/presentation/legal_document_page.dart';
import 'package:terapia_esquema/features/legal/providers/legal_consent_providers.dart';
import 'package:terapia_esquema/features/onboarding/data/onboarding_store.dart';
import 'package:terapia_esquema/features/onboarding/providers/onboarding_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';

const _gate = AppRoutes.legalConsent;

AppException _offline() => AppException(
      code: AppExceptionCodes.network,
      message: 'Sem conexão fictícia.',
    );

UserProfile _profile(ProfileRole role, [String id = 'u1']) => UserProfile(
      id: id,
      clinicId: 'c1',
      role: role,
      fullName: 'Pessoa Fictícia',
      email: '$id@example.com',
      isActive: true,
    );

/// O servidor de mentira: [accepted] diz quem já aceitou.
class _Repo implements LegalConsentRepository {
  _Repo({Set<String>? accepted}) : accepted = accepted ?? {};

  /// Ids com aceite; [current] é quem está logado agora.
  final Set<String> accepted;
  String current = 'u1';

  Object? checkError;
  Object? acceptError;
  Completer<void>? holdCheck;
  Completer<void>? holdAccept;
  bool ignoreAccept = false;
  int checks = 0;
  int accepts = 0;

  @override
  Future<bool> hasAcceptedCurrent() async {
    checks++;
    final asking = current;
    await holdCheck?.future;
    if (checkError != null) throw checkError!;
    return accepted.contains(asking);
  }

  @override
  Future<void> acceptCurrent() async {
    accepts++;
    await holdAccept?.future;
    if (acceptError != null) throw acceptError!;
    if (!ignoreAccept) accepted.add(current);
  }
}

/// Boas-vindas já vistas (sem o plugin de arquivos no teste).
class _Onboarding extends OnboardingStore {
  const _Onboarding();

  @override
  Future<bool> hasSeen() async => true;
}

/// O aparelho de mentira: um token atual e as renovações.
class _Tokens implements PushTokenSource {
  final controller = StreamController<String>.broadcast();
  Completer<void>? hold;
  int asked = 0;

  @override
  Future<String?> current() async {
    asked++;
    await hold?.future;
    return 'token-ficticio';
  }

  @override
  Stream<String> get renewals => controller.stream;
}

/// A tabela de tokens: só guarda o que o app mandou gravar.
class _PushRepo implements PushTokenRepository {
  final saved = <String>[];

  @override
  Future<void> upsertToken(String token) async => saved.add(token);

  @override
  Future<void> deleteToken(String token) async => saved.remove(token);
}

class _Auth extends AuthController {
  _Auth(UserProfile? profile) : super(_Ref()) {
    state = AsyncValue<UserProfile?>.data(profile);
  }

  int signOuts = 0;

  void become(AsyncValue<UserProfile?> next) => state = next;

  @override
  Future<void> loadProfile() async {}

  @override
  Future<void> restoreSession() async {}

  @override
  Future<void> signOut() async {
    signOuts++;
    state = const AsyncValue.data(null);
  }
}

class _Ref implements Ref {
  @override
  ProviderSubscription<T> listen<T>(
    ProviderListenable<T> provider,
    void Function(T? previous, T next) listener, {
    void Function(Object error, StackTrace stackTrace)? onError,
    bool fireImmediately = false,
  }) =>
      _Subscription<T>();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Subscription<T> implements ProviderSubscription<T> {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Future<void> _settle(WidgetTester tester, [int frames = 15]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _App {
  _App(this.router, this.auth, this.tokens, this.push);

  final GoRouter router;
  final _Auth auth;
  final _Tokens tokens;
  final _PushRepo push;

  /// Chega um token renovado pelo aparelho.
  Future<void> renew(WidgetTester tester, String token) async {
    tokens.controller.add(token);
    await _settle(tester, 3);
  }

  String get location =>
      router.routerDelegate.currentConfiguration.last.matchedLocation;
}

/// O app com o roteador de verdade.
Future<_App> _pump(
  WidgetTester tester,
  _Repo repo, {
  ProfileRole role = ProfileRole.patient,
  bool loggedIn = true,
  Size size = const Size(412, 915),
  double textScale = 1,
  bool dark = false,
  _Tokens? tokens,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_home_psicologo': true,
    'coach_seen_tour_home_paciente': true,
  });
  final auth = _Auth(loggedIn ? _profile(role) : null);
  final device = tokens ?? _Tokens();
  final push = _PushRepo();
  late GoRouter router;
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authControllerProvider.overrideWith((ref) => auth),
      legalConsentRepositoryProvider.overrideWithValue(repo),
      onboardingStoreProvider.overrideWithValue(const _Onboarding()),
      pushTokenSourceProvider.overrideWithValue(device),
      pushTokenRepositoryProvider.overrideWithValue(push),
    ],
    child: Consumer(builder: (context, ref, _) {
      router = ref.watch(appRouterProvider);
      ref.watch(pushTokenSyncProvider); // como em app.dart
      return MaterialApp.router(
        theme: dark ? AppTheme.dark : AppTheme.light,
        routerConfig: router,
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      );
    }),
  ));
  await _settle(tester);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });
  return _App(router, auth, device, push);
}

/// Sai da tela de destino sem timers pendentes e confere que nada estourou.
Future<void> _leave(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 3));
  expect(tester.takeException(), isNull);
}

final _continue = find.widgetWithText(FilledButton, 'Continuar');
final _checkbox = find.byType(CheckboxListTile);

bool _enabled(WidgetTester tester) =>
    tester.widget<FilledButton>(_continue).onPressed != null;

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await _settle(tester, 3);
  await tester.tap(target);
  await _settle(tester);
}

Future<void> _check(WidgetTester tester) => _tap(tester, find.byType(Checkbox));

void main() {
  setUpAll(() async {
    // Letras reais: sem isto o teste mede com a fonte quadrada.
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      final file = File('assets/fonts/$f');
      if (file.existsSync()) {
        await ui.loadFontFromList(file.readAsBytesSync(),
            fontFamily: 'Poppins');
      }
    }
  });

  group('sem aceite', () {
    for (final role in ProfileRole.values) {
      testWidgets('${role.name}: cai no portão e não abre o app',
          (tester) async {
        final repo = _Repo();
        final app = await _pump(tester, repo, role: role);
        expect(app.location, _gate);
        expect(find.byType(LegalConsentGatePage), findsOneWidget);
        expect(find.text(LegalConsentGatePage.message), findsOneWidget);
        expect(find.text(LegalConsentGatePage.checkboxLabel), findsOneWidget);
        expect(find.text('Sair'), findsOneWidget);
        // Sem voltar.
        expect(find.byType(AppBar), findsNothing);
        expect(find.byTooltip('Voltar'), findsNothing);
        expect(app.router.canPop(), isFalse);

        for (final target in [
          RouteAccess.homeFor(role),
          '/profile',
          '${RouteAccess.homeFor(role)}/qualquer',
          AppRoutes.splash,
          AppRoutes.login,
          AppRoutes.onboarding,
        ]) {
          app.router.go(target);
          await _settle(tester);
          expect(app.location, _gate, reason: target);
        }
        expect(repo.accepts, 0);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('o texto aprovado é exatamente este', (tester) async {
      expect(
        LegalConsentGatePage.message,
        'Antes de continuar, leia e aceite os Termos de Uso e a Política de '
        'Privacidade do EsquemaCore.',
      );
      expect(
        LegalConsentGatePage.checkboxLabel,
        'Li e aceito os Termos de Uso e a Política de Privacidade.',
      );
    });

    testWidgets('"Continuar" só habilita com a caixa marcada', (tester) async {
      final repo = _Repo();
      await _pump(tester, repo);
      expect(tester.widget<CheckboxListTile>(_checkbox).value, isFalse);
      expect(_enabled(tester), isFalse);
      await tester.tap(_continue, warnIfMissed: false);
      await _settle(tester, 3);
      expect(repo.accepts, 0);
      await _check(tester);
      expect(_enabled(tester), isTrue);
      await _check(tester);
      expect(_enabled(tester), isFalse);
      expect(tester.takeException(), isNull);
    });

    for (final role in ProfileRole.values) {
      testWidgets('${role.name}: aceitar grava uma vez e abre o início',
          (tester) async {
        final repo = _Repo();
        final app = await _pump(tester, repo, role: role);
        await _check(tester);
        repo.holdAccept = Completer<void>();
        await tester.tap(_continue);
        await tester.pump();
        // Enviando: sem segundo toque, sem sair no meio.
        expect(_enabled(tester), isFalse);
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, 'Sair'))
              .onPressed,
          isNull,
        );
        await tester.tap(_continue, warnIfMissed: false);
        repo.holdAccept!.complete();
        await _settle(tester);
        expect(repo.accepts, 1);
        // Perguntou de novo ao servidor antes de abrir.
        expect(repo.checks, 2);
        expect(app.location, RouteAccess.homeFor(role));
        await _leave(tester);
      });
    }

    testWidgets('falha ao gravar: continua no portão e dá para repetir',
        (tester) async {
      final repo = _Repo()..acceptError = _offline();
      final app = await _pump(tester, repo);
      await _check(tester);
      await _tap(tester, _continue);
      expect(app.location, _gate);
      expect(find.textContaining('conexão'), findsOneWidget);
      expect(_enabled(tester), isTrue);
      repo.acceptError = null;
      await _tap(tester, _continue);
      expect(repo.accepts, 2);
      expect(app.location, '/patient');
      await _leave(tester);
    });

    testWidgets('o servidor não confirma o aceite: continua fechado',
        (tester) async {
      final repo = _Repo()..ignoreAccept = true;
      final app = await _pump(tester, repo);
      await _check(tester);
      await _tap(tester, _continue);
      expect(repo.accepts, 1);
      expect(app.location, _gate);
      expect(find.text(LegalConsentGatePage.message), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final (link, route, title) in const [
      ('Ler termos', AppRoutes.terms, LegalDocuments.termsTitle),
      ('Ler privacidade', AppRoutes.privacy, LegalDocuments.privacyTitle),
    ]) {
      testWidgets('"$link" abre o documento e volta ao portão', (tester) async {
        final app = await _pump(tester, _Repo());
        await _check(tester);
        await _tap(tester, find.text(link));
        expect(find.byType(LegalDocumentPage), findsOneWidget);
        expect(find.text(title), findsWidgets);
        await _tap(tester, find.byTooltip('Voltar'));
        expect(find.byType(LegalDocumentPage), findsNothing);
        expect(app.location, _gate);
        // A marcação continua.
        expect(_enabled(tester), isTrue);
        app.router.go(route);
        await _settle(tester);
        expect(app.location, route);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('"Sair" encerra a sessão e vai ao login', (tester) async {
      final app = await _pump(tester, _Repo());
      await _tap(tester, find.text('Sair'));
      expect(app.auth.signOuts, 1);
      expect(app.location, AppRoutes.login);
      expect(find.byType(LegalConsentGatePage), findsNothing);
      app.router.go(_gate);
      await _settle(tester);
      expect(app.location, AppRoutes.login);
      await _leave(tester);
    });
  });

  group('com aceite', () {
    for (final role in ProfileRole.values) {
      testWidgets('${role.name}: entra direto, sem ver o portão',
          (tester) async {
        final repo = _Repo(accepted: {'u1'});
        final app = await _pump(tester, repo, role: role);
        expect(app.location, RouteAccess.homeFor(role));
        expect(find.byType(LegalConsentGatePage), findsNothing);
        app.router.go(_gate);
        await _settle(tester);
        expect(app.location, RouteAccess.homeFor(role));
        app.router.go('/profile');
        await _settle(tester);
        expect(app.location, '/profile');
        // Uma consulta basta para a navegação toda.
        expect(repo.checks, 1);
        await _leave(tester);
      });
    }

    testWidgets('recarregar o perfil não consulta nem bloqueia de novo',
        (tester) async {
      final repo = _Repo(accepted: {'u1'});
      final app = await _pump(tester, repo);
      app.auth.become(const AsyncValue.loading());
      await _settle(tester);
      app.auth.become(AsyncValue.data(_profile(ProfileRole.patient)));
      await _settle(tester);
      expect(app.location, '/patient');
      expect(repo.checks, 1);
      await _leave(tester);
    });
  });

  group('notificações só depois do aceite', () {
    Future<void> nothing(WidgetTester tester, _App app) async {
      await app.renew(tester, 'token-renovado');
      expect(app.tokens.asked, 0);
      expect(app.tokens.controller.hasListener, isFalse);
      expect(app.push.saved, isEmpty);
    }

    for (final role in ProfileRole.values) {
      testWidgets('${role.name}: sem aceite nada é pedido nem gravado',
          (tester) async {
        final app = await _pump(tester, _Repo(), role: role);
        expect(app.location, _gate);
        await nothing(tester, app);
        await _leave(tester);
      });
    }

    testWidgets('consulta em andamento: nada; confirmada, grava uma vez',
        (tester) async {
      final repo = _Repo(accepted: {'u1'})..holdCheck = Completer<void>();
      final app = await _pump(tester, repo);
      await nothing(tester, app);
      repo.holdCheck!.complete();
      await _settle(tester);
      expect(app.push.saved, ['token-ficticio']);
      await _leave(tester);
    });

    testWidgets('erro na consulta: nada; deu certo depois, grava uma vez',
        (tester) async {
      final repo = _Repo(accepted: {'u1'})..checkError = _offline();
      final app = await _pump(tester, repo);
      await nothing(tester, app);
      await _tap(tester, find.text('Tentar de novo'));
      await nothing(tester, app);
      repo.checkError = null;
      await _tap(tester, find.text('Tentar de novo'));
      expect(app.push.saved, ['token-ficticio']);
      await _leave(tester);
    });

    testWidgets('falha ao aceitar: nada é gravado', (tester) async {
      final repo = _Repo()..acceptError = _offline();
      final app = await _pump(tester, repo);
      await _check(tester);
      await _tap(tester, _continue);
      await nothing(tester, app);
      await _leave(tester);
    });

    testWidgets('aceitar no portão grava uma vez e passa a ouvir renovações',
        (tester) async {
      final app = await _pump(tester, _Repo());
      await nothing(tester, app);
      await _check(tester);
      await _tap(tester, _continue);
      expect(app.push.saved, ['token-ficticio']);
      expect(app.tokens.asked, 1);
      await app.renew(tester, 'token-renovado');
      expect(app.push.saved, ['token-ficticio', 'token-renovado']);
      await _leave(tester);
    });

    testWidgets('já aceito: grava uma vez e navegar não repete',
        (tester) async {
      final app = await _pump(tester, _Repo(accepted: {'u1'}));
      app.router.go('/profile');
      await _settle(tester);
      expect(app.push.saved, ['token-ficticio']);
      // Perfil recarregado: um só ouvinte, cada renovação grava uma vez.
      app.auth.become(const AsyncValue.loading());
      await _settle(tester);
      app.auth.become(AsyncValue.data(_profile(ProfileRole.patient)));
      await _settle(tester);
      app.push.saved.clear();
      await app.renew(tester, 'token-renovado');
      expect(app.push.saved, ['token-renovado']);
      await _leave(tester);
    });

    testWidgets('ao sair para de ouvir; a conta sem aceite não grava',
        (tester) async {
      final repo = _Repo(accepted: {'u1'});
      final app = await _pump(tester, repo);
      await app.auth.signOut();
      await _settle(tester);
      app.push.saved.clear();
      expect(app.tokens.controller.hasListener, isFalse);
      repo.current = 'u2';
      app.auth.become(AsyncValue.data(_profile(ProfileRole.patient, 'u2')));
      await _settle(tester);
      expect(app.location, _gate);
      await app.renew(tester, 'token-renovado');
      expect(app.push.saved, isEmpty);
      await _leave(tester);
    });

    testWidgets('token que chega depois de sair é descartado', (tester) async {
      final tokens = _Tokens()..hold = Completer<void>();
      final app = await _pump(tester, _Repo(accepted: {'u1'}), tokens: tokens);
      expect(tokens.asked, 1);
      await app.auth.signOut();
      await _settle(tester);
      tokens.hold!.complete();
      await _settle(tester);
      expect(app.push.saved, isEmpty);
      await _leave(tester);
    });
  });

  group('outra conta no mesmo aparelho', () {
    testWidgets('não herda o aceite de quem saiu', (tester) async {
      final repo = _Repo(accepted: {'u1'});
      final app = await _pump(tester, repo);
      expect(app.location, '/patient');
      await app.auth.signOut();
      await _settle(tester);
      expect(app.location, AppRoutes.login);
      repo.current = 'u2';
      app.auth.become(
        AsyncValue.data(_profile(ProfileRole.psychologist, 'u2')),
      );
      await _settle(tester);
      expect(app.location, _gate);
      await _leave(tester);
    });

    testWidgets('troca direta de conta também é conferida', (tester) async {
      final repo = _Repo(accepted: {'u1'});
      final app = await _pump(tester, repo);
      repo
        ..current = 'u2'
        ..holdCheck = Completer<void>();
      app.auth.become(AsyncValue.data(_profile(ProfileRole.patient, 'u2')));
      await _settle(tester);
      expect(app.location, _gate);
      repo.holdCheck!.complete();
      await _settle(tester);
      expect(app.location, _gate);
      expect(find.text(LegalConsentGatePage.message), findsOneWidget);
      await _leave(tester);
    });

    for (final accepted in [false, true]) {
      testWidgets(
          'sair não consulta o servidor '
          '(${accepted ? 'com o app aberto' : 'no portão'})', (tester) async {
        final repo = _Repo(accepted: {if (accepted) 'u1'});
        final app = await _pump(tester, repo);
        expect(repo.checks, 1);
        await app.auth.signOut();
        await _settle(tester);
        expect(repo.checks, 1);
        await _leave(tester);
      });
    }

    testWidgets('sair e voltar consulta o servidor de novo', (tester) async {
      final repo = _Repo(accepted: {'u1'});
      final app = await _pump(tester, repo);
      await app.auth.signOut();
      await _settle(tester);
      // Versão nova (ou aceite desfeito no servidor): o portão volta.
      repo
        ..accepted.clear()
        ..holdCheck = Completer<void>();
      app.auth.become(AsyncValue.data(_profile(ProfileRole.patient)));
      await _settle(tester);
      // A resposta antiga ("aceito") não vale enquanto consulta de novo.
      expect(app.location, AppRoutes.login);
      app.router.go('/patient');
      await _settle(tester);
      expect(app.location, _gate);
      repo.holdCheck!.complete();
      await _settle(tester);
      expect(app.location, _gate);
      expect(find.text(LegalConsentGatePage.message), findsOneWidget);
      expect(repo.checks, 2);
      await _leave(tester);
    });
  });

  group('consulta em andamento', () {
    testWidgets('na abertura espera na splash; depois entra', (tester) async {
      final repo = _Repo(accepted: {'u1'})..holdCheck = Completer<void>();
      final app = await _pump(tester, repo);
      expect(app.location, AppRoutes.splash);
      repo.holdCheck!.complete();
      await _settle(tester);
      expect(app.location, '/patient');
      await _leave(tester);
    });

    testWidgets('rota protegida fica no portão, carregando', (tester) async {
      final repo = _Repo(accepted: {'u1'})..holdCheck = Completer<void>();
      final app = await _pump(tester, repo);
      app.router.go('/patient');
      await _settle(tester);
      expect(app.location, _gate);
      expect(find.text('Carregando...'), findsOneWidget);
      expect(_checkbox, findsNothing);
      expect(_continue, findsNothing);
      expect(find.text('Sair'), findsOneWidget);
      repo.holdCheck!.complete();
      await _settle(tester);
      expect(app.location, '/patient');
      await _leave(tester);
    });

    testWidgets('no login (acabou de entrar) espera lá', (tester) async {
      final repo = _Repo();
      final app = await _pump(tester, repo, loggedIn: false);
      expect(app.location, AppRoutes.login);
      repo.holdCheck = Completer<void>();
      app.auth.become(AsyncValue.data(_profile(ProfileRole.patient)));
      await _settle(tester);
      expect(app.location, AppRoutes.login);
      repo.holdCheck!.complete();
      await _settle(tester);
      expect(app.location, _gate);
      await _leave(tester);
    });
  });

  group('erro na consulta', () {
    testWidgets('não libera; "Tentar de novo" consulta outra vez',
        (tester) async {
      final repo = _Repo(accepted: {'u1'})..checkError = _offline();
      final app = await _pump(tester, repo);
      expect(app.location, _gate);
      expect(find.text('Tentar de novo'), findsOneWidget);
      expect(find.textContaining('conexão'), findsOneWidget);
      expect(find.text('Sair'), findsOneWidget);
      expect(_checkbox, findsNothing);
      expect(_continue, findsNothing);
      for (final target in ['/patient', '/profile', AppRoutes.splash]) {
        app.router.go(target);
        await _settle(tester);
        expect(app.location, _gate, reason: target);
      }
      // Ainda com erro: continua fechado.
      await _tap(tester, find.text('Tentar de novo'));
      expect(app.location, _gate);
      expect(repo.checks, 2);
      repo
        ..checkError = null
        ..holdCheck = Completer<void>();
      await _tap(tester, find.text('Tentar de novo'));
      expect(find.text('Carregando...'), findsOneWidget);
      expect(app.location, _gate);
      repo.holdCheck!.complete();
      await _settle(tester);
      expect(app.location, '/patient');
      await _leave(tester);
    });

    testWidgets('dá para sair estando com erro', (tester) async {
      final repo = _Repo()..checkError = StateError('falha fictícia');
      final app = await _pump(tester, repo);
      await _tap(tester, find.text('Sair'));
      expect(app.location, AppRoutes.login);
      await _leave(tester);
    });
  });

  testWidgets('sem login, o portão leva ao login', (tester) async {
    final repo = _Repo();
    final app = await _pump(tester, repo, loggedIn: false);
    app.router.go(_gate);
    await _settle(tester);
    expect(app.location, AppRoutes.login);
    expect(repo.checks, 0);
    await _leave(tester);
  });

  group('letra grande (1,3) sem estouro', () {
    for (final size in const [
      Size(320, 568),
      Size(360, 640),
      Size(412, 915),
      Size(1280, 800),
    ]) {
      for (final dark in [false, true]) {
        final name = '${size.width.toInt()} px, ${dark ? 'escuro' : 'claro'}';
        testWidgets('$name: formulário e erro', (tester) async {
          final repo = _Repo()..acceptError = _offline();
          await _pump(tester, repo, size: size, textScale: 1.3, dark: dark);
          await _check(tester);
          await _tap(tester, _continue);
          await _tap(tester, find.text('Ler privacidade'));
          await _tap(tester, find.byTooltip('Voltar'));
          await tester.ensureVisible(find.text('Sair'));
          expect(tester.takeException(), isNull);
        });

        testWidgets('$name: erro na consulta', (tester) async {
          final repo = _Repo()..checkError = StateError('falha fictícia');
          await _pump(tester, repo, size: size, textScale: 1.3, dark: dark);
          await tester.ensureVisible(find.text('Sair'));
          expect(find.text('Tentar de novo'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('repositório: as chamadas ao servidor', () {
    // Servidor local de mentira; o teste de tela bloqueia HTTP por padrão.
    late HttpOverrides? blocked;
    late HttpServer server;
    late SupabaseClient client;
    final calls = <(String, String, Object?)>[];
    var status = 200;
    var reply = 'true';

    setUp(() async {
      blocked = HttpOverrides.current;
      HttpOverrides.global = null;
      calls.clear();
      status = 200;
      reply = 'true';
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        calls.add((request.method, request.uri.path, jsonDecode(body)));
        request.response.statusCode = status;
        request.response.headers.contentType = ContentType.json;
        request.response.write(reply);
        await request.response.close();
      });
      client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'chave-ficticia',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
    });

    tearDown(() async {
      await client.dispose();
      await server.close(force: true);
      HttpOverrides.global = blocked;
    });

    const versions = {
      'p_terms_version': LegalDocuments.termsVersion,
      'p_privacy_version': LegalDocuments.privacyVersion,
    };

    test('consulta com as versões vigentes; só true libera', () async {
      final repo = LegalConsentRepository(client: client);
      expect(await repo.hasAcceptedCurrent(), isTrue);
      reply = 'false';
      expect(await repo.hasAcceptedCurrent(), isFalse);
      reply = 'null';
      expect(await repo.hasAcceptedCurrent(), isFalse);
      reply = '"true"';
      expect(await repo.hasAcceptedCurrent(), isFalse);
      expect(calls.first.$1, 'POST');
      expect(calls.first.$2, '/rest/v1/rpc/has_accepted_legal_documents');
      expect(calls.first.$3, versions);
    });

    test('aceite manda só as versões (quem e quando são do servidor)',
        () async {
      status = 204;
      reply = '';
      await LegalConsentRepository(client: client).acceptCurrent();
      expect(calls.single.$2, '/rest/v1/rpc/accept_current_legal_documents');
      expect(calls.single.$3, versions);
    });

    test('erro do servidor vira exceção do app (não libera)', () async {
      status = 404;
      reply = '{"code":"PGRST202","message":"function not found"}';
      final repo = LegalConsentRepository(client: client);
      await expectLater(
          repo.hasAcceptedCurrent(), throwsA(isA<AppException>()));
      await expectLater(repo.acceptCurrent(), throwsA(isA<AppException>()));
    });
  });
}
