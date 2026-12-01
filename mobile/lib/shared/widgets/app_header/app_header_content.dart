import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'app_header_painters.dart';

/// Conteúdo que aparece com o cabeçalho aberto e some ao encolher.
@immutable
abstract class AppHeaderContent {
  const AppHeaderContent();

  /// Altura que o conteúdo pede nesta largura, com o texto do usuário.
  double heightFor(BuildContext context, double width);

  Widget build(BuildContext context);
}

TextStyle _style(
  BuildContext context,
  double size,
  FontWeight weight, {
  double height = 1.25,
  double spacing = 0,
}) =>
    (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
      color: Colors.white,
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: spacing,
    );

Size _measure(
  BuildContext context,
  InlineSpan span,
  double maxWidth, {
  int? maxLines,
}) {
  final painter = TextPainter(
    text: span,
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: maxLines,
  )..layout(maxWidth: math.max(0, maxWidth));
  final size = painter.size;
  painter.dispose();
  return size;
}

/// Destaque claro sobre o painel (turquesa quase branco).
Color get appHeaderHighlight =>
    Color.lerp(Colors.white, AppColors.turquoise, 0.45)!;

// ─────────────────────────────────────────────────────────────────────────────
// Etiquetas

@immutable
class AppHeaderChip {
  const AppHeaderChip(this.label, {this.value, this.positive = false});

  final String label;

  /// Número em destaque antes do rótulo.
  final String? value;

  /// Etiqueta verde (estado bom).
  final bool positive;
}

TextSpan _chipSpan(BuildContext context, AppHeaderChip chip) {
  final style = _style(context, 11.5, FontWeight.w600).copyWith(
    color: chip.positive ? AppColors.onSuccessContainer : Colors.white,
  );
  return TextSpan(
    style: style,
    children: [
      if (chip.value != null)
        TextSpan(
          text: '${chip.value} ',
          style: style.copyWith(fontSize: 13, fontWeight: FontWeight.w700),
        ),
      TextSpan(text: chip.label),
    ],
  );
}

const _chipPadding = EdgeInsets.symmetric(horizontal: 10, vertical: 4);
const _chipSpacing = 8.0;
const _chipRunSpacing = 6.0;

double _chipsHeight(
  BuildContext context,
  List<AppHeaderChip> chips,
  double width,
) {
  if (chips.isEmpty) return 0;
  var rows = 1;
  var used = 0.0;
  var line = 0.0;
  for (final chip in chips) {
    final text = _measure(
      context,
      _chipSpan(context, chip),
      width - _chipPadding.horizontal - 2,
      maxLines: 1,
    );
    final w = text.width + _chipPadding.horizontal + 2;
    line = math.max(line, text.height + _chipPadding.vertical + 2);
    if (used > 0 && used + _chipSpacing + w > width) {
      rows++;
      used = w;
    } else {
      used += (used > 0 ? _chipSpacing : 0) + w;
    }
  }
  return rows * line + (rows - 1) * _chipRunSpacing;
}

class _Chips extends StatelessWidget {
  const _Chips(this.chips);

