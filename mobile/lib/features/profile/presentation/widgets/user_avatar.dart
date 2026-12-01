import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/avatar_config.dart';
import '../../domain/avatar_type.dart';
import '../../domain/profile_role.dart';
import '../../domain/user_profile.dart';
import 'avatar_artwork.dart';

/// Avatar do usuário autenticado.
///
/// Resolve a fonte por [UserProfile.effectiveAvatarType], que já degrada para
/// iniciais quando a foto ou a configuração não estão disponíveis. Qualquer
/// falha de carregamento também cai nas iniciais — o usuário nunca vê ícone de
/// imagem quebrada.
class UserAvatar extends StatelessWidget {
  // Não pode ser `const`: os campos derivam de `profile` em tempo de execução.
  UserAvatar({
    super.key,
    required UserProfile profile,
    this.size = 44,
    this.borderRadius,
  })  : fullName = profile.fullName,
        initials = profile.initials,
        role = profile.role,
        effectiveType = profile.effectiveAvatarType,
        photoUrl = profile.photoUrl,
        avatarConfig = profile.avatarConfig;

  /// Para listas de outras pessoas (usuários da clínica, pacientes), onde o
  /// modelo não é [UserProfile]. A degradação para iniciais é a mesma:
  /// `photo` sem URL e `custom` sem configuração caem no fallback.
  UserAvatar.parts({
    super.key,
    required this.fullName,
    required this.initials,
    required this.role,
    required AvatarType avatarType,
    this.photoUrl,
    this.avatarConfig,
    this.size = 44,
    this.borderRadius,
  }) : effectiveType = switch (avatarType) {
          AvatarType.photo =>
            (photoUrl ?? '').trim().isEmpty ? AvatarType.initials : avatarType,
          AvatarType.custom =>
            avatarConfig == null ? AvatarType.initials : avatarType,
          AvatarType.initials => AvatarType.initials,
        };

  final String fullName;
  final String initials;
  final ProfileRole role;
  final AvatarType effectiveType;
  final String? photoUrl;
  final AvatarConfig? avatarConfig;
  final double size;
  // ignore: unused_element
  final BorderRadius? borderRadius;

  Color _accent(BuildContext context) {
    switch (role) {
      case ProfileRole.platformAdmin:
        return Theme.of(context).colorScheme.primary;
      case ProfileRole.psychologist:
        return AppColors.turquoise;
      case ProfileRole.patient:
        return AppColors.blue;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accent(context);
    // Fotos e personagens (custom) são sempre círculos para acompanhar o
    // AppHeaderRing e os anéis de progresso; borderRadius só se aplica a iniciais.
    final br = (effectiveType == AvatarType.photo ||
            effectiveType == AvatarType.custom)
        ? null
        : borderRadius;
    return Semantics(
      label: 'Foto de perfil de $fullName',
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: br != null
            ? BoxDecoration(
                borderRadius: br,
                color: accent,
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.32),
                    blurRadius: size * 0.18,
                    offset: Offset(0, size * 0.07),
                  ),
                ],
              )
            : BoxDecoration(
                shape: BoxShape.circle,
                color: accent,
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.32),
                    blurRadius: size * 0.18,
                    offset: Offset(0, size * 0.07),
                  ),
                ],
              ),
        clipBehavior: Clip.antiAlias,
        child: _content(context, br),
      ),
    );
  }

  Widget _content(BuildContext context, BorderRadius? br) {
    // O avatar geométrico é desenhado no cliente a partir de `avatarConfig`:
    // não há arquivo no Storage, nem rede envolvida, então também não há
    // estado de carregamento nem de erro para tratar aqui.
    if (effectiveType == AvatarType.custom) {
      final config = avatarConfig;
      if (config != null) return AvatarArtwork(config: config, size: size, borderRadius: br);
      return _initials();
    }

    if (effectiveType == AvatarType.photo) {
      // cacheWidth em px físicos com folga 1,5× para fotos retrato/paisagem
      // com BoxFit.cover (sem cacheHeight para não forçar proporção e distorcer).
      final cacheW =
          (size * MediaQuery.devicePixelRatioOf(context) * 1.5).round();
      return Image.network(
        photoUrl!,
        width: size,
        height: size,
        cacheWidth: cacheW,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _initials(),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Center(
            child: SizedBox(
              width: size * 0.34,
              height: size * 0.34,
              child: const CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
          );
        },
      );
    }

    return _initials();
  }

  Widget _initials() {
    return Center(
      child: Text(
        initials,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.36,
          height: 1,
        ),
      ),
    );
  }
}
