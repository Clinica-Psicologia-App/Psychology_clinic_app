import 'package:flutter/material.dart';

import '../../../../core/theme/app_animations.dart';
import '../../../../shared/widgets/app_header/app_back_button.dart';
import '../../../profile/domain/profile_role.dart';

/// Cores e medidas do visual cinematográfico (escuro fixo) de "Filmes e séries".
abstract final class LibraryCine {
  static const bg = Color(0xFF0A0A10);
  static const surface = Color(0xFF16161F);
  static const teal = Color(0xFF22D3C5);
  static const tealText = Color(0xFF8FF0E5);
  static const text2 = Color(0xFFC3C6D4);
  static const text3 = Color(0xFF9498AB);
  static const red = Color(0xFFE11D48);
  static const amber = Color(0xFFF5B55A);
  static const rose = Color(0xFFFF9CC4);

  /// Alvo mínimo de toque.
  static const touch = 48.0;
}

/// O voltar único sobre as capas escuras, no lugar de sempre do cabeçalho.
class LibraryBackButton extends StatelessWidget {
  const LibraryBackButton({super.key});

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          color: Color(0x80000000),
          shape: BoxShape.circle,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: AppBackButton(role: ProfileRole.patient, glass: false),
        ),
      );
}

/// Cabeçalho translúcido sobre a capa: fica sólido quando a tela rola. O título
/// pode aparecer só depois de sólido ([titleOnlyWhenSolid]), como na página do
/// filme.
class LibraryCineBar extends StatelessWidget {
  const LibraryCineBar({
    super.key,
    required this.title,
    required this.solid,
    this.titleOnlyWhenSolid = false,
  });

  final String title;
  final bool solid;
  final bool titleOnlyWhenSolid;

  @override
  Widget build(BuildContext context) {
    final fast = AppAnimations.resolve(context, AppAnimations.standard);
    final showTitle = !titleOnlyWhenSolid || solid;
    final titleStyle = (Theme.of(context).textTheme.titleMedium ??
            const TextStyle())
        .copyWith(
      color: Colors.white,
      fontSize: 16,
      fontWeight: FontWeight.w800,
    );
    return AnimatedContainer(
      duration: fast,
      decoration: BoxDecoration(
        color: solid ? const Color(0xF00A0A10) : null,
        gradient: solid
            ? null
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xCC05050A), Color(0x0005050A)],
              ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(left: 14, top: 18, bottom: 10),
          child: Row(
            children: [
              const LibraryBackButton(),
              const SizedBox(width: 12),
              Expanded(
                child: AnimatedOpacity(
                  duration: fast,
                  opacity: showTitle ? 1 : 0,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: titleStyle,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
