import 'package:flutter/material.dart';

import '../../../features/profile/domain/profile_role.dart';
import 'app_back_button.dart';

/// Nível formulário do cabeçalho: barra clara, fixa, com o voltar único e sem
/// fio nem sombra embaixo.
class AppFormBar extends StatelessWidget implements PreferredSizeWidget {
  const AppFormBar({
    super.key,
    required this.title,
    this.subtitle,
    this.role,
    this.actions = const [],
    this.onBack,
    this.backKey,
    this.showBack = true,
  });

  static const double height = 56;

  final String title;
  final String? subtitle;

  /// Destino do voltar sem histórico; nulo = o app decide pela entrada.
  final ProfileRole? role;
  final List<Widget> actions;
  final VoidCallback? onBack;
  final Key? backKey;

  /// Falso só onde o app não deixa sair (ex.: troca de senha obrigatória).
  final bool showBack;

  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurface;
    final base = theme.textTheme.bodyMedium ?? const TextStyle();
    final second = subtitle;
    // A barra não cresce: o texto dela para em 1,3.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: AppBar(
        automaticallyImplyLeading: false,
        toolbarHeight: height,
        leadingWidth: 52,
        leading: showBack
            ? Align(
                alignment: Alignment.centerRight,
                child: AppBackButton(
                  key: backKey,
                  role: role,
                  onPressed: onBack,
                  color: color,
                  glass: false,
                ),
              )
            : null,
        titleSpacing: showBack ? 4 : 16,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: base.copyWith(
                color: color,
                fontSize: 18,
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
                height: 1.25,
              ),
            ),
            if (second != null)
              Text(
                second,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: base.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 12,
                  height: 1.25,
                ),
              ),
          ],
        ),
        actions: [...actions, const SizedBox(width: 4)],
        backgroundColor: theme.colorScheme.surface,
        foregroundColor: color,
      ),
    );
  }
}
