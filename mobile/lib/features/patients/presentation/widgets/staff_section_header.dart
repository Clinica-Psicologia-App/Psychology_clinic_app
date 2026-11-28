import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../profile/domain/profile_role.dart';

/// Um número mostrado no cabeçalho.
class StaffSectionStat {
  const StaffSectionStat({required this.value, required this.label});

  final String value;
  final String label;
}

/// Public glass action button for use in [StaffSectionHeader.actions].
///
/// Mirrors the private `_GlassButton` used inside [_PatientsHeader].
class GlassActionButton extends StatelessWidget {
  const GlassActionButton({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    this.filled = false,
  });

  final VoidCallback onPressed;
  final IconData icon;
  final String label;

  /// When true uses the teal fill colour; otherwise a translucent glass look.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return _GlassButton(
      onPressed: onPressed,
      icon: icon,
      label: label,
      filled: filled,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Main widget
// ─────────────────────────────────────────────────────────────────────────────

/// Cabeçalho das telas de seção da equipe (e do perfil).
///
/// No celular é o [AppHeader] de nível seção; para encolher com a rolagem, use-o
/// dentro de `SliverAppHeader`. Em telas largas é a barra compacta.
class StaffSectionHeader extends StatelessWidget implements AppHeaderSource {
  const StaffSectionHeader({
    super.key,
    required this.role,
    required this.navTitle,
    required this.eyebrow,
    this.highlight,
    this.headline,
    this.onBack,
    this.onRefresh,
    this.stats,
    this.actions,
  });

  /// Papel de quem está logado: define a cor do cabeçalho.
  final ProfileRole role;

  final String navTitle;

  /// Rótulo em maiúsculas da barra compacta (telas largas).
  final String eyebrow;

  /// Começo da frase do cabeçalho aberto, em destaque (celular).
  final String? highlight;

  /// Resto da frase.
  final String? headline;

  /// Substitui o "voltar" padrão.
  final VoidCallback? onBack;

  /// "Atualizar" (no menu, no celular).
  final VoidCallback? onRefresh;

  final List<StaffSectionStat>? stats;

  /// Botões de ação; use [GlassActionButton].
  final List<GlassActionButton>? actions;

  AppHeader _compose() {
    final chips = [
      for (final stat in stats ?? const <StaffSectionStat>[])
        AppHeaderChip(stat.label, value: stat.value),
    ];
    return AppHeader(
      level: AppHeaderLevel.section,
      role: role,
      title: navTitle,
      onBack: onBack,
      actions: [
        for (final action in actions ?? const <GlassActionButton>[])
          AppHeaderAction(
            label: action.label,
            icon: action.icon,
            onPressed: action.onPressed,
          ),
        if (onRefresh != null)
          AppHeaderAction(
            label: 'Atualizar',
            icon: Icons.refresh_rounded,
            onPressed: onRefresh,
            inMenu: true,
          ),
      ],
      content: highlight == null && headline == null && chips.isEmpty
          ? null
          : AppHeaderSummary(
              highlight: highlight,
              text: headline,
              chips: chips,
            ),
    );
  }

  @override
  AppHeader resolve(BuildContext context, WidgetRef ref) => _compose();

  @override
  Widget build(BuildContext context) =>
      AppBreakpoints.isWide(context) ? _buildCompact(context) : _compose();

  Widget _buildCompact(BuildContext context) {
    final theme = Theme.of(context);

    const gradient = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        Color(0xFF1B2D5B),
        Color(0xFF1E4D8C),
        Color(0xFF0D7A75),
      ],
      stops: [0.0, 0.55, 1.0],
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        gradient: gradient,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E4D8C).withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AppBackButton(role: role, onPressed: onBack, glass: false),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  eyebrow,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.55),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  navTitle,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF00D4C9),
                    height: 1,
                  ),
                ),
              ],
            ),
          ),
          if (actions != null && actions!.isNotEmpty) ...[
            const SizedBox(width: AppSpacing.md),
            for (final w in actions!) ...[
              w,
              const SizedBox(width: AppSpacing.xs),
            ],
          ],
          if (onRefresh != null)
            IconButton(
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              tooltip: 'Atualizar',
            ),
        ],
      ),
    );
  }

}

class _GlassButton extends StatelessWidget {
  const _GlassButton({
    required this.onPressed,
    required this.icon,
    required this.label,
    this.filled = false,
  });

  final VoidCallback onPressed;
  final IconData icon;
  final String label;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled
          ? AppColors.turquoise
          : Colors.white.withValues(alpha: 0.12),
      borderRadius: AppRadius.smAll,
      child: InkWell(
        onTap: onPressed,
        borderRadius: AppRadius.smAll,
        child: Container(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.sm,
            horizontal: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            borderRadius: AppRadius.smAll,
            border: filled
                ? null
                : Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
