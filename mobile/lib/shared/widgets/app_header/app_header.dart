import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_animations.dart';
import '../../../features/profile/domain/profile_role.dart';
import '../brand_brain_mark.dart';
import 'app_back_button.dart';
import 'app_header_content.dart';
import 'app_header_painters.dart';
import 'app_header_theme.dart';

export 'app_back_button.dart';
export 'app_header_content.dart';
export 'app_header_theme.dart';

/// Os quatro níveis do cabeçalho: cada um tem sua altura aberta.
enum AppHeaderLevel {
  /// Início: marca, papel, saudação. Sem voltar.
  home(228),

  /// Tela de primeiro nível: voltar, título, frase e números.
  section(158),

  /// Telas de um paciente: voltar, título, avatar com anel e nome.
  patient(178),

  /// Formulários: barra clara, fixa.
  form(56);

  const AppHeaderLevel(this.height);

  /// Altura aberta, sem a barra de status.
  final double height;
}

/// Ação do cabeçalho. As duas primeiras fora do menu viram ícones; as demais
/// vão para "Mais opções".
@immutable
class AppHeaderAction {
  const AppHeaderAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.inMenu = false,
  });

  final String label;
  final IconData icon;

  /// Nulo = desabilitada.
  final VoidCallback? onPressed;
  final bool inMenu;
}

/// Widget que sabe montar o seu [AppHeader] — é o que permite aos roláveis
/// calcular a altura antes de desenhar.
abstract interface class AppHeaderSource {
  AppHeader resolve(BuildContext context, WidgetRef ref);
}

/// Quanto o cabeçalho está encolhido (0 = aberto, 1 = só a barra).
class AppHeaderCollapse extends InheritedWidget {
  const AppHeaderCollapse({super.key, required this.t, required super.child});

  final double t;

  static double? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppHeaderCollapse>()?.t;

  @override
  bool updateShouldNotify(AppHeaderCollapse old) => old.t != t;
}

/// Cabeçalho único do app: painel encostado no topo e nas laterais, cantos de
/// baixo arredondados, que encolhe até uma barra de 64 px.
///
/// Sozinho aparece aberto; dentro de `SliverAppHeader` ou `AppHeaderScroll`
/// encolhe com a rolagem.
class AppHeader extends StatefulWidget implements AppHeaderSource {
  const AppHeader({
    super.key,
    required this.level,
    required this.role,
    this.title = '',
    this.subtitle,
    this.content,
    this.actions = const [],
    this.pillLabel,
    this.onPillTap,
    this.onBack,
  });

  final AppHeaderLevel level;

  /// Papel de quem está logado: define a cor e o destino do voltar.
  final ProfileRole role;
  final String title;

  /// Aparece sob o título quando o cabeçalho está encolhido.
  final String? subtitle;

  /// Área que só existe aberta.
  final AppHeaderContent? content;
  final List<AppHeaderAction> actions;

  /// Rótulo do papel (só no início).
  final String? pillLabel;
  final VoidCallback? onPillTap;
  final VoidCallback? onBack;

  static const double barHeight = 64;
  static const double _bottomGap = 16;
  static const double _contentTop = 72;
  static const double _contentSide = 30;

  /// Altura encolhida, já com a barra de status.
  double collapsedExtent(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).top;
    return inset +
        (level == AppHeaderLevel.form
            ? AppHeaderLevel.form.height + 2.5
            : barHeight);
  }

  /// Altura aberta, já com a barra de status; cresce se o texto pedir.
  double expandedExtent(BuildContext context, double width) {
    if (level == AppHeaderLevel.form) return collapsedExtent(context);
    final inset = MediaQuery.paddingOf(context).top;
    final body = content;
    if (body == null) {
      return inset + 10 + barHeight + _bottomGap;
    }
    final needed = _contentTop +
        body.heightFor(context, math.max(0, width - 2 * _contentSide)) +
        8 +
        _bottomGap;
    return inset + math.max(level.height, needed.ceilToDouble());
  }

  @override
  AppHeader resolve(BuildContext context, WidgetRef ref) => this;

  @override
  State<AppHeader> createState() => _AppHeaderState();
}

