import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/error_mapper.dart';
import '../../../core/legal/legal_documents.dart';
import '../../../core/supabase/supabase_bootstrap.dart';

/// Aceite dos Termos e da Política pelo próprio titular. O servidor grava quem
/// aceitou, a hora e a origem; o app só informa as versões vigentes.
class LegalConsentRepository {
  LegalConsentRepository({SupabaseClient? client})
      : _client = client ?? SupabaseBootstrap.client;

  final SupabaseClient _client;

  /// Sem resposta neste prazo vale como erro (o app continua fechado).
  static const timeout = Duration(seconds: 20);

  static const Map<String, String> _versions = {
    'p_terms_version': LegalDocuments.termsVersion,
    'p_privacy_version': LegalDocuments.privacyVersion,
  };

  /// Só um `true` do servidor conta como aceito.
  Future<bool> hasAcceptedCurrent() async {
    try {
      final response = await _client
          .rpc('has_accepted_legal_documents', params: _versions)
          .timeout(timeout);
      return response == true;
    } catch (error) {
      throw mapToAppException(error);
    }
  }

  Future<void> acceptCurrent() async {
    try {
      await _client
          .rpc('accept_current_legal_documents', params: _versions)
          .timeout(timeout);
    } catch (error) {
      throw mapToAppException(error);
    }
  }
}
