// Cores e tema (claro e escuro) da linha do tempo horizontal, iguais para a
// psicóloga e para a paciente. A escolha é a mesma do Mapa mental.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_animations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/mental_map_theme_preference.dart';

/// Variáveis de cor do protótipo aprovado
/// (`docs/ux/prototipos/linha_horizontal/index.html`).
@immutable
class TimelinePalette extends ThemeExtension<TimelinePalette> {
  const TimelinePalette({
    required this.dark,
    required this.page,
    required this.panel,
    required this.card,
    required this.sheet,
    required this.field,
    required this.ink,
    required this.ink2,
    required this.accent,
    required this.onAccent,
    required this.border,
    required this.fieldBorder,
    required this.strongBorder,
    required this.neutral,
    required this.veil,
  });

  final bool dark;
  final Color page;
  final Color panel;
  final Color card;
  final Color sheet;
  final Color field;
  final Color ink;
  final Color ink2;
  final Color accent;
  final Color onAccent;
  final Color border;
  final Color fieldBorder;
  final Color strongBorder;
  final Color neutral;
  final Color veil;

  static const light = TimelinePalette(
    dark: false,
    page: Color(0xFFEEF4FD),
    panel: Color(0xFFDCE9F8),
    card: Color(0xFFFFFFFF),
    sheet: Color(0xFFFFFFFF),
    field: Color(0xFFEEF4FA),
    ink: Color(0xFF0D1B3D),
    ink2: Color(0xFF44506A),
    accent: Color(0xFF00699E),
    onAccent: Color(0xFFFFFFFF),
    border: Color(0xFFB9CCE6),
    fieldBorder: Color(0xFF7088AD),
    strongBorder: Color(0xFF00699E),
    neutral: Color(0xFF0D1B3D),
    veil: Color(0x800D1B3D),
  );

  static const night = TimelinePalette(
    dark: true,
    page: Color(0xFF141B2B),
    panel: Color(0xFF1E2738),
    card: Color(0xFF2A3449),
    sheet: Color(0xFF2A3449),
    field: Color(0xFF1A2130),
    ink: Color(0xFFF2F5FB),
    ink2: Color(0xFFC3CEE2),
    accent: Color(0xFF6CCBF5),
    onAccent: Color(0xFF0D1B3D),
    border: Color(0xFF4A5B7C),
    fieldBorder: Color(0xFF8296BC),
    strongBorder: Color(0xFF6CCBF5),
    neutral: Color(0xFFF2F5FB),
    veil: Color(0x6B000000),
  );

  static TimelinePalette of(BuildContext context) =>
      Theme.of(context).extension<TimelinePalette>() ??
      (Theme.of(context).brightness == Brightness.dark ? night : light);

  @override
  TimelinePalette copyWith() => this;

  @override
  TimelinePalette lerp(TimelinePalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return TimelinePalette(
      dark: t < .5 ? dark : other.dark,
      page: mix(page, other.page),
      panel: mix(panel, other.panel),
      card: mix(card, other.card),
      sheet: mix(sheet, other.sheet),
      field: mix(field, other.field),
      ink: mix(ink, other.ink),
      ink2: mix(ink2, other.ink2),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      border: mix(border, other.border),
      fieldBorder: mix(fieldBorder, other.fieldBorder),
      strongBorder: mix(strongBorder, other.strongBorder),
      neutral: mix(neutral, other.neutral),
      veil: mix(veil, other.veil),
    );
  }
}

