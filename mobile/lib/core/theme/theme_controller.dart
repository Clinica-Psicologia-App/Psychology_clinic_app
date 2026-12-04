import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kThemeModeKey = 'app_theme_mode';

/// Tema já em uso, passado de uma conta para a seguinte para não piscar.
final themeSeedProvider = Provider<ThemeMode?>((_) => null);

class ThemeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final seed = ref.read(themeSeedProvider);
    if (seed != null) return seed;
    _load();
    // Padrão do app: Claro. O usuário pode trocar em Perfil → Aparência
    // (Sistema/Claro/Escuro) e a escolha é persistida.
    return ThemeMode.light;
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_kThemeModeKey);
    final mode = _fromString(stored);
    if (mode != state) state = mode;
  }

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kThemeModeKey, _toString(mode));
  }

  static ThemeMode _fromString(String? v) => switch (v) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        // Sem preferência salva (1ª vez / valor desconhecido) → Claro.
        _ => ThemeMode.light,
      };

  static String _toString(ThemeMode m) => switch (m) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };
}

final themeModeProvider = NotifierProvider<ThemeController, ThemeMode>(
  ThemeController.new,
);
