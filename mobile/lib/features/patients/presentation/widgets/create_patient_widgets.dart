// Peças do "Novo paciente" (cartões guiados): cartão de bloco, anel, medidor
// da senha, "confere" do campo, tremor do erro e a faixa do botão.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_animations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_shadows.dart';
import 'create_patient_look.dart';

/// Um bloco do cadastro: ícone, título, selo e, à direita, [trailing].
class GuidedCard extends StatelessWidget {
  const GuidedCard({
    super.key,
    required this.icon,
    required this.title,
    this.badge,
    this.trailing,
    this.muted = false,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget? badge;
  final Widget? trailing;

  /// Bloco opcional: ícone em cinza.
  final bool muted;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = CreatePatientColors.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scheme.outline),
        boxShadow: AppShadows.card,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: muted ? colors.tileGray : colors.tileBlue,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      icon,
                      size: 22,
                      color: muted ? scheme.onSurfaceVariant : colors.link,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    // Sem largura para os dois, o selo desce.
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontSize: 17,
                              height: 1.25,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        if (badge != null) badge!,
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 8),
                    trailing!,
                  ],
                ],
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

class GuidedBadge extends StatelessWidget {
  const GuidedBadge(this.label, {super.key, this.ok = false});

  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = CreatePatientColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: ok ? colors.okBadge : colors.tileGray,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: ok ? colors.okBadgeText : theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Anel "n/total" do bloco obrigatório.
class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // O leitor de tela ouve a contagem como um item só.
    return Semantics(
        container: true,
        label: '$done/$total',
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: 44,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: done / total),
            duration: AppAnimations.resolve(context, AppAnimations.kpi),
            curve: AppAnimations.enterCurve,
            builder: (_, value, child) => CustomPaint(
              painter: _RingPainter(
                value: value,
                color: done == total ? AppColors.success : AppColors.turquoise,
                track: theme.colorScheme.surfaceContainerHighest,
              ),
              child: child,
            ),
            child: Center(
              child: Text(
                '$done/$total',
                textScaler: TextScaler.noScaling,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ));
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.value,
    required this.color,
    required this.track,
  });

  final double value;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    canvas.drawArc(
        rect.deflate(3), 0, math.pi * 2, false, paint..color = track);
    if (value > 0) {
      canvas.drawArc(
        rect.deflate(3),
        -math.pi / 2,
        math.pi * 2 * value,
        false,
        paint
          ..color = color
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

/// Um traço por caractere, até [total].
class PasswordMeter extends StatelessWidget {
  const PasswordMeter({super.key, required this.length, this.total = 8});

  final int length;
  final int total;

  @override
  Widget build(BuildContext context) {
    final track = Theme.of(context).colorScheme.surfaceContainerHighest;
    final on = length >= total ? AppColors.success : AppColors.turquoise;
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < total; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(
              child: AnimatedContainer(
                key: ValueKey('senha-traco-$i-${i < length ? 'on' : 'off'}'),
                duration: AppAnimations.resolve(context, AppAnimations.fast),
                height: 4,
                decoration: BoxDecoration(
                  color: i < length ? on : track,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// O "confere" verde no fim do campo certo. Só visual: o leitor de tela já tem
/// a contagem do anel.
class FieldCheck extends StatelessWidget {
  const FieldCheck({super.key, required this.ok});

  final bool ok;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: AnimatedScale(
          scale: ok ? 1 : 0,
          duration: AppAnimations.resolve(context, AppAnimations.section),
          curve: AppAnimations.enterCurve,
          child: const Icon(Icons.check_rounded,
              size: 20, color: AppColors.success),
        ),
      );
}

/// Treme uma vez quando [signal] muda.
class ShakeOnSignal extends StatefulWidget {
  const ShakeOnSignal({super.key, required this.signal, required this.child});

  final int signal;
  final Widget child;

  @override
  State<ShakeOnSignal> createState() => _ShakeOnSignalState();
}

class _ShakeOnSignalState extends State<ShakeOnSignal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _offset;

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(vsync: this, duration: AppAnimations.standard);
    _offset = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: -5), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -5, end: 5), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 5, end: -3), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -3, end: 0), weight: 1),
    ]).animate(_controller);
  }

  @override
  void didUpdateWidget(ShakeOnSignal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.signal != oldWidget.signal &&
        AppAnimations.shouldAnimate(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _offset,
        builder: (_, child) => Transform.translate(
          offset: Offset(_offset.value, 0),
          child: child,
        ),
        child: widget.child,
      );
}

/// Os campos de um bloco recolhível: abrem com altura e aparecimento; fechados,
/// saem da árvore.
class GuidedFold extends StatelessWidget {
  const GuidedFold({super.key, required this.open, required this.builder});

  final bool open;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final content = open
        ? TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: AppAnimations.resolve(context, AppAnimations.block),
            builder: (_, value, child) => Opacity(opacity: value, child: child),
            child: builder(context),
          )
        : const SizedBox(width: double.infinity);
    // Com duração zero o AnimatedSize quebra o layout.
    if (!AppAnimations.shouldAnimate(context)) return content;
    return AnimatedSize(
      duration: AppAnimations.block,
      curve: AppAnimations.standardCurve,
      alignment: Alignment.topCenter,
      child: content,
    );
  }
}

/// A faixa do pé: barra do que é obrigatório e "Cadastrar paciente", sempre à
/// vista e fora da rolagem.
class CreatePatientDock extends StatelessWidget {
  const CreatePatientDock({
    super.key,
    required this.progress,
    required this.submitting,
    required this.onPressed,
    this.wide = false,
  });

  /// De 0 a 1.
  final double progress;
  final bool submitting;
  final VoidCallback? onPressed;

  /// Tela larga: botão do tamanho do texto, à direita.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = CreatePatientColors.of(context);
    final scaled = MediaQuery.textScalerOf(context).scale(48);
    final spinner = SizedBox.square(
      dimension: 22,
      child: CircularProgressIndicator(strokeWidth: 2, color: colors.onAction),
    );
    final button = FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: colors.action,
        foregroundColor: colors.onAction,
        disabledBackgroundColor: colors.action.withValues(alpha: 0.6),
        disabledForegroundColor: colors.onAction,
        minimumSize: Size(wide ? 0 : double.infinity, math.max(50, scaled)),
        padding: const EdgeInsets.symmetric(horizontal: 28),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: theme.textTheme.labelLarge?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
      onPressed: onPressed,
      // No celular o indicador toma o lugar do texto; na tela larga, o do
      // ícone.
      icon: submitting
          ? (wide ? spinner : const SizedBox.shrink())
          : const Icon(Icons.person_add_outlined),
      label: submitting && !wide ? spinner : const Text('Cadastrar paciente'),
    );

    return DecoratedBox(
      key: ValueKey(wide ? 'create-patient-dock-wide' : 'create-patient-dock'),
      decoration: BoxDecoration(color: theme.colorScheme.surface),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: ColoredBox(
              color: theme.colorScheme.surfaceContainerHighest,
              child: SizedBox(
                height: 4,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: progress),
                  duration: AppAnimations.resolve(context, AppAnimations.kpi),
                  curve: AppAnimations.enterCurve,
                  builder: (_, value, __) => FractionallySizedBox(
                    key: const ValueKey('create-patient-progress'),
                    alignment: Alignment.centerLeft,
                    widthFactor: value,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [AppColors.turquoise, AppColors.blue],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding:
                EdgeInsets.fromLTRB(wide ? 40 : 16, 10, wide ? 40 : 16, 12),
            child: Align(
              alignment: wide ? Alignment.centerRight : Alignment.center,
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 608),
                child: button,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
