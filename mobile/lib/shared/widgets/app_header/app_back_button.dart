import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/route_access.dart';
import '../../../features/profile/domain/profile_role.dart';

/// O único "voltar" do app: seta, alvo de 48 px, rótulo "Voltar".
///
/// Volta uma tela quando há histórico (respeitando o `PopScope` da tela); sem
/// histórico, vai ao início do papel. Sem papel conhecido, vai à entrada do
/// app, que encaminha para o início de quem está logado (ou para o login).
class AppBackButton extends StatelessWidget {
  const AppBackButton({
    super.key,
    this.role,
    this.onPressed,
    this.color = Colors.white,
    this.glass = true,
  });

  final ProfileRole? role;

  /// Substitui o voltar padrão (ex.: tela que salva antes de sair).
  final VoidCallback? onPressed;
  final Color color;

  /// Círculo de vidro atrás da seta (sobre o painel colorido).
  final bool glass;

  static Future<void> goBack(BuildContext context, ProfileRole? role) async {
    final navigator = Navigator.maybeOf(context);
    final router = GoRouter.maybeOf(context);
    // `true` também quando a tela segurou a saída (PopScope).
    if (navigator != null && await navigator.maybePop()) return;
    if (router == null) return;
    if (router.canPop()) {
      router.pop();
    } else {
      router.go(role == null ? '/' : RouteAccess.homeFor(role));
    }
  }

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      Icons.arrow_back_rounded,
      size: 22,
      color: color,
      semanticLabel: 'Voltar',
    );
    return IconButton(
      tooltip: 'Voltar',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      onPressed: onPressed ?? () => goBack(context, role),
      icon: glass
          ? Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.17),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.22),
                ),
              ),
              child: icon,
            )
          : icon,
    );
  }
}
