// Cores e campos em caixa do "Novo paciente" (cartões guiados).
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Cores próprias do cadastro nos dois temas.
class CreatePatientColors {
  const CreatePatientColors._({
    required this.border,
    required this.fill,
    required this.placeholder,
    required this.link,
    required this.errorText,
    required this.successText,
    required this.tileBlue,
    required this.tileGray,
    required this.okBadge,
    required this.okBadgeText,
    required this.action,
    required this.onAction,
  });

  final Color border;
  final Color fill;
  final Color placeholder;
  final Color link;
  final Color errorText;
  final Color successText;
  final Color tileBlue;
  final Color tileGray;
  final Color okBadge;
  final Color okBadgeText;

  /// Fundo e texto do botão "Cadastrar paciente".
  final Color action;
  final Color onAction;

  static CreatePatientColors of(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (scheme.brightness == Brightness.light) {
      return const CreatePatientColors._(
        border: Color(0xFF7F8CA5),
        fill: AppColors.surfaceTint,
        placeholder: Color(0xFF5E6A80),
        link: Color(0xFF2757B8),
        errorText: AppColors.onErrorContainer,
        successText: AppColors.onSuccessContainer,
        tileBlue: AppColors.surfaceTintBlue,
        tileGray: AppColors.surfaceMuted,
        okBadge: Color(0xFFEAF3DE),
        okBadgeText: Color(0xFF3B6D11),
        action: AppColors.navy,
        onAction: Colors.white,
      );
    }
    Color tint(Color accent) =>
        Color.alphaBlend(accent.withValues(alpha: 0.22), scheme.surface);
    return CreatePatientColors._(
      border: const Color(0xFF7C8CA8),
      fill: scheme.surfaceContainerLow,
      placeholder: const Color(0xFF9AA8C2),
      link: const Color(0xFF8DB4FA),
      errorText: AppColors.errorContainer,
      successText: AppColors.successContainer,
      tileBlue: tint(AppColors.blue),
      tileGray: scheme.surfaceContainerHighest,
      okBadge: tint(AppColors.success),
      okBadgeText: AppColors.successContainer,
      action: scheme.onSurface,
      onAction: AppColors.navy,
    );
  }
}

/// Caixa arredondada com o rótulo dentro (por isso não é "outline" para o
/// InputDecorator) e um halo no foco.
class _FieldBorder extends OutlineInputBorder {
  const _FieldBorder({
    super.borderSide,
    super.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.halo,
  });

  final Color? halo;

  @override
  bool get isOutline => false;

  @override
  _FieldBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) =>
      _FieldBorder(
        borderSide: borderSide ?? this.borderSide,
        borderRadius: borderRadius ?? this.borderRadius,
        halo: halo,
      );

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) {
    final halo = this.halo;
    if (halo != null) {
      canvas.drawRRect(
        borderRadius.toRRect(rect).inflate(1.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = halo,
      );
    }
    super.paint(canvas, rect, textDirection: textDirection);
  }
}

/// A decoração dos campos do cadastro.
InputDecoration createPatientDecoration(
  BuildContext context, {
  required String label,
  required IconData icon,
  String? hint,
  Widget? suffix,
  Widget? helper,
}) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final colors = CreatePatientColors.of(context);
  final body = theme.textTheme.bodyLarge ?? const TextStyle();
  _FieldBorder box(Color color, {bool focused = false}) => _FieldBorder(
        borderSide: BorderSide(color: color, width: 1.5),
        halo: focused ? color.withValues(alpha: 0.24) : null,
      );
  // O rótulo flutuante é desenhado a 75%: 16 aparece como 12.
  final labelStyle = body.copyWith(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    color: scheme.onSurfaceVariant,
  );

  return InputDecoration(
    labelText: label,
    hintText: hint,
    helper: helper,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    labelStyle: labelStyle,
    floatingLabelStyle: labelStyle,
    hintStyle: body.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w400,
      color: colors.placeholder,
    ),
    filled: true,
    fillColor: WidgetStateColor.resolveWith(
      (states) =>
          states.contains(WidgetState.focused) ? scheme.surface : colors.fill,
    ),
    hoverColor: Colors.transparent,
    prefixIcon: Icon(icon, size: 22, color: scheme.onSurfaceVariant),
    prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    suffixIcon: suffix,
    // O olho não fica vermelho no erro: a borda e a frase já dizem.
    suffixIconColor: scheme.onSurfaceVariant,
    contentPadding: const EdgeInsetsDirectional.fromSTEB(0, 10, 12, 10),
    border: box(colors.border),
    enabledBorder: box(colors.border),
    disabledBorder: box(colors.border),
    focusedBorder: box(AppColors.blue, focused: true),
    errorBorder: box(AppColors.error),
    focusedErrorBorder: box(AppColors.error, focused: true),
    errorStyle: theme.textTheme.bodySmall?.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: colors.errorText,
    ),
    errorMaxLines: 3,
  );
}
