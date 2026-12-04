import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Persistência local (no dispositivo) do último e-mail usado no login,
/// para pré-preencher o formulário em acessos futuros.
///
/// Segue o mesmo padrão do OnboardingStore: arquivo simples no diretório
/// de documentos do app, com falhas tratadas de forma silenciosa (a
/// conveniência nunca pode impedir o login).
class LoginPrefsStore {
  const LoginPrefsStore({this.directory = getApplicationDocumentsDirectory});

  /// Onde o arquivo fica (trocado nos testes).
  final Future<Directory> Function() directory;

  static const _fileName = '.esquemacore_last_email';

  /// Gravar e apagar acontecem um de cada vez, na ordem em que foram pedidos:
  /// um e-mail ainda sendo gravado não volta depois do apagamento. A leitura
  /// espera o que estiver na fila.
  static Future<void>? _queue;

  static Future<void> _enqueue(Future<void> Function() operation) {
    final previous = _queue;
    late final Future<void> next;
    next = () async {
      if (previous != null) await previous;
      try {
        await operation();
      } catch (_) {
        // Ignora: estado local apenas, sem impacto crítico.
      }
    }()
        .whenComplete(() {
      if (identical(_queue, next)) _queue = null;
    });
    return _queue = next;
  }

  Future<String?> lastEmail() async {
    try {
      await _queue;
      final dir = await directory();
      final file = File('${dir.path}/$_fileName');
      if (!file.existsSync()) return null;
      final email = (await file.readAsString()).trim();
      return email.isEmpty ? null : email;
    } catch (_) {
      return null;
    }
  }

  /// Quem saiu não deixa o e-mail preenchido para a próxima pessoa.
  Future<void> clear() => _enqueue(() async {
        final dir = await directory();
        final file = File('${dir.path}/$_fileName');
        if (file.existsSync()) file.deleteSync();
      });

  Future<void> saveLastEmail(String email) => _enqueue(() async {
        final dir = await directory();
        await File('${dir.path}/$_fileName').writeAsString(email.trim());
      });
}