/// Tema de tudo o que fica na linha do tempo e nas folhas dela.
ThemeData timelineTheme(TimelinePalette p) {
  final base = p.dark ? AppTheme.dark : AppTheme.light;
  final scheme = base.colorScheme.copyWith(
    brightness: p.dark ? Brightness.dark : Brightness.light,
    primary: p.accent,
    onPrimary: p.onAccent,
    primaryContainer: p.panel,
    onPrimaryContainer: p.ink,
    secondary: p.accent,
    onSecondary: p.onAccent,
    surface: p.sheet,
    onSurface: p.ink,
    onSurfaceVariant: p.ink2,
    surfaceContainerLowest: p.card,
    surfaceContainerLow: p.page,
    surfaceContainer: p.card,
    surfaceContainerHigh: p.card,
    surfaceContainerHighest: p.field,
    outline: p.fieldBorder,
    outlineVariant: p.border,
    error: p.dark ? const Color(0xFFFCA5A5) : const Color(0xFFB42318),
    onError: p.dark ? const Color(0xFF0D1B3D) : Colors.white,
  );
  OutlineInputBorder edge(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
  const buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(14)),
  );
  return base.copyWith(
    brightness: scheme.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.page,
    canvasColor: p.sheet,
    textTheme: base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink),
    iconTheme: base.iconTheme.copyWith(color: p.ink),
    listTileTheme: ListTileThemeData(textColor: p.ink, iconColor: p.ink),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.field,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      labelStyle: TextStyle(color: p.ink2),
      floatingLabelStyle:
          TextStyle(color: p.accent, fontWeight: FontWeight.w700),
      hintStyle: TextStyle(color: p.ink2),
      helperStyle: TextStyle(color: p.ink2),
      hintMaxLines: 3,
      helperMaxLines: 3,
      border: edge(p.fieldBorder),
      enabledBorder: edge(p.fieldBorder),
      focusedBorder: edge(p.accent, 2),
      errorBorder: edge(scheme.error),
      focusedErrorBorder: edge(scheme.error, 2),
      errorStyle: TextStyle(color: scheme.error),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        disabledBackgroundColor: p.field,
        disabledForegroundColor: p.ink2,
        minimumSize: const Size(48, 52),
        shape: buttonShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.accent,
        side: BorderSide(color: p.accent, width: 2),
        minimumSize: const Size(48, 52),
        shape: buttonShape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.accent,
        minimumSize: const Size(48, 48),
      ),
    ),
    dialogTheme: base.dialogTheme.copyWith(
      backgroundColor: p.sheet,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(color: p.ink),
      contentTextStyle: base.textTheme.bodyMedium?.copyWith(color: p.ink),
    ),
    extensions: [p],
  );
}

/// Aplica claro ou escuro: a escolha da conta; sem escolha, segue o app.
class TimelineLook extends ConsumerWidget {
  const TimelineLook({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final choice = ref.watch(visualThemeProvider);
    final app = Theme.of(context);
    final dark = choice != null
        ? choice == Brightness.dark
        : app.brightness == Brightness.dark;
    final palette = dark ? TimelinePalette.night : TimelinePalette.light;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark
          ? SystemUiOverlayStyle.light
              .copyWith(systemNavigationBarColor: palette.page)
          : SystemUiOverlayStyle.light.copyWith(
              systemNavigationBarColor: palette.page,
              systemNavigationBarIconBrightness: Brightness.dark,
            ),
      child: AnimatedTheme(
        data: timelineTheme(palette),
        duration: AppAnimations.resolve(context, AppAnimations.standard),
        curve: AppAnimations.standardCurve,
        child: child,
      ),
    );
  }
}

/// Botão quadrado de 48 px (sol/lua, ‹ e ›).
class TimelineSquareButton extends StatelessWidget {
  const TimelineSquareButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    return Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: Tooltip(
        message: label,
        child: Material(
          color: p.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: p.border),
          ),
          child: InkWell(
            onTap: onPressed,
            customBorder: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: SizedBox(
              width: 48,
              height: 48,
              child: Icon(icon, size: 20, color: p.ink),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sol/lua: alterna e guarda a escolha da conta.
class TimelineThemeButton extends ConsumerWidget {
  const TimelineThemeButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = TimelinePalette.of(context).dark;
    return TimelineSquareButton(
      icon: dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
      label: 'Alternar tema claro e escuro',
      onPressed: () => ref
          .read(visualThemeProvider.notifier)
          .choose(dark ? Brightness.light : Brightness.dark),
    );
  }
}
