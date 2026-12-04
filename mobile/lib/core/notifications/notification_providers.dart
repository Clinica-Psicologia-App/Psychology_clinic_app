import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../notifications/notification_service.dart';
import '../notifications/push_token_repository.dart';
import '../../features/auth/providers/auth_providers.dart';
import '../../features/legal/providers/legal_consent_providers.dart';

final pushTokenRepositoryProvider = Provider<PushTokenRepository>(
  (_) => PushTokenRepository(),
);

/// De onde vêm os tokens deste aparelho (trocado nos testes).
class PushTokenSource {
  const PushTokenSource();

  Future<String?> current() => NotificationService.getToken();

  Stream<String> get renewals => NotificationService.tokenStream;
}

final pushTokenSourceProvider = Provider<PushTokenSource>(
  (_) => const PushTokenSource(),
);

/// Ordem das operações com o token **deste aparelho**. É um só para o app
/// inteiro (o escopo por conta passa o mesmo adiante), para que o último
/// registro gravado seja sempre o da conta atual:
///
/// - quem entra só pega o token depois que todo registro já enviado terminou
///   (com sucesso ou erro): o de uma conta anterior não chega depois;
/// - espera também a invalidação em andamento, por no máximo [deleteLimit]. Se
///   ela terminar depois disso, [invalidatedLate] avisa: quem está logado pega
///   o token novo e registra de novo.
class PushDeviceGate {
  static const deleteLimit = Duration(seconds: 10);

  final _writes = <Future<void>>{};
  final _late = StreamController<void>.broadcast();
  Future<void>? _deletion;
  bool _deleting = false;

  Stream<void> get invalidatedLate => _late.stream;

  /// Nunca há duas invalidações ao mesmo tempo.
  void forget(Future<void> Function() delete) {
    if (_deleting) return;
    _deleting = true;
    var gaveUp = false;
    Future<void> run() async {
      try {
        await delete();
      } catch (_) {
        // O registro seguinte limpa no servidor.
      } finally {
        _deleting = false;
        if (gaveUp) _late.add(null);
      }
    }

    _deletion = run().timeout(deleteLimit, onTimeout: () => gaveUp = true);
  }

  /// Envia um registro e o acompanha até terminar. Registro de push é melhor
  /// esforço: uma falha não sobe (o próximo login ou renovação registra).
  Future<void> write(Future<void> Function() upsert) {
    late final Future<void> ended;
    ended = Future<void>.sync(upsert)
        .then<void>((_) {}, onError: (Object _, StackTrace __) {})
        .whenComplete(() => _writes.remove(ended));
    _writes.add(ended);
    return ended;
  }

  /// Quando já se pode pegar o token para registrar.
  Future<void> ready() => Future.wait<void>([
        if (_deletion != null) _deletion!,
        ..._writes,
      ]);
}

final pushDeviceGateProvider = Provider<PushDeviceGate>(
  (_) => PushDeviceGate(),
);

/// Sincroniza o token FCM com o Supabase de quem está logado **e** com o aceite
/// dos Termos e da Política confirmado. Sem aceite, durante a consulta ou com
/// erro, nenhum token é pedido, ouvido ou gravado.
final pushTokenSyncProvider = Provider<void>((ref) {
  final userId = ref.watch(
    authControllerProvider.select((state) => state.valueOrNull?.id),
  );
  if (userId == null) return;
  final allowed = ref.watch(
    legalConsentProvider(userId).select((consent) => consent.grantsAccess),
  );
  if (!allowed) return;

  final repo = ref.read(pushTokenRepositoryProvider);
  final source = ref.read(pushTokenSourceProvider);
  final gate = ref.read(pushDeviceGateProvider);

  // Deixa de valer ao sair, trocar de conta ou perder o aceite.
  var active = true;
  Future<void> save(String token) async {
    if (active) await gate.write(() => repo.upsertToken(token));
  }

  Future<void> register() => source.current().then((token) async {
        if (token != null) await save(token);
      });


  // Escuta renovações de token.
  final renewals = source.renewals.listen(save);
  // Uma invalidação que terminou tarde matou o token já registrado.
  final invalidated = gate.invalidatedLate.listen((_) => register());
  ref.onDispose(() {
    active = false;
    renewals.cancel();
    invalidated.cancel();
  });

  // Registra o token atual.
  register();
});
