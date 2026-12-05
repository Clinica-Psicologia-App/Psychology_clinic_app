// A folha que sobe por cima da linha do tempo (ver, registrar e editar).
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_animations.dart';
import 'timeline_look.dart';

/// Abre [builder] numa folha sobre a linha. Não fecha arrastando: sair passa
/// sempre pelo `PopScope` de quem tem algo não salvo.
Future<T?> showTimelineSheet<T>(BuildContext context, WidgetBuilder builder) {
  final palette = TimelinePalette.of(context);
  final duration = AppAnimations.resolve(context, AppAnimations.sheet);
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    enableDrag: false,
    backgroundColor: Colors.transparent,
    barrierColor: palette.veil,
    constraints: const BoxConstraints(maxWidth: 560),
    sheetAnimationStyle:
        AnimationStyle(duration: duration, reverseDuration: duration),
    builder: (context) => TimelineLook(child: Builder(builder: builder)),
  );
}

class TimelineSheetFrame extends StatelessWidget {
  const TimelineSheetFrame({
    super.key,
    required this.title,
    required this.body,
    this.footer,
    this.onBack,
    this.step,
    this.stepCount = 0,
    this.scrollKey,
  });

  final String title;
  final Widget body;
  final Widget? footer;

  /// Volta um passo.
  final VoidCallback? onBack;
  final int? step;
  final int stepCount;

  /// Trocar a chave volta o conteúdo ao topo (um passo = uma chave).
  final Key? scrollKey;

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    final media = MediaQuery.of(context);
    final inset = media.viewInsets.bottom;
    final room = media.size.height - inset - media.viewPadding.top - 8;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: math.min(media.size.height * .86, room)),
        child: Material(
          color: p.sheet,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(26)),
            // No escuro, um fio de luz separa a folha do fundo.
            side: p.dark
                ? const BorderSide(color: Color(0xFF6B7FA6))
                : BorderSide.none,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(top: 8, bottom: 4),
                    decoration: BoxDecoration(
                      color: p.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.only(
                      left: onBack == null ? 16 : 4, right: 6),
                  child: Row(
                    children: [
                      if (onBack != null)
                        IconButton(
                          tooltip: 'Voltar',
                          color: p.ink,
                          onPressed: onBack,
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: TextStyle(
                                fontSize: 19,
                                height: 1.25,
                                fontWeight: FontWeight.w700,
                                color: p.ink),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Fechar',
                        color: p.ink,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                if (step != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                    child: ExcludeSemantics(
                      child: Row(
                        children: [
                          for (var i = 0; i < stepCount; i++) ...[
                            if (i > 0) const SizedBox(width: 4),
                            Expanded(
                              child: AnimatedContainer(
                                duration: AppAnimations.resolve(
                                    context, AppAnimations.section),
                                height: 4,
                                decoration: BoxDecoration(
                                  color: i <= step! ? p.accent : p.border,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                Flexible(
                  child: SingleChildScrollView(
                    key: scrollKey,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: body,
                  ),
                ),
                if (footer != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                    child: footer,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Um campo só de leitura na folha de ver.
class TimelineReadField extends StatelessWidget {
  const TimelineReadField({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
      decoration: BoxDecoration(
        color: p.field,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.fieldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: p.accent)),
          const SizedBox(height: 2),
          Text(value,
              style: TextStyle(fontSize: 14.5, height: 1.4, color: p.ink)),
        ],
      ),
    );
  }
}

/// Pergunta antes de jogar fora o que foi preenchido.
Future<bool> confirmTimelineDiscard(BuildContext context) async {
  final theme = Theme.of(context);
  final discard = await showDialog<bool>(
    context: context,
    builder: (ctx) => Theme(
      data: theme,
      child: AlertDialog(
        title: const Text('Você tem informações não salvas'),
        actions: [
          TextButton(
            key: const ValueKey('timeline-discard'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sair sem salvar'),
          ),
          FilledButton(
            key: const ValueKey('timeline-keep'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Continuar editando'),
          ),
        ],
      ),
    ),
  );
  return discard ?? false;
}
