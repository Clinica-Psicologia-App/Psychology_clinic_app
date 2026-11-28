import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../features/profile/domain/user_profile.dart';
import '../../features/profile/presentation/widgets/user_avatar.dart';

/// Barra de topo das home em telas largas: gradiente da cor da área, avatar,
/// saudação e rótulo da área. No celular as home usam o `AppHeader`.
///
/// O [accent] dá a identidade de cada área.
class AppCanopyHeader extends StatelessWidget {
  const AppCanopyHeader({
    super.key,
    required this.profile,
    required this.accent,
    required this.name,
    required this.contextLine,
    required this.areaLabel,
    this.onAreaLabelTap,
    this.onProfileTap,
    this.footer,
    this.trailingAction,
  });

  final UserProfile profile;
  final Color accent;
  final String name;
  final String contextLine;

  /// Rótulo curto da área ("Profissional", "Meu espaço", "Plataforma"),
  /// exibido como pílula discreta ao lado da marca.
  final String areaLabel;

  /// Quando fornecido, a pílula [areaLabel] se torna clicável.
  final VoidCallback? onAreaLabelTap;
  final VoidCallback? onProfileTap;
  final Widget? trailingAction;

  /// Cartão opcional que "flutua" sobre a base do gradiente (ex.: o resumo da
  /// carteira do psicólogo). Fica meio dentro do canopy, meio no conteúdo —
  /// criando a profundidade em camadas do visual premium.
  final Widget? footer;

  static String _greetingForHour(int hour) {
    if (hour < 12) return 'Bom dia';
    if (hour < 18) return 'Boa tarde';
    return 'Boa noite';
  }

  static String _timeAsset(int hour) {
    if (hour < 12) return 'assets/greeting/sunrise.svg';
    if (hour < 18) return 'assets/greeting/sun.svg';
    return 'assets/greeting/moon.svg';
  }

  /// Variante compacta horizontal para telas largas (web/desktop).
  /// No celular o cabeçalho é o `AppHeader`.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hour = DateTime.now().hour;
    final greeting = _greetingForHour(hour);

    final gradient = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        Color.lerp(accent, Colors.white, 0.10)!,
        accent,
        Color.lerp(accent, AppColors.navy, 0.42)!,
      ],
      stops: const [0.0, 0.55, 1.0],
    );

    final bar = Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        gradient: gradient,
        boxShadow: [
          BoxShadow(
            color: Color.lerp(accent, AppColors.navy, 0.3)!
                .withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _AvatarBadge(profile: profile, onTap: onProfileTap),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    SvgPicture.asset(
                      _timeAsset(hour),
                      width: 14,
                      height: 14,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${greeting.toUpperCase()} · $name',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  contextLine,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.88),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          _AreaLabelPill(
            label: areaLabel,
            onTap: onAreaLabelTap,
          ),
          if (trailingAction != null) ...[
            const SizedBox(width: AppSpacing.xs),
            trailingAction!,
          ],
        ],
      ),
    );

    if (footer == null) return bar;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        bar,
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            0,
          ),
          child: footer,
        ),
      ],
    );
  }
}

/// Pílula do rótulo de área — torna-se clicável quando [onTap] é fornecido,
/// exibindo uma seta discreta para sinalizar a interação.
class _AreaLabelPill extends StatelessWidget {
  const _AreaLabelPill({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: Colors.white.withValues(alpha: 0.95),
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 14,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return pill;
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        customBorder: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        onTap: onTap,
        child: pill,
      ),
    );
  }
}

class _AvatarBadge extends StatelessWidget {
  const _AvatarBadge({required this.profile, this.onTap});

  final UserProfile profile;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final badge = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.28),
        shape: BoxShape.circle,
      ),
      child: UserAvatar(profile: profile, size: 60),
    );

    if (onTap == null) return badge;
    return Semantics(
      button: true,
      label: 'Meu perfil',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: badge,
      ),
    );
  }
}
