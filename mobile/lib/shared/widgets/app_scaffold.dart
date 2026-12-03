import 'package:flutter/material.dart';

import '../../core/theme/app_breakpoints.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../features/profile/domain/profile_role.dart';
import 'app_header/app_header_scroll.dart';
import 'responsive_content.dart';

export 'app_header/app_header.dart' show AppHeaderAction;

/// Fundo com blobs circulares suaves nos cantos, inspirado no diagrama do
/// genograma. Quando [accent] é informado, o blob principal usa essa cor;
/// caso contrário, usa o teal padrão do app.
class AppBlobBackground extends StatelessWidget {
  const AppBlobBackground({super.key, required this.child, this.accent});

  final Widget child;
  final Color? accent;

  static const _defaultBlob = Color(0xFF0F9C90);
  static const _secondaryBlob = Color(0xFF1F7A8C);

  @override
  Widget build(BuildContext context) {
    final primary = accent ?? _defaultBlob;
    return Stack(
      children: [
        Positioned(
          top: -120,
          left: -100,
          child: _blob(340, primary.withValues(alpha: 0.10)),
        ),
        Positioned(
          bottom: -130,
          right: -110,
          child: _blob(370, _secondaryBlob.withValues(alpha: 0.09)),
        ),
        Positioned.fill(child: child),
      ],
    );
  }

  Widget _blob(double size, Color color) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.actions,
    this.floatingActionButton,
    this.centerBody = false,
    this.useResponsivePadding = false,
    this.accent,
  });

  final String title;
  final String? subtitle;
  final Widget body;
  final List<Widget>? actions;
  final Widget? floatingActionButton;
  final bool centerBody;
  final bool useResponsivePadding;

  /// Cor do módulo da tela: tinge de leve o fundo (e, em telas largas, a
  /// barra). No celular a barra é a [AppFormBar], sem cor por módulo.
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final accent = this.accent;
    // On wide screens (web/desktop), always apply responsive max-width so
    // content doesn't stretch awkwardly across the full viewport.
    final effectiveResponsive = useResponsivePadding || AppBreakpoints.isWide(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      appBar: AppBreakpoints.isWide(context)
          ? AppBar(
              title: subtitle == null
                  ? Text(title)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title),
                        Text(
                          subtitle!,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
              actions: actions,
              backgroundColor: _accentBarBackground(accent, context),
            )
          : AppFormBar(
              title: title,
              subtitle: subtitle,
              actions: actions ?? const [],
            ),
      body: SafeArea(
        child: AppBlobBackground(
          accent: accent,
          child: effectiveResponsive
              ? ResponsiveContent(
                  child: centerBody ? Center(child: body) : body,
                )
              : (centerBody ? Center(child: body) : body),
        ),
      ),
      floatingActionButton: floatingActionButton,
    );
  }
}

/// Shell das telas com [AppCanopyHeader]: sem AppBar Material, para o
/// gradiente do canopy subir até o topo (atrás da status bar). O [body] é o
/// scroll do chamador, cujo primeiro item é o canopy full-bleed — ele mesmo
/// reserva o inset da status bar via `MediaQuery.paddingOf(context).top`.
/// As bordas inferior/laterais continuam protegidas por [SafeArea].
class AppCanopyScaffold extends StatelessWidget {
  const AppCanopyScaffold({
    super.key,
    required this.body,
    this.floatingActionButton,
    this.safeAreaBottom = true,
    this.backgroundColor,
  });

  final Widget body;
  final Widget? floatingActionButton;

  /// `false`: o fundo vai até a borda inferior e o [body] cuida do inset de
  /// baixo (ex.: Mapa mental, de fundo escuro).
  final bool safeAreaBottom;

  /// Cor de fundo; padrão `surfaceContainerLow`.
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor:
          backgroundColor ?? Theme.of(context).colorScheme.surfaceContainerLow,
      body: SafeArea(
        top: false,
        bottom: safeAreaBottom,
        child: AppBlobBackground(child: body),
      ),
      floatingActionButton: floatingActionButton,
    );
  }
}

/// Shell com largura máxima para formulários e auth.
class AppFormScaffold extends StatelessWidget {
  const AppFormScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.accent,
  });

  final String title;
  final Widget body;
  final List<Widget>? actions;

  /// Cor do módulo, igual a [AppScaffold.accent]: dá o mesmo tratamento
  /// premium enxuto à barra dos formulários.
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final isWide = AppBreakpoints.isWide(context);

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      appBar: AppBar(
        title: Text(title),
        actions: actions,
        backgroundColor: _accentBarBackground(accent, context),
      ),
      body: SafeArea(
        child: AppBlobBackground(
          accent: accent,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isWide ? 960 : AppSpacing.formMaxWidth,
              ),
              child: body,
            ),
          ),
        ),
      ),
    );
  }
}

/// Fundo da barra com uma tinta discreta do acento do módulo (a versão leve
/// do canopy). `null` mantém o fundo neutro padrão da barra.
Color? _accentBarBackground(Color? accent, BuildContext context) => accent == null
    ? null
    : Color.alphaBlend(
        accent.withValues(alpha: 0.05),
        Theme.of(context).colorScheme.surfaceContainerLow,
      );

