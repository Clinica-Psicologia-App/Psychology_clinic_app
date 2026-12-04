import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/error_mapper.dart';
import '../../../core/notifications/notification_providers.dart';
import '../../legal/providers/legal_consent_providers.dart';
import '../../profile/providers/profile_providers.dart';
import '../data/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

final authStateChangesProvider = StreamProvider<AuthState>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges;
});

final authSessionProvider = Provider<Session?>((ref) {
  ref.watch(authStateChangesProvider);
  return ref.watch(authRepositoryProvider).currentSession;
});

/// Mensagem exibida na tela de login após redirect (ex.: sessão expirada).
final authRedirectMessageProvider = StateProvider<String?>((ref) => null);

/// Indica que há uma sessão de recuperação de senha ativa (link de e-mail clicado).
/// Enquanto verdadeiro, o router redireciona para /update-password.
final passwordRecoveryActiveProvider = StateProvider<bool>((ref) => false);

class AuthController extends StateNotifier<AsyncValue<UserProfile?>> {
  AuthController(this._ref) : super(const AsyncValue.loading()) {
    _listenAuth();
  }

  final Ref _ref;
  bool _hadAuthenticatedSession = false;
  bool _retired = false;

  /// A conta deste controller saiu: uma resposta atrasada não age mais sobre a
  /// sessão, que já pode ser de outra pessoa.
  void retire() => _retired = true;

  String? get _sessionUserId =>
      _ref.read(authRepositoryProvider).currentSession?.user.id;

  /// A conta [owner] já não é a deste controller nem a da sessão.
  bool _isGone(String? owner) {
    if (_retired || !mounted) return true;
    final current = _sessionUserId;
    return current != null && current != owner;
  }

  void _listenAuth() {
    _ref.listen<AsyncValue<AuthState>>(authStateChangesProvider, (prev, next) {
      final authState = next.valueOrNull;
      if (authState == null) return;

      final event = authState.event;
      final session = authState.session;

      if (session == null) {
        if (_hadAuthenticatedSession && event == AuthChangeEvent.signedOut) {
          _setRedirectMessage(
            userMessageForCode(AppExceptionCodes.sessionExpired),
          );
        }
        _hadAuthenticatedSession = false;
        state = const AsyncValue.data(null);
        return;
      }

      _hadAuthenticatedSession = true;

      switch (event) {
        case AuthChangeEvent.tokenRefreshed:
          // Mantém profile em memória; não exibe loading global.
          break;
        case AuthChangeEvent.initialSession:
        case AuthChangeEvent.signedIn:
          loadProfile();
          break;
        case AuthChangeEvent.userUpdated:
          // Durante recuperação de senha, o usuário fará logout após atualizar.
          // Não carrega profile aqui para evitar redirect indevido para home.
          if (!_ref.read(passwordRecoveryActiveProvider)) {
            loadProfile();
          }
          break;
        case AuthChangeEvent.passwordRecovery:
          // Sessão de recuperação recebida via link de e-mail.
          // Sinaliza o router para navegar a /update-password.
          _ref.read(passwordRecoveryActiveProvider.notifier).state = true;
          state = const AsyncValue.data(null);
          break;
        case AuthChangeEvent.mfaChallengeVerified:
          break;
        case AuthChangeEvent.signedOut:
          // Limpa o modo de recuperação ao sair (inclusive após redefinir senha).
          _ref.read(passwordRecoveryActiveProvider.notifier).state = false;
          state = const AsyncValue.data(null);
          break;
        default:
          state = const AsyncValue.data(null);
      }
    });
  }

  void _setRedirectMessage(String message) {
    _ref.read(authRedirectMessageProvider.notifier).state = message;
  }

  void clearRedirectMessage() {
    _ref.read(authRedirectMessageProvider.notifier).state = null;
  }

  Future<void> loadProfile() async {
    if (!_ref.read(authRepositoryProvider).hasSession) {
      state = const AsyncValue.data(null);
      return;
    }

    final owner = _sessionUserId;
    state = const AsyncValue.loading();
    try {
      final profile =
          await _ref.read(profileRepositoryProvider).fetchCurrentProfile();
      if (_isGone(owner)) return;
      state = AsyncValue.data(profile);
    } catch (e, st) {
      if (_isGone(owner)) return;
      await _handleAuthFailure(mapToAppException(e), st);
    }
  }

  Future<void> _handleAuthFailure(AppException ex, StackTrace st) async {
    if (ex.code == AppExceptionCodes.sessionExpired ||
        ex.code == AppExceptionCodes.unauthorized) {
      _setRedirectMessage(userMessageFor(ex));
      await _safeSignOut();
      if (mounted) state = const AsyncValue.data(null);
      return;
    }

    if (ex.code == AppExceptionCodes.profileNotFound) {
      _setRedirectMessage(userMessageFor(ex));
      await _safeSignOut();
      if (mounted) state = const AsyncValue.data(null);
      return;
    }

    state = AsyncValue.error(ex, st);
  }

