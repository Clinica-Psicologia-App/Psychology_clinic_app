import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase/supabase_bootstrap.dart';

class PushTokenRepository {
  PushTokenRepository({SupabaseClient? client}) : _override = client;

  /// Formato de push que este app entende: 2 = só dados no Android, e o app
  /// decide mostrar. O servidor manda o formato antigo a quem não informa.
  static const pushFormat = 2;

  final SupabaseClient? _override;

  SupabaseClient get _client => _override ?? SupabaseBootstrap.client;

  /// Registro de push é melhor esforço: duas gravações simultâneas do mesmo
  /// token podem colidir no índice único (23505). Tenta mais uma vez e, se não
  /// der, desiste em silêncio.
  Future<void> upsertToken(String token) async {
    final owner = _client.auth.currentUser?.id;
    try {
      await _upsert(token);
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow;
      // Só repete para a mesma conta.
      if (_client.auth.currentUser?.id != owner) return;
      try {
        await _upsert(token);
      } catch (_) {
        // O próximo login registra.
      }
    }
  }

  Future<void> _upsert(String token) async {
    final platform = Platform.isIOS
        ? 'ios'
        : Platform.isAndroid
            ? 'android'
            : 'web';

    await _client.from('device_tokens').upsert(
      {
        'profile_id': _client.auth.currentUser?.id,
        'token': token,
        'platform': platform,
        'push_format': pushFormat,
      },
      onConflict: 'profile_id,token',
    );
  }

  Future<void> deleteToken(String token) async {
    await _client
        .from('device_tokens')
        .delete()
        .eq('token', token)
        .eq('profile_id', _client.auth.currentUser?.id ?? '');
  }
}