// ───────────────────────────────────────────────────────────────────────────
// Header full-bleed reutilizável (padrão das telas do psicólogo).
// ───────────────────────────────────────────────────────────────────────────

/// Uma métrica exibida na barra de stats do [AppSectionScaffold].
class AppSectionStat {
  const AppSectionStat({required this.value, required this.label, this.accent});

  final String value;
  final String label;
  final Color? accent;
}

/// Tela de seção (admin): no celular, o [AppHeader] de nível seção, que
/// encolhe com a rolagem; em telas largas, a barra compacta.
class AppSectionScaffold extends StatelessWidget {
  const AppSectionScaffold({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.actions = const [],
    this.stats = const [],
    this.primaryActionLabel,
    this.primaryActionIcon,
    this.onPrimaryAction,
    this.bottom,
    this.floatingActionButton,
    this.onBack,
  });

  final String title;
  final Widget body;
  final String? subtitle;

  /// No celular, as duas primeiras fora do menu viram ícones; o resto vai ao
  /// menu. Em telas largas todas viram ícones.
  final List<AppHeaderAction> actions;
  final List<AppSectionStat> stats;
  final String? primaryActionLabel;
  final IconData? primaryActionIcon;
  final VoidCallback? onPrimaryAction;

  /// Widget opcional preso abaixo do cabeçalho (ex.: uma [TabBar]). Quando
  /// presente, o cabeçalho não encolhe.
  final Widget? bottom;
  final Widget? floatingActionButton;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    if (AppBreakpoints.isWide(context)) {
      return AppCanopyScaffold(
        floatingActionButton: floatingActionButton,
        body: Column(
          children: [
            _SectionBanner(
              title: title,
              subtitle: subtitle,
              actions: actions,
              primaryActionLabel: primaryActionLabel,
              primaryActionIcon: primaryActionIcon,
              onPrimaryAction: onPrimaryAction,
              bottom: bottom,
              onBack: onBack ?? () => Navigator.of(context).maybePop(),
            ),
            Expanded(child: body),
          ],
        ),
      );
    }

    final primary = primaryActionLabel;
    final header = AppHeader(
      level: AppHeaderLevel.section,
      role: ProfileRole.platformAdmin,
      title: title,
      onBack: onBack,
      actions: [
        if (primary != null && onPrimaryAction != null)
          AppHeaderAction(
            label: primary,
            icon: primaryActionIcon ?? Icons.add,
            onPressed: onPrimaryAction,
          ),
        ...actions,
      ],
      content: subtitle == null && stats.isEmpty
          ? null
          : AppHeaderSummary(
              long: true,
              text: subtitle,
              chips: [
                for (final stat in stats)
                  AppHeaderChip(stat.label, value: stat.value),
              ],
            ),
    );

    return AppCanopyScaffold(
      floatingActionButton: floatingActionButton,
      body: bottom == null
          ? AppHeaderScroll(header: header, body: body)
          : Column(
              children: [
                header,
                bottom!,
                Expanded(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: body,
                  ),
                ),
              ],
            ),
    );
  }
}

class _SectionBanner extends StatelessWidget {
  const _SectionBanner({
    required this.title,
    required this.subtitle,
    required this.actions,
    required this.primaryActionLabel,
    required this.primaryActionIcon,
    required this.onPrimaryAction,
    required this.bottom,
    required this.onBack,
  });

  final String title;
  final String? subtitle;
  final List<AppHeaderAction> actions;
  final String? primaryActionLabel;
  final IconData? primaryActionIcon;
  final VoidCallback? onPrimaryAction;
  final Widget? bottom;
  final VoidCallback onBack;

  static const _gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1B2D5B), Color(0xFF1E4D8C), Color(0xFF0D7A75)],
    stops: [0.0, 0.55, 1.0],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.md,
      ),
      decoration: const BoxDecoration(gradient: _gradient),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
              size: 20,
            ),
            tooltip: 'Voltar',
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
              ],
            ),
          ),
          if (onPrimaryAction != null && primaryActionLabel != null) ...[
            const SizedBox(width: AppSpacing.md),
            _SectionGlassButton(
              onPressed: onPrimaryAction!,
              icon: primaryActionIcon ?? Icons.add,
              label: primaryActionLabel!,
              filled: true,
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(width: AppSpacing.xs),
            IconTheme(
              data: const IconThemeData(color: Colors.white),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final action in actions)
                    IconButton(
                      tooltip: action.label,
                      onPressed: action.onPressed,
                      icon: Icon(action.icon),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
          if (bottom != null) bottom!,
        ],
      ),
    );
  }
}

class _SectionGlassButton extends StatelessWidget {
  const _SectionGlassButton({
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
            horizontal: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            borderRadius: AppRadius.smAll,
            border: filled
                ? null
                : Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: Colors.white),
              const SizedBox(width: 7),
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