  final List<AppHeaderChip> chips;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: _chipSpacing,
        runSpacing: _chipRunSpacing,
        children: [
          for (final chip in chips)
            Container(
              padding: _chipPadding,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: chip.positive
                    ? AppColors.successContainer
                    : Colors.white.withValues(alpha: 0.17),
                border: Border.all(
                  color: chip.positive
                      ? AppColors.successContainer
                      : Colors.white.withValues(alpha: 0.22),
                ),
              ),
              child: Text.rich(
                _chipSpan(context, chip),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Avatar com anel

/// Avatar dentro de um anel; [progress] preenche o anel e [badge] mostra o
/// número no canto.
class AppHeaderRing extends StatelessWidget {
  const AppHeaderRing({
    super.key,
    required this.size,
    required this.child,
    this.progress,
    this.badge,
    this.tooltip,
  });

  /// Lado do avatar; o anel ocupa 14 px a mais.
  final double size;
  final Widget child;
  final double? progress;
  final String? badge;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final badge = this.badge;
    Widget ring(double? value) => CustomPaint(
          painter: AppHeaderRingPainter(
            progress: value,
            color: appHeaderHighlight,
            track: Colors.white.withValues(alpha: 0.25),
          ),
        );
    final body = SizedBox.square(
      dimension: size + 14,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: progress == null
                ? ring(null)
                : TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: progress),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 600),
                    curve: Curves.easeOutCubic,
                    builder: (_, value, __) => ring(value),
                  ),
          ),
          child,
          if (badge != null)
            Positioned(
              right: -4,
              bottom: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x330D1B3D),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  badge,
                  textScaler: TextScaler.noScaling,
                  style: _style(context, 10, FontWeight.w700)
                      .copyWith(color: AppColors.onSuccessContainer),
                ),
              ),
            ),
        ],
      ),
    );
    final tooltip = this.tooltip;
    if (tooltip == null) return body;
    // No cabeçalho o anel não tem outra ação: a dica abre com um toque.
    return Tooltip(
      message: tooltip,
      triggerMode: TooltipTriggerMode.tap,
      excludeFromSemantics: true,
      child: Semantics(
        container: true,
        label: tooltip,
        excludeSemantics: true,
        child: body,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Início: saudação

enum AppHeaderPeriod {
  morning('Bom dia'),
  afternoon('Boa tarde'),
  night('Boa noite');

  const AppHeaderPeriod(this.greeting);

  final String greeting;

  static AppHeaderPeriod of(DateTime now) => now.hour < 12
      ? morning
      : now.hour < 18
          ? afternoon
          : night;
}

/// Sol (manhã baixo, tarde alto) ou lua (noite) do cabeçalho de início.
class AppHeaderSky extends StatelessWidget {
  const AppHeaderSky({super.key, this.period});

  final AppHeaderPeriod? period;

  @override
  Widget build(BuildContext context) {
    final period = this.period ?? AppHeaderPeriod.of(DateTime.now());
    final night = period == AppHeaderPeriod.night;
    final sun = Color.lerp(
      AppColors.warningContainer,
      AppColors.warning,
      0.5,
    )!;
    final glow = night ? Colors.white : sun;
    return ExcludeSemantics(
      child: Transform.translate(
        offset: period == AppHeaderPeriod.morning
            ? const Offset(6, 30)
            : Offset.zero,
        child: Container(
          key: ValueKey('app-header-sky-${period.name}'),
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              center: const Alignment(-0.3, -0.3),
              colors: night
                  ? const [Colors.white, AppColors.surfaceMuted]
                  : [AppColors.warningContainer, sun],
            ),
            boxShadow: [
              BoxShadow(
                color: glow.withValues(alpha: night ? 0.2 : 0.22),
                spreadRadius: 9,
              ),
              BoxShadow(
                color: glow.withValues(alpha: 0.1),
                spreadRadius: 22,
              ),
              BoxShadow(
                color: glow.withValues(alpha: night ? 0.6 : 0.7),
                blurRadius: 26,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppHeaderGreeting extends AppHeaderContent {
  const AppHeaderGreeting({
    required this.avatar,
    required this.name,
    required this.summary,
    this.onAvatarTap,
    this.now,
  });

  static const double avatarSize = 62;

  /// Avatar de [avatarSize].
  final Widget avatar;
  final String name;
  final String summary;
  final VoidCallback? onAvatarTap;

  /// Hora usada na saudação (para testes); nulo = agora.
  final DateTime? now;

  String get _greeting =>
      AppHeaderPeriod.of(now ?? DateTime.now()).greeting.toUpperCase();

  /// O resumo para antes do sol.
  double _summaryWidth(double width) => math.min(
        width - avatarSize - 28,
        math.max(160, math.min(196, width - 156)),
      );

  @override
  double heightFor(BuildContext context, double width) {
    final text = width - avatarSize - 28;
    final height = _measure(
          context,
          TextSpan(
            text: _greeting,
            style: _style(context, 11.5, FontWeight.w700, spacing: 0.8),
          ),
          text,
          maxLines: 1,
        ).height +
        _measure(
          context,
          TextSpan(text: name, style: _style(context, 27, FontWeight.w700)),
          text,
          maxLines: 1,
        ).height +
        _measure(
          context,
          TextSpan(
            text: summary,
            style: _style(context, 13, FontWeight.w400, height: 1.4),
          ),
          _summaryWidth(width),
        ).height;
    return math.max(avatarSize + 14, height);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          Semantics(
            button: onAvatarTap != null,
            label: onAvatarTap == null ? null : 'Meu perfil',
            child: MouseRegion(
              cursor: onAvatarTap == null
                  ? MouseCursor.defer
                  : SystemMouseCursors.click,
              child: GestureDetector(
                onTap: onAvatarTap,
                child: AppHeaderRing(size: avatarSize, child: avatar),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _greeting,
                  maxLines: 1,
                  style: _style(context, 11.5, FontWeight.w700, spacing: 0.8),
                ),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _style(context, 27, FontWeight.w700),
                ),
                SizedBox(
                  width: _summaryWidth(constraints.maxWidth),
                  child: Text(
                    summary,
                    style: _style(context, 13, FontWeight.w400, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Seção: frase e números

class AppHeaderSummary extends AppHeaderContent {
  const AppHeaderSummary({
    this.highlight,
    this.text,
    this.chips = const [],
    this.long = false,
  });

  /// Começo da frase, na cor de destaque.
  final String? highlight;

  /// Resto da frase.
  final String? text;
  final List<AppHeaderChip> chips;

  /// Frase comprida (descrição): letra menor e até 4 linhas, sem cortar.
  final bool long;

  int get _lines => long ? 4 : 2;

  bool get _hasSentence => highlight != null || text != null;

  TextSpan _sentence(BuildContext context) {
    final style = long
        ? _style(context, 14, FontWeight.w500, height: 1.35)
        : _style(context, 21, FontWeight.w700, height: 1.2);
    return TextSpan(
      style: style,
      children: [
        if (highlight != null)
          TextSpan(
            text: highlight,
            style: style.copyWith(color: appHeaderHighlight),
          ),
        if (text != null) TextSpan(text: text),
      ],
    );
  }

  @override
  double heightFor(BuildContext context, double width) {
    final sentence = _hasSentence
        ? _measure(context, _sentence(context), width, maxLines: _lines).height
        : 0.0;
    final labels = _chipsHeight(context, chips, width);
    return sentence + labels + (sentence > 0 && labels > 0 ? 10 : 0);
  }

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_hasSentence)
            Text.rich(
              _sentence(context),
              maxLines: _lines,
              overflow: TextOverflow.ellipsis,
            ),
          if (_hasSentence && chips.isNotEmpty) const SizedBox(height: 10),
          if (chips.isNotEmpty) _Chips(chips),
        ],
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Paciente: avatar com anel, nome e etiquetas

class AppHeaderPerson extends AppHeaderContent {
  const AppHeaderPerson({
    required this.avatar,
    required this.name,
    this.chips = const [],
    this.progress,
    this.badge,
    this.progressLabel,
  });

  static const double avatarSize = 54;

  /// Avatar de [avatarSize].
  final Widget avatar;
  final String name;
  final List<AppHeaderChip> chips;

  /// Preenchimento do anel (0 a 1).
  final double? progress;
  final String? badge;
  final String? progressLabel;

  static const _gap = 14.0;

  @override
  double heightFor(BuildContext context, double width) {
    final text = width - avatarSize - 14 - _gap;
    final height = _measure(
          context,
          TextSpan(text: name, style: _style(context, 17, FontWeight.w700)),
          text,
          maxLines: 2,
        ).height +
        (chips.isEmpty ? 0 : 6 + _chipsHeight(context, chips, text));
    return math.max(avatarSize + 14, height);
  }

  @override
  Widget build(BuildContext context) => Row(
        children: [
          AppHeaderRing(
            size: avatarSize,
            progress: progress,
            badge: badge,
            tooltip: progressLabel,
            child: avatar,
          ),
          const SizedBox(width: _gap),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _style(context, 17, FontWeight.w700),
                ),
                if (chips.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _Chips(chips),
                ],
              ],
            ),
          ),
        ],
      );
}

/// No lugar do avatar quando o cabeçalho é de uma coisa (ex.: uma relação).
class AppHeaderIcon extends StatelessWidget {
  const AppHeaderIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        width: AppHeaderPerson.avatarSize,
        height: AppHeaderPerson.avatarSize,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(
            AppHeaderPerson.avatarSize * 0.32,
          ),
        ),
        child: Icon(icon, color: Colors.white, size: 26),
      );
}

/// Lugar do paciente enquanto carrega (ou se não der para carregar).
class AppHeaderPersonPlaceholder extends AppHeaderContent {
  const AppHeaderPersonPlaceholder();

  @override
  double heightFor(BuildContext context, double width) =>
      AppHeaderPerson.avatarSize + 14;

  @override
  Widget build(BuildContext context) {
    final color = Colors.white.withValues(alpha: 0.18);
    Widget bar(double width) => Container(
          width: width,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(7),
          ),
        );
    return ExcludeSemantics(
      child: Row(
        children: [
          AppHeaderRing(
            size: AppHeaderPerson.avatarSize,
            child: Container(
              width: AppHeaderPerson.avatarSize,
              height: AppHeaderPerson.avatarSize,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(
                  AppHeaderPerson.avatarSize * 0.32,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppHeaderPerson._gap),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [bar(140), const SizedBox(height: 10), bar(90)],
          ),
        ],
      ),
    );
  }
}
