import 'package:flutter/material.dart';

import '../../core/theme/app_animations.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import 'desktop_admin/desktop_admin_kit.dart' show isDesktopAdminWidth;

/// Se a tela de [context] ainda está entrando (a troca não terminou).
/// Folhas e diálogos não contam: só telas.
bool isRouteEntering(BuildContext context) {
  final route = ModalRoute.of(context);
  return route is PageRoute && _entering(route);
}

// No 1º quadro a rota fica fora de cena e a animação se diz completa.
bool _entering(ModalRoute<dynamic> route) =>
    route.offstage || route.animation?.status == AnimationStatus.forward;

/// Se [context] faz parte da entrada da tela: ela ainda está entrando, ou é o
/// primeiro desenho do conteúdo que esperou a troca. Nada disso entra animado.
bool isScreenEntrance(BuildContext context) {
  final scope =
      context.getInheritedWidgetOfExactType<_EntranceScope>()?.entrance;
  return (scope?.firstFrame ?? false) || isRouteEntering(context);
}

class _Entrance {
  bool firstFrame = false;
}

class _EntranceScope extends InheritedWidget {
  const _EntranceScope({required this.entrance, required super.child});

  final _Entrance entrance;

  @override
  bool updateShouldNotify(_EntranceScope oldWidget) => false;
}

/// Mostra [placeholder] enquanto a tela entra e [child] depois que a troca
/// termina, para o conteúdo não ser montado no meio da animação.
///
/// Mostra [child] na hora quando não há troca visível: sem rota, rota que já
/// entrou, folha ou diálogo, "remover animações" e telas largas (desktop).
/// Depois de mostrado, não volta ao [placeholder]. [child] e [placeholder]
/// podem ser slivers.
class AfterRouteTransition extends StatefulWidget {
  const AfterRouteTransition({
    super.key,
    required this.child,
    this.placeholder = const ScreenSkeleton(),
    this.onShown,
  });

  final Widget child;
  final Widget placeholder;

  /// Chamado uma vez, depois do quadro em que [child] passa a aparecer.
  final VoidCallback? onShown;

  @override
  State<AfterRouteTransition> createState() => _AfterRouteTransitionState();
}

class _AfterRouteTransitionState extends State<AfterRouteTransition> {
  final _entrance = _Entrance();
  ModalRoute<dynamic>? _route;
  Animation<double>? _animation;
  bool _shown = false;
  bool _scheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_shown || _animation != null) return;
    final route = ModalRoute.of(context);
    final animation = route?.animation;
    if (route is! PageRoute ||
        animation == null ||
        !_entering(route) ||
        !AppAnimations.shouldAnimate(context) ||
        isDesktopAdminWidth(context)) {
      _shown = true;
      _after(() => widget.onShown?.call());
      return;
    }
    _route = route;
    _animation = animation..addStatusListener(_onStatus);
    // Se a troca já tiver acabado quando a rota voltar à cena, não haverá
    // aviso de mudança: confere depois do 1º quadro.
    _after(() => _onStatus(animation.status));
  }

  void _after(VoidCallback action) {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) action();
      })
      ..ensureVisualUpdate();
  }

  void _onStatus(AnimationStatus status) {
    if (_shown || _scheduled) return;
    if (status != AnimationStatus.completed || _route!.offstage) return;
    _scheduled = true;
    // Um quadro depois: o último passo da troca é desenhado sem peso.
    _after(() {
      _animation?.removeStatusListener(_onStatus);
      setState(() {
        _shown = true;
        _entrance.firstFrame = true;
      });
      _after(() {
        _entrance.firstFrame = false;
        widget.onShown?.call();
      });
    });
  }

  @override
  void dispose() {
    _animation?.removeStatusListener(_onStatus);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _EntranceScope(
        entrance: _entrance,
        // Sempre o mesmo filho: mudanças da rota não remontam a subárvore.
        child: _shown ? widget.child : widget.placeholder,
      );
}

/// Esqueleto leve e parado, mostrado enquanto a tela entra.
class ScreenSkeleton extends StatelessWidget {
  const ScreenSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context)
        .colorScheme
        .surfaceContainerHighest
        .withValues(alpha: 0.6);
    Widget block(double height, double widthFactor) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: FractionallySizedBox(
            widthFactor: widthFactor,
            child: Container(
              height: height,
              decoration: BoxDecoration(
                color: color,
                borderRadius: AppRadius.mdAll,
              ),
            ),
          ),
        );
    // Rolagem travada: cabe em qualquer altura, sem estourar.
    return ExcludeSemantics(
      child: SingleChildScrollView(
        primary: false,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            block(18, 0.55),
            block(88, 1),
            block(88, 1),
            block(88, 1),
          ],
        ),
      ),
    );
  }
}
