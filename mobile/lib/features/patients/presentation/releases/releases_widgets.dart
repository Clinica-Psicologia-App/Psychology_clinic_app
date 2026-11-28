import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_animations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import 'releases_summary.dart';

extension ReleaseKindLook on ReleaseKind {
  IconData get icon => switch (this) {
        ReleaseKind.questionnaires => Icons.assignment_outlined,
        ReleaseKind.results => Icons.insights_outlined,
        ReleaseKind.resources => Icons.menu_book_outlined,
        ReleaseKind.films => Icons.movie_filter_outlined,
        ReleaseKind.timeline => Icons.flag_outlined,
        ReleaseKind.personality => Icons.psychology_alt_outlined,
      };

  Color get color => switch (this) {
        ReleaseKind.questionnaires => AppColors.blue,
        ReleaseKind.results => AppColors.purple,
        ReleaseKind.resources => AppColors.turquoise,
        ReleaseKind.films => AppColors.purple,
        ReleaseKind.timeline => AppColors.cyan,
        ReleaseKind.personality => AppColors.warning,
      };
}

class ReleaseIconTile extends StatelessWidget {
  const ReleaseIconTile({super.key, required this.kind, this.icon});

  final ReleaseKind kind;

  /// Quando a linha não é o assunto inteiro (a cor continua a dele).
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: kind.color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon ?? kind.icon, size: 20, color: kind.color),
    );
  }
}

/// Anel do quanto está liberado, com o ícone do assunto no meio. Filmes e
/// módulos fora do plano ficam sem arco.
class ReleaseRing extends StatelessWidget {
  const ReleaseRing({super.key, required this.category, this.size = 48});

  final ReleaseCategory category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = category.kind.color;
    return SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: category.countable ? category.fraction : 0),
        duration: AppAnimations.shouldAnimate(context)
            ? const Duration(milliseconds: 600)
            : Duration.zero,
        curve: Curves.easeOutCubic,
        builder: (context, value, child) => CustomPaint(
          painter: ReleaseRingPainter(
            value: value,
            color: color,
            track: color.withValues(alpha: 0.22),
          ),
          child: child,
        ),
        child: Center(
          child: Icon(category.kind.icon, size: size * 0.46, color: color),
        ),
      ),
    );
  }
}

class ReleaseRingPainter extends CustomPainter {
  const ReleaseRingPainter({
    required this.value,
    required this.color,
    required this.track,
  });

  final double value;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.08;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint);
    if (value > 0) {
      canvas.drawArc(
          rect, -math.pi / 2, math.pi * 2 * value, false, paint..color = color);
    }
  }

  @override
  bool shouldRepaint(ReleaseRingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

/// Os seis anéis numa linha (encolhem juntos se faltar largura).
class ReleaseMiniRings extends StatelessWidget {
  const ReleaseMiniRings(
      {super.key, required this.summary, required this.size});

  final ReleasesSummary summary;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            for (final category in summary.categories)
              ReleaseRing(category: category, size: size),
          ],
        ),
      ),
    );
  }
}

/// Etiqueta de estado. Só informa: nunca é botão.
class ReleaseStateChip extends StatelessWidget {
  const ReleaseStateChip({super.key, required this.state, this.label});

  final ReleaseState state;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (background, foreground) = switch (state) {
      ReleaseState.none => (
          theme.colorScheme.surfaceContainerHighest,
          theme.colorScheme.onSurfaceVariant,
        ),
      ReleaseState.partial => (
          AppColors.warningContainer,
          AppColors.onWarningContainer,
        ),
      ReleaseState.all => (
          AppColors.successContainer,
          AppColors.onSuccessContainer,
        ),
    };
    final text = label ?? state.label;
    return AnimatedSwitcher(
      duration: AppAnimations.shouldAnimate(context)
          ? const Duration(milliseconds: 200)
          : Duration.zero,
      child: Container(
        key: ValueKey(text),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: theme.textTheme.labelSmall?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// "Onde o paciente vê", com o olho.
class ReleaseWhere extends StatelessWidget {
  const ReleaseWhere(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        const Icon(Icons.visibility_outlined,
            size: 16, color: AppColors.purple),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// "Liberar" cheio; "Revogar" com borda vermelha. [target] entra no rótulo
/// lido pelo leitor de tela.
class ReleaseButton extends StatelessWidget {
  const ReleaseButton({
    super.key,
    required this.released,
    required this.target,
    required this.onPressed,
    this.busy = false,
  });

  final bool released;
  final String target;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final verb = released ? 'Revogar' : 'Liberar';
    final icon = busy
        ? const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : null;
    final text = Text(verb, semanticsLabel: '$verb $target');
    final tap = busy ? null : onPressed;
    const size = Size(0, 48);
    const padding = EdgeInsets.symmetric(horizontal: AppSpacing.sm);

    if (released) {
      return OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: size,
          padding: padding,
          foregroundColor: AppColors.error,
          side: BorderSide(color: AppColors.error.withValues(alpha: 0.6)),
        ),
        onPressed: tap,
        child: icon ?? text,
      );
    }
    return FilledButton.icon(
      style: FilledButton.styleFrom(minimumSize: size, padding: padding),
      onPressed: tap,
      icon: icon ?? const Icon(Icons.add, size: 18),
      label: text,
    );
  }
}
