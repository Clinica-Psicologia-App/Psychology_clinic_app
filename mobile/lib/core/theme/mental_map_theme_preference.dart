// Claro ou escuro das telas visuais (Mapa mental e, depois, a linha do tempo):
// escolha de cada conta, guardada só neste aparelho.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/providers/auth_providers.dart';

/// Chave por conta. Guarda só `light` ou `dark`, e não é apagada ao sair:
/// a mesma conta encontra a escolha quando voltar.
String visualThemeKey(String userId) => 'visual_theme_$userId';

/// Escolha da conta logada. `null` = ainda não escolheu (cada tela mantém o
/// padrão dela).
class VisualThemeController extends Notifier<Brightness?> {
  @visibleForTesting
  static Future<SharedPreferences> Function() prefsFactory =
      SharedPreferences.getInstance;

  String? _userId;

  @override
  Brightness? build() {
    final id = ref.watch(
      authControllerProvider.select((auth) => auth.valueOrNull?.id),
    );
    _userId = id;
    if (id != null) _load(id);
    return null;
  }

  /// O que foi escolhido na tela antes de a leitura voltar tem prioridade.
  bool _chosen(String id) => _userId != id || state != null;

  Future<void> _load(String id) async {
    try {
      final prefs = await prefsFactory();
      final stored = switch (prefs.getString(visualThemeKey(id))) {
        'light' => Brightness.light,
        'dark' => Brightness.dark,
        _ => null,
      };
      if (stored != null && !_chosen(id)) state = stored;
    } catch (_) {
      // Sem disco: vale o padrão da tela.
    }
  }

  Future<void> choose(Brightness brightness) async {
    final id = _userId;
    if (id == null) return;
    state = brightness;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        visualThemeKey(id),
        brightness == Brightness.dark ? 'dark' : 'light',
      );
    } catch (_) {
      // Sem disco: a escolha vale até fechar o app.
    }
  }
}

final visualThemeProvider =
    NotifierProvider<VisualThemeController, Brightness?>(
  VisualThemeController.new,
);
