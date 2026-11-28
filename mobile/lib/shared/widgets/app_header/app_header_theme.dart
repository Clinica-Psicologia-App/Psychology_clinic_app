import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../features/profile/domain/profile_role.dart';

/// As duas cores de um ambiente do cabeçalho.
@immutable
class AppHeaderAmbient {
  const AppHeaderAmbient({required this.primary, required this.secondary});

  /// Cor cheia do painel.
  final Color primary;

  /// Cor da forma orgânica de destaque.
  final Color secondary;

  /// Gradiente do painel, escurecido com marinho para o texto branco.
  Color get start => Color.lerp(AppColors.navy, primary, 0.56)!;
  Color get end => Color.lerp(AppColors.navy, primary, 0.92)!;

  static AppHeaderAmbient lerp(
    AppHeaderAmbient a,
    AppHeaderAmbient b,
    double t,
  ) =>
      AppHeaderAmbient(
        primary: Color.lerp(a.primary, b.primary, t)!,
        secondary: Color.lerp(a.secondary, b.secondary, t)!,
      );
}

/// A cor do cabeçalho vem do papel de quem está logado: terapeuta em azul
/// (o admin, por ora, também) e paciente em lilás. Nunca por gênero nem módulo.
@immutable
class AppHeaderTheme extends ThemeExtension<AppHeaderTheme> {
  const AppHeaderTheme({required this.professional, required this.patient});

  final AppHeaderAmbient professional;
  final AppHeaderAmbient patient;

  static const standard = AppHeaderTheme(
    professional: AppHeaderAmbient(
      primary: AppColors.blue,
      secondary: AppColors.turquoise,
    ),
    patient: AppHeaderAmbient(
      primary: AppColors.purple,
      secondary: AppColors.blue,
    ),
  );

  static AppHeaderAmbient of(BuildContext context, ProfileRole role) {
    final theme = Theme.of(context).extension<AppHeaderTheme>() ?? standard;
    return role == ProfileRole.patient ? theme.patient : theme.professional;
  }

  @override
  AppHeaderTheme copyWith({
    AppHeaderAmbient? professional,
    AppHeaderAmbient? patient,
  }) =>
      AppHeaderTheme(
        professional: professional ?? this.professional,
        patient: patient ?? this.patient,
      );

  @override
  AppHeaderTheme lerp(AppHeaderTheme? other, double t) => other == null
      ? this
      : AppHeaderTheme(
          professional:
              AppHeaderAmbient.lerp(professional, other.professional, t),
          patient: AppHeaderAmbient.lerp(patient, other.patient, t),
        );
}