  Future<void> _safeSignOut() async {
    if (_retired) return;
    // Saída pedida pelo app: o aviso já escolhido não vira "sessão expirada".
    _hadAuthenticatedSession = false;
    try {
      await _ref.read(authRepositoryProvider).signOut();
    } catch (_) {
      // Limpa estado local mesmo se signOut remoto falhar.
    }
  }

  Future<void> signIn(String email, String password) async {
    clearRedirectMessage();
    state = const AsyncValue.loading();
    try {
      await _ref.read(authRepositoryProvider).signInWithEmail(
            email: email,
            password: password,
          );
      if (!mounted) return;
      final profile =
          await _ref.read(profileRepositoryProvider).fetchCurrentProfile();
      if (!mounted) return;
      _hadAuthenticatedSession = true;
      state = AsyncValue.data(profile);
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(mapToAppException(e), st);
    }
  }

  /// A próxima saída é pedida pelo app: não é sessão expirada. [message] é o
  /// aviso que a tela de login deve mostrar.
  void announceSignOut(String message) {
    _hadAuthenticatedSession = false;
    _setRedirectMessage(message);
  }

  /// O aviso a levar para a tela de login quando esta conta sai.
  String? get exitMessage =>
      _ref.read(authRedirectMessageProvider) ??
      (_hadAuthenticatedSession
          ? userMessageForCode(AppExceptionCodes.sessionExpired)
          : null);

  /// Tempo máximo que a saída espera para tirar o aparelho do servidor.
  static const pushRemovalTimeout = Duration(seconds: 3);

  /// Saída pedida pela pessoa: enquanto ainda há sessão, apaga do servidor a
  /// linha deste aparelho. Melhor esforço: sem rede, sem serviço ou além do
  /// tempo, a saída segue (a invalidação no aparelho continua valendo).
  Future<void> removePushRegistration() async {
    final auth = _ref.read(authRepositoryProvider);
    final owner = auth.currentSession?.user.id;
    if (owner == null) return;
    // Sem o aceite confirmado, nenhum token é pedido (nem havia o que apagar
    // desta entrada).
    if (state.valueOrNull != null &&
        !_ref.read(legalConsentProvider(owner)).grantsAccess) {
      return;
    }
    final source = _ref.read(pushTokenSourceProvider);
    final repository = _ref.read(pushTokenRepositoryProvider);
    var waiting = true;
    Future<void> remove() async {
      final token = await source.current();
      // Nunca depois de desistir nem já em outra sessão.
      if (token == null || !waiting) return;
      if (auth.currentSession?.user.id != owner) return;
      await repository.deleteToken(token);
    }

    try {
      await remove().timeout(pushRemovalTimeout);
    } catch (_) {
      // Melhor esforço.
    } finally {
      waiting = false;
    }
  }

  Future<void> signOut() async {
    clearRedirectMessage();
    _hadAuthenticatedSession = false;
    final owner = _ref.read(authRepositoryProvider).currentSession?.user.id;
    await removePushRegistration();
    // A conta pode ter saído ou mudado enquanto isso: não derrubar a seguinte.
    if (_isGone(owner)) return;
    // O auth avisa a saída antes de terminar a chamada: quando ela volta, este
    // controller pode já ter sido descartado junto com a conta.
    try {
      await _ref.read(authRepositoryProvider).signOut();
    } catch (_) {
      // A sessão local já foi encerrada.
    }
    if (mounted) state = const AsyncValue.data(null);
  }

  Future<void> restoreSession() async {
    state = const AsyncValue.loading();

    final repo = _ref.read(authRepositoryProvider);
    var session = repo.currentSession;

    // Sem sessão, o aviso da saída continua valendo para a tela de login.
    if (session == null) {
      state = const AsyncValue.data(null);
      return;
    }
    clearRedirectMessage();
    // Havia sessão: se o auth a encerrar durante a renovação, é expiração.
    _hadAuthenticatedSession = true;
    final owner = session.user.id;

    final expiresAt = session.expiresAt;
    if (expiresAt != null) {
      final expiry = DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000);
      if (DateTime.now().isAfter(expiry.subtract(const Duration(minutes: 1)))) {
        session = await repo.refreshSession();
        if (_isGone(owner)) return;
        if (session == null) {
          _setRedirectMessage(
            userMessageForCode(AppExceptionCodes.sessionExpired),
          );
          await _safeSignOut();
          if (mounted) state = const AsyncValue.data(null);
          return;
        }
      }
    }

    _hadAuthenticatedSession = true;
    await loadProfile();
  }
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AsyncValue<UserProfile?>>((ref) {
  return AuthController(ref);
});
