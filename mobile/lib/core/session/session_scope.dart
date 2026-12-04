import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/data/login_prefs_store.dart';
import '../../features/auth/providers/auth_providers.dart';
import '../../features/onboarding/providers/onboarding_providers.dart';
import '../notifications/notification_providers.dart';
import '../notifications/notification_service.dart';
import '../notifications/push_recipient_marker.dart';
import '../router/app_router.dart';
import '../router/route_access.dart';
import '../theme/theme_controller.dart';

final _ended = Expando<bool>();

/// Há uma invalidação do token deste aparelho que não deu certo. Só um
/// sim/não, sem dado de ninguém.
const _pendingForgetKey = 'push_token_invalidation_pending';

/// Links que quem não está logado abre: valem também para a conta que entra.
final _entryPaths = RouteAccess.publicPaths.difference(
  {AppRoutes.splash, AppRoutes.onboarding, AppRoutes.login},
);

/// A conta dona de [container] já saiu: o que voltar de uma gravação em voo
/// deve ser ignorado, sem ler o container nem mostrar nada.
bool isAccountOver(ProviderContainer container) => _ended[container] ?? false;

/// Raiz do app: **um [ProviderContainer] por conta**.
///
/// Quando quem está logado sai ou é trocado (saída manual, sessão expirada,
/// saída remota, troca direta), tudo o que estava em memória é descartado de
/// uma vez: providers, roteador, telas e imagens. Assim nenhum provider novo
/// precisa lembrar de se limpar.
///
/// Passam para o container seguinte só preferências do aparelho (tema e
/// boas-vindas vistas) e o aviso para a tela de login.
///
/// Não sobrescreva em [overrides] o repositório de auth, os eventos de auth
/// nem a origem do token de push: use os parâmetros.
class SessionScope extends StatefulWidget {
  const SessionScope({
    super.key,
    required this.child,
    this.auth,
    this.overrides = const [],
    this.tokenSource = const PushTokenSource(),
    this.forgetDeviceToken = NotificationService.deleteToken,
    this.loginPrefs = const LoginPrefsStore(),
  });

  final Widget child;
  final AuthRepository? auth;
  final List<Override> overrides;
  final PushTokenSource tokenSource;

  /// Invalida no serviço de push o token deste aparelho, para a conta que saiu
  /// deixar de notificá-lo. Não grava nada no nosso servidor.
  final Future<void> Function() forgetDeviceToken;

  /// O e-mail lembrado no login, apagado quando a conta sai.
  final LoginPrefsStore loginPrefs;

  @override
  State<SessionScope> createState() => _SessionScopeState();
}

class _SessionScopeState extends State<SessionScope> {
  late final AuthRepository _auth = widget.auth ?? AuthRepository();
  late final StreamSubscription<AuthState> _subscription;
  late _Account _account;
  final _retired = <_Account>{};
  String? _userId;

  /// A ordem das operações com o token, comum a todas as contas.
  final _push = PushDeviceGate();

  /// Para quem o push deste aparelho pode aparecer.
  static const _recipient = PushRecipientMarker();

  @override
  void initState() {
    super.initState();
    // Aberto sem ninguém logado: repete a invalidação que ficou por fazer.
    if (_auth.currentSession == null) _retryPendingForget();
    final logged = _auth.currentSession?.user.id;
    _handOver(logged, clearShown: logged == null);
    _account = _open();
    _subscription = _auth.authStateChanges.listen(
      _onAuth,
      onError: (Object error, StackTrace stack) =>
          _account.addError(error, stack),
    );
  }

  void _onAuth(AuthState event) {
    final next = event.session?.user.id;
    final leaving = _userId != null && next != _userId;
    if (next != _userId) _handOver(next, clearShown: leaving);
    _userId = next;
    if (!leaving) {
      _account.add(event);
      return;
    }

    // A conta que sai não recebe o evento: nada dela reage nem recarrega.
    final old = _account;
    final auth = old.container.read(authControllerProvider.notifier);
    final message = next == null ? auth.exitMessage : null;
    auth.retire();
    _ended[old.container] = true;
    // Antes da tela nova: quem a ler espera o apagamento.
    widget.loginPrefs.clear();
    _forget();
    final fresh = _open(
      location: next == null
          ? AppRoutes.login
          : _entryLocation(old.container) ?? AppRoutes.splash,
      message: message,
      theme: old.container.exists(themeModeProvider)
          ? old.container.read(themeModeProvider)
          : null,
      onboardingSeen: old.container.exists(onboardingSeenProvider)
          ? old.container.read(onboardingSeenProvider).valueOrNull
          : null,
    )..add(event);

    // Antes de montar a árvore nova: o primeiro quadro dela já não encontra
    // imagem da conta anterior.
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    setState(() => _account = fresh);
    _retired.add(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _discard(old));
  }

