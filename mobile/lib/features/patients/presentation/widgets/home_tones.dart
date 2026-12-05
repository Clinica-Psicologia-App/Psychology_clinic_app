import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_shadows.dart';

/// Fundo claro e texto de um acento, com contraste AA nos dois temas (Início
/// da psicóloga no celular).
({Color bg, Color fg}) homeTone(BuildContext context, Color accent) {
  final (container, onContainer) = switch (accent) {
    AppColors.error => (AppColors.errorContainer, AppColors.onErrorContainer),
    AppColors.warning => (
        AppColors.warningContainer,
        AppColors.onWarningContainer
      ),
    AppColors.info => (AppColors.infoContainer, AppColors.onInfoContainer),
    AppColors.success => (
        AppColors.successContainer,
        AppColors.onSuccessContainer
      ),
    _ => (AppColors.surfaceTintTurquoise, const Color(0xFF00605B)),
  };
  final theme = Theme.of(context);
  if (theme.brightness == Brightness.light) {
    return (bg: container, fg: onContainer);
  }
  return (
    bg: Color.alphaBlend(
        accent.withValues(alpha: 0.22), theme.colorScheme.surface),
    fg: container,
  );
}

/// A peça "clay" do início: sombra no claro; no escuro, também um fio de borda.
BoxDecoration homeCardDecoration(
  BuildContext context, {
  double radius = 20,
  Gradient? gradient,
  BoxBorder? border,
}) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  return BoxDecoration(
    color: gradient == null ? theme.colorScheme.surface : null,
    gradient: gradient,
    borderRadius: BorderRadius.circular(radius),
    border:
        border ?? (dark ? Border.all(color: theme.colorScheme.outline) : null),
    boxShadow: AppShadows.clay(context),
  );
}
