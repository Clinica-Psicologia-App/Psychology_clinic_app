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

  // Deixa de valer ao sair, trocar de conta ou perder o aceite.
  var active = true;
  Future<void> save(String token) async {
    if (active) await repo.upsertToken(token);
  }

  // Escuta renovações de token.
  final renewals = source.renewals.listen(save);
  ref.onDispose(() {
    active = false;
    renewals.cancel();
  });

  // Registra o token atual.
  source.current().then((token) async {
    if (token != null) await save(token);
  });
});