class _AppHeaderState extends State<AppHeader> with TickerProviderStateMixin {
  late final AnimationController _entrance;
  late final AnimationController _ambient;
  final _scenery = AppHeaderSceneryCache();
  double _t = 0;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(vsync: this, duration: appHeaderEntrance);
    _ambient =
        AnimationController(vsync: this, duration: appHeaderAmbientCycle);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _t = AppHeaderCollapse.maybeOf(context) ?? 0;
    _sync();
  }

  @override
  void didUpdateWidget(AppHeader old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Com movimento reduzido, tudo nasce no estado final. O movimento contínuo
  /// só existe no início, aberto; o `TickerMode` o pausa fora da tela.
  void _sync() {
    if (!AppAnimations.shouldAnimate(context)) {
      _entrance.value = 1;
      _ambient
        ..stop()
        ..value = 0;
      return;
    }
    if (!_entrance.isAnimating && !_entrance.isCompleted) _entrance.forward();
    final alive = widget.level == AppHeaderLevel.home && _t < 1;
    if (alive && !_ambient.isAnimating) {
      _ambient.repeat();
    } else if (!alive && _ambient.isAnimating) {
      _ambient.stop();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    _ambient.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final collapsing = AppHeaderCollapse.maybeOf(context) != null;
    if (widget.level == AppHeaderLevel.form) return _form(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: collapsing
          ? _panel(context)
          : LayoutBuilder(
              builder: (context, constraints) => SizedBox(
                height: widget.expandedExtent(context, constraints.maxWidth),
                child: _panel(context),
              ),
            ),
    );
  }

  Widget _panel(BuildContext context) {
    final t = _t;
    final open = 1 - t;
    final inset = MediaQuery.paddingOf(context).top;
    final ambient = AppHeaderTheme.of(context, widget.role);
    final radius = BorderRadius.vertical(bottom: Radius.circular(24 * open));
    final contentOpacity = (1 - 1.8 * t).clamp(0.0, 1.0);
    final home = widget.level == AppHeaderLevel.home;
    final content = widget.content;

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Tom do ambiente atrás do painel, que some para baixo sem cortar o
          // fundo da tela.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  ambient.primary.withValues(alpha: 0.22),
                  ambient.primary.withValues(alpha: 0),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: AppHeader._bottomGap * open,
            child: DecoratedBox(
              key: const ValueKey('app-header-panel'),
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: const Alignment(-0.8, -1),
                  end: const Alignment(0.8, 1),
                  colors: [ambient.start, ambient.end],
                  stops: const [0.0, 0.75],
                ),
                boxShadow: [
                  BoxShadow(
                    color: ambient.primary.withValues(alpha: 0.36),
                    blurRadius: 26,
                    offset: const Offset(0, 12),
                  ),
                  const BoxShadow(
                    color: Color(0x290D1B3D),
                    blurRadius: 8,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: AppHeaderSceneryPainter(
                      cache: _scenery,
                      accent: ambient.secondary,
                      collapse: t,
                      entrance: _entrance,
                      ambient: _ambient,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (home && t < 0.5)
            Positioned(
              right: 40 + 12 * open,
              top: inset + 78 + 10 * open,
              child: Opacity(
                opacity: (1 - 2 * t).clamp(0.0, 1.0),
                child: const AppHeaderSky(),
              ),
            ),
          if (content != null)
            Positioned(
              left: AppHeader._contentSide,
              right: AppHeader._contentSide,
              top: inset + AppHeader._contentTop,
              child: IgnorePointer(
                ignoring: contentOpacity == 0,
                child: Opacity(
                  opacity: contentOpacity,
                  child: Transform.translate(
                    offset: Offset(0, -16 * t),
                    child: _Rise(
                      animation: _entrance,
                      startMs: 160,
                      child: content.build(context),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: home ? 28 : 4 + 10 * open,
            right: home ? 20 : 8 + 10 * open,
            top: inset + 10 * open,
            height: AppHeader.barHeight,
            // A barra não cresce: o texto dela para em 1,3.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: _Rise(
                animation: _entrance,
                startMs: 0,
                child: home ? _homeBar(context) : _titleBar(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  TextStyle _style(BuildContext context, double size, FontWeight weight) =>
      (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
        color: Colors.white,
        fontSize: size,
        fontWeight: weight,
        letterSpacing: 0,
        height: 1.25,
      );

  Widget _homeBar(BuildContext context) {
    final pill = widget.pillLabel;
    return Row(
      children: [
        const BrandBrainMark(size: 22, color: Colors.white),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'EsquemaCore',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _style(context, 15, FontWeight.w700),
          ),
        ),
        if (pill != null) ...[
          const SizedBox(width: 8),
          // O selo fica inteiro; quem cede é o nome da marca.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: _pill(context, pill),
          ),
          const SizedBox(width: 4),
        ],
        ..._actionButtons(context),
      ],
    );
  }

  Widget _pill(BuildContext context, String label) {
    final tap = widget.onPillTap;
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: _glass(BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _style(context, 11.5, FontWeight.w600),
            ),
          ),
          if (tap != null)
            const Icon(
              Icons.expand_more_rounded,
              size: 16,
              color: Colors.white,
            ),
        ],
      ),
    );
    if (tap == null) return chip;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(999),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(widthFactor: 1, child: chip),
        ),
      ),
    );
  }

  Widget _titleBar(BuildContext context) {
    final subtitle = widget.subtitle;
    return Row(
      children: [
        AppBackButton(role: widget.role, onPressed: widget.onBack),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: _FittedTitle(
                    widget.title,
                    style: _style(context, 18, FontWeight.w600),
                  ),
                ),
                if (subtitle != null && _t > 0)
                  ClipRect(
                    child: Align(
                      alignment: Alignment.topLeft,
                      heightFactor: _t,
                      child: Opacity(
                        opacity: _t,
                        child: Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _style(context, 12.5, FontWeight.w400),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        ..._actionButtons(context),
      ],
    );
  }

  BoxDecoration _glass(BorderRadius radius) => BoxDecoration(
        borderRadius: radius,
        color: Colors.white.withValues(alpha: 0.17),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      );

  List<Widget> _actionButtons(
    BuildContext context, {
    Color color = Colors.white,
    bool glass = true,
  }) {
    final icons =
        widget.actions.where((a) => !a.inMenu).take(2).toList(growable: false);
    final menu =
        widget.actions.where((a) => !icons.contains(a)).toList(growable: false);
    Widget face(IconData icon, bool enabled) {
      final glyph = Icon(
        icon,
        size: 21,
        color: color.withValues(alpha: enabled ? 1 : 0.45),
      );
      if (!glass) return glyph;
      return Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: _glass(BorderRadius.circular(12)),
        child: glyph,
      );
    }

    return [
      for (final action in icons)
        IconButton(
          tooltip: action.label,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 48, height: 48),
          onPressed: action.onPressed,
          icon: face(action.icon, action.onPressed != null),
        ),
      if (menu.isNotEmpty)
        SizedBox(
          width: 48,
          height: 48,
          child: PopupMenuButton<int>(
            tooltip: 'Mais opções',
            padding: EdgeInsets.zero,
            position: PopupMenuPosition.under,
            icon: face(Icons.more_vert_rounded, true),
            onSelected: (index) => menu[index].onPressed?.call(),
            itemBuilder: (_) => [
              for (var i = 0; i < menu.length; i++)
                PopupMenuItem<int>(
                  value: i,
                  enabled: menu[i].onPressed != null,
                  child: Row(
                    children: [
                      Icon(menu[i].icon, size: 20),
                      const SizedBox(width: 12),
                      Flexible(child: Text(menu[i].label)),
                    ],
                  ),
                ),
            ],
          ),
        ),
    ];
  }

  /// Nível formulário: barra clara com um fio na cor do ambiente.
  Widget _form(BuildContext context) {
    final theme = Theme.of(context);
    final ambient = AppHeaderTheme.of(context, widget.role);
    final color = theme.colorScheme.onSurface;
    return Material(
      color: theme.colorScheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: MediaQuery.paddingOf(context).top),
          SizedBox(
            height: AppHeaderLevel.form.height,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Row(
                children: [
                  const SizedBox(width: 4),
                  AppBackButton(
                    role: widget.role,
                    onPressed: widget.onBack,
                    color: color,
                    glass: false,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _style(context, 18, FontWeight.w600)
                          .copyWith(color: color),
                    ),
                  ),
                  ..._actionButtons(context, color: color, glass: false),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
          Container(height: 2.5, color: ambient.primary),
        ],
      ),
    );
  }
}

/// Título em uma linha: encolhe até 15 px antes de cortar com reticências.
class _FittedTitle extends StatelessWidget {
  const _FittedTitle(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          final width = painter.width;
          painter.dispose();
          final size = style.fontSize!;
          final fitted = width <= constraints.maxWidth
              ? size
              : math.max(15.0, size * constraints.maxWidth / width - 0.2);
          return Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.copyWith(fontSize: fitted),
          );
        },
      );
}

/// Sobe e aparece uma vez, a partir de [startMs] da entrada.
class _Rise extends StatelessWidget {
  const _Rise({
    required this.animation,
    required this.startMs,
    required this.child,
  });

  final Animation<double> animation;
  final int startMs;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) {
          final ms = animation.value * appHeaderEntrance.inMilliseconds;
          final value = Curves.easeOutCubic
              .transform(((ms - startMs) / 400).clamp(0.0, 1.0));
          return Opacity(
            opacity: value,
            child: Transform.translate(
              offset: Offset(0, 12 * (1 - value)),
              child: child,
            ),
          );
        },
      );
}