  /// O push do aparelho passa a ser de [userId] (nulo: de ninguém). Com
  /// [clearShown], ou se o aparelho podia ser de outra conta, os avisos já na
  /// barra saem, depois que o marcador mudou; senão, só se repete uma limpeza
  /// que ficou por fazer. Nada aqui é esperado: a saída não trava.
  void _handOver(String? userId, {required bool clearShown}) {
    _recipient.set(userId).then(
          (heldByOther) => clearShown || heldByOther
              ? NotificationService.cancelShown()
              : NotificationService.retryCancelShown(),
        );
  }

  /// O link de entrada aberto na conta que sai (convite, recuperação,
  /// documentos), com os parâmetros; nulo se a tela era outra.
  String? _entryLocation(ProviderContainer container) {
    if (!container.exists(appRouterProvider)) return null;
    final matches =
        container.read(appRouterProvider).routerDelegate.currentConfiguration;
    if (matches.isEmpty) return null;
    final top = matches.last;
    final uri = top is ImperativeRouteMatch ? top.matches.uri : matches.uri;
    return _entryPaths.contains(uri.path) ? uri.toString() : null;
  }

  /// Invalida no serviço de push o token do aparelho, para a conta que saiu
  /// deixar de notificá-lo.
  ///
  /// Se **falhar** (ou passar do prazo), a conta seguinte registra o token
  /// mesmo assim: no servidor, o registro apaga a linha do mesmo token em outro
  /// perfil. Isso depende da migration 20261203120000_device_tokens_um_dono,
  /// que precisa estar em produção **antes** de o APK novo ser distribuído.
  /// Enquanto não der certo, fica anotada para a próxima abertura sem sessão,
  /// quando não há conta seguinte para limpar.
  void _forget() => _push.forget(() async {
        await _markPending(true);
        await widget.forgetDeviceToken();
        await _markPending(false);
      });

  void _retryPendingForget() => _push.forget(() async {
        if (!await _isPending()) return;
        await widget.forgetDeviceToken();
        await _markPending(false);
      });

  Future<bool> _isPending() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_pendingForgetKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _markPending(bool pending) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_pendingForgetKey, pending);
    } catch (_) {
      // Sem disco: nada a repetir depois.
    }
  }

  _Account _open({
    String? location,
    String? message,
    ThemeMode? theme,
    bool? onboardingSeen,
  }) {
    final account = _Account();
    account.container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_auth),
        authStateChangesProvider.overrideWith((ref) => account.events()),
        pushDeviceGateProvider.overrideWithValue(_push),
        pushTokenSourceProvider.overrideWithValue(
          _AccountTokens(widget.tokenSource, _push, account),
        ),
        appInitialLocationProvider.overrideWithValue(location),
        authRedirectMessageProvider.overrideWith((ref) => message),
        themeSeedProvider.overrideWithValue(theme),
        onboardingSeedProvider.overrideWithValue(onboardingSeen),
        ...widget.overrides,
      ],
    );
    return account;
  }

  /// Depois que as telas antigas saíram da árvore.
  void _discard(_Account account) {
    if (!_retired.remove(account)) return;
    account.container.dispose();
    // De novo: uma imagem da conta antiga pode ter terminado de carregar
    // depois da primeira limpeza.
    PaintingBinding.instance.imageCache.clear();
  }

  @override
  void dispose() {
    _subscription.cancel();
    for (final account in _retired.toList()) {
      _discard(account);
    }
    _account.container.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return UncontrolledProviderScope(
      key: ObjectKey(_account),
      container: _account.container,
      child: widget.child,
    );
  }
}

class _Account {
  late final ProviderContainer container;

  /// Só os eventos desta conta. O auth do Supabase reenvia todo o histórico a
  /// quem começa a escutar; aqui não passa nada da conta anterior.
  final _history = <AuthState>[];
  final _live = StreamController<AuthState>.broadcast(sync: true);

  void add(AuthState event) {
    _history.add(event);
    _live.add(event);
  }

  void addError(Object error, StackTrace stack) => _live.addError(error, stack);

  Stream<AuthState> events() => Stream.multi((out) {
        _history.forEach(out.add);
        final live = _live.stream.listen(out.add, onError: out.addError);
        out.onCancel = live.cancel;
      });
}

/// Token de push de uma conta: só é entregue na ordem do [PushDeviceGate], e
/// nada mais sai daqui depois que a conta saiu.
class _AccountTokens implements PushTokenSource {
  _AccountTokens(this._device, this._gate, this._account);

  final PushTokenSource _device;
  final PushDeviceGate _gate;
  final _Account _account;
  bool _allowed = false;

  bool get _over => isAccountOver(_account.container);

  @override
  Future<String?> current() async {
    if (_over) return null;
    await _gate.ready();
    if (_over) return null;
    _allowed = true;
    final token = await _device.current();
    return _over ? null : token;
  }

  @override
  Stream<String> get renewals =>
      _device.renewals.where((_) => _allowed && !_over);
}
