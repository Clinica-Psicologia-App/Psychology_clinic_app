import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

/// Quem está logado neste aparelho: só o id. O push em segundo plano roda em
/// outro isolate, sem o app aberto; é daqui que ele sabe para quem mostrar.
///
/// Usa [SharedPreferencesAsync] porque não guarda cópia em memória: cada
/// leitura vê o que o app gravou por último.
///
/// Falha fechada: se não der para apagar, grava vazio (ninguém); se nem isso,
/// anota em **outro armazenamento** que o marcador não vale, até a próxima
/// abertura do app gravar de novo quem está logado.
///
/// Enquanto a troca é feita, uma sentinela nesse outro armazenamento já faz o
/// marcador não valer: o outro isolate não lê quem está saindo.
class PushRecipientMarker {
  const PushRecipientMarker();

  static const key = 'push_recipient_profile_id';

  /// Pendência: o marcador gravado não vale. Só um sim/não.
  static const untrustedKey = 'push_recipient_marker_untrusted';

  /// Sentinela: há uma troca em andamento (ou que não terminou). Só um sim/não.
  static const switchingKey = 'push_recipient_marker_switching';

  /// Gravar e apagar acontecem um de cada vez, na ordem em que foram pedidos.
  static Future<void>? _queue;

  /// Vale neste isolate mesmo se nem a pendência puder ser gravada.
  static bool _untrusted = false;

  /// A sentinela, neste isolate.
  static bool _switching = false;

  /// A troca pedida por último: só ela tira a sentinela.
  static Object? _latest;

  /// Como um processo recém-aberto, que só tem o que está no disco.
  @visibleForTesting
  static void forgetMemory() {
    _queue = null;
    _untrusted = false;
    _switching = false;
  }

  /// Grava quem entrou; com nulo, apaga. Devolve verdadeiro se antes disso o
  /// aparelho podia ser de outra conta (ou não deu para saber).
  Future<bool> set(String? userId) {
    // Antes de qualquer espera.
    _switching = true;
    final turn = _latest = Object();
    final previous = _queue;
    final result = () async {
      if (previous != null) await previous;
      await _markSwitching();
      try {
        final other = await _heldByOther(userId);
        await _setUntrusted(!await _write(userId));
        return other;
      } finally {
        await _endSwitching(turn);
      }
    }();
    late final Future<void> next;
    next = result.then<void>((_) {}).whenComplete(() {
      if (identical(_queue, next)) _queue = null;
    });
    _queue = next;
    return result;
  }

  /// Nulo se não há ninguém logado, se não deu para ler ou se o marcador não
  /// vale.
  Future<String?> read() async {
    try {
      await _queue;
      if (await _isUntrusted()) return null;
      final id = await SharedPreferencesAsync().getString(key);
      // Uma troca pode ter começado durante a leitura.
      if (await _isUntrusted()) return null;
      return id == null || id.isEmpty ? null : id;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _heldByOther(String? userId) async {
    try {
      // Sem a sentinela: é a desta própria troca.
      if (await _isUntrusted(countSwitching: false)) return true;
      final held = await SharedPreferencesAsync().getString(key);
      return held != null && held.isNotEmpty && held != userId;
    } catch (_) {
      return true;
    }
  }

  /// Verdadeiro se o que ficou gravado é seguro: quem entrou, ou ninguém.
  Future<bool> _write(String? userId) async {
    if (userId != null && await _try((p) => p.setString(key, userId))) {
      return true;
    }
    return await _try((p) => p.remove(key)) ||
        await _try((p) => p.setString(key, ''));
  }

  Future<bool> _try(
    Future<void> Function(SharedPreferencesAsync prefs) operation,
  ) async {
    try {
      await operation(SharedPreferencesAsync());
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _isUntrusted({bool countSwitching = true}) async {
    if (_untrusted || (countSwitching && _switching)) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      // O outro isolate pode ter gravado depois da última leitura.
      await prefs.reload();
      return (prefs.getBool(untrustedKey) ?? false) ||
          (countSwitching && (prefs.getBool(switchingKey) ?? false));
    } catch (_) {
      return true;
    }
  }

  Future<void> _markSwitching() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(switchingKey, true);
    } catch (_) {
      // Sem disco: segue, com a memória deste isolate já marcada.
    }
  }

  /// Se há outra troca na fila, a sentinela fica para ela. Se não der para
  /// tirar, o push fica fechado até a próxima gravação.
  Future<void> _endSwitching(Object turn) async {
    if (!identical(_latest, turn)) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.remove(switchingKey)) return;
    } catch (_) {
      return;
    }
    if (identical(_latest, turn)) _switching = false;
  }

  Future<void> _setUntrusted(bool value) async {
    _untrusted = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (value) {
        await prefs.setBool(untrustedKey, true);
      } else if (prefs.containsKey(untrustedKey)) {
        await prefs.remove(untrustedKey);
      }
    } catch (_) {
      // Sem nenhum dos dois discos: resta a memória deste isolate.
    }
  }
}
