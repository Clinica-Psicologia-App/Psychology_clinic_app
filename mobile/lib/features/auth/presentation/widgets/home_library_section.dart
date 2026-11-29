import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/clay_card.dart';
import '../psychologist_library_page.dart';

typedef _Shortcut = ({
  IconData icon,
  Color accent,
  String title,
  void Function(BuildContext context) open,
});

const List<_Shortcut> _shortcuts = [
  (
    icon: Icons.assignment_outlined,
    accent: AppColors.blue,
    title: 'Questionários',
    open: PsychologistLibraryPage.openQuestionnaires,
  ),
  (
    icon: Icons.library_books_outlined,
    accent: AppColors.turquoise,
    title: 'Recursos terapêuticos',
    open: PsychologistLibraryPage.openResources,
  ),
  (
    icon: Icons.insights_outlined,
    accent: AppColors.purple,
    title: 'Resultados dos questionários',
    open: PsychologistLibraryPage.openResults,
  ),
];

const _gap = 8.0;

/// Recuo lateral dos cartões lado a lado: o folgado e o de tela estreita.
const _sidePaddings = [10.0, 6.0];

/// "Biblioteca" no fim do início da psicóloga (celular): três atalhos para as
/// mesmas telas da página Biblioteca.
class HomeLibrarySection extends StatelessWidget {
  const HomeLibrarySection({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleStyle = theme.textTheme.labelMedium!.copyWith(
      fontWeight: FontWeight.w600,
      height: 1.3,
      letterSpacing: 0,
      color: theme.colorScheme.onSurface,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Biblioteca',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
        Text(
          'Questionários e recursos',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            // Lado a lado só se a maior palavra couber inteira; senão (tela
            // estreita ou letra grande), um atalho por linha.
            final column = (constraints.maxWidth - 2 * _gap) / 3;
            final word = _longestWord(context, titleStyle);
            final padding = _sidePaddings
                .where((inset) => word <= column - 2 * inset)
                .firstOrNull;
            final cards = [
              for (final shortcut in _shortcuts)
                _ShortcutCard(
                  shortcut: shortcut,
                  style: titleStyle,
                  sidePadding: padding,
                ),
            ];
            if (padding == null) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, card) in cards.indexed) ...[
                    if (i > 0) const SizedBox(height: _gap),
                    card,
                  ],
                ],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, card) in cards.indexed) ...[
                    if (i > 0) const SizedBox(width: _gap),
                    Expanded(child: card),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  static double _longestWord(BuildContext context, TextStyle style) {
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    var longest = 0.0;
    for (final shortcut in _shortcuts) {
      for (final word in shortcut.title.split(' ')) {
        painter
          ..text = TextSpan(text: word, style: style)
          ..layout();
        longest = math.max(longest, painter.width);
      }
    }
    painter.dispose();
    return longest;
  }
}

class _ShortcutCard extends StatelessWidget {
  const _ShortcutCard({
    required this.shortcut,
    required this.style,
    required this.sidePadding,
  });

  final _Shortcut shortcut;
  final TextStyle style;

  /// Recuo lateral quando os cartões ficam lado a lado (ícone em cima do
  /// título); nulo quando é um atalho por linha.
  final double? sidePadding;

  @override
  Widget build(BuildContext context) {
    final tile = Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: shortcut.accent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(shortcut.icon, color: Colors.white, size: 20),
    );
    final title = Text(shortcut.title, style: style);

    return ClayCard(
      shape: RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: () => shortcut.open(context),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: sidePadding ?? AppSpacing.sm,
              vertical: AppSpacing.sm,
            ),
            child: sidePadding != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [tile, const SizedBox(height: 8), title],
                  )
                : Row(
                    children: [
                      tile,
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: title),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
