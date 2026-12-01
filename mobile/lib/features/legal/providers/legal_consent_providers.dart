import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/legal_consent_repository.dart';

final legalConsentRepositoryProvider = Provider<LegalConsentRepository>((ref) {
  return LegalConsentRepository();
});

/// O usuário [userId] (quem está logado) já aceitou as versões vigentes?
///
/// A chave por usuário impede herdar a resposta de outra conta. A cada nova
/// entrada o roteador consulta o servidor de novo.
final legalConsentProvider = FutureProvider.family<bool, String>((ref, userId) {
  return ref.watch(legalConsentRepositoryProvider).hasAcceptedCurrent();
});

extension LegalConsentAccess on AsyncValue<bool> {
  /// Fail-closed: carregando (mesmo com resposta antiga) ou erro não libera.
  bool get grantsAccess => !isLoading && !hasError && valueOrNull == true;
}
