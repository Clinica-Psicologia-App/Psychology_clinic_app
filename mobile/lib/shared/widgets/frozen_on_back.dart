import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import 'desktop_admin/desktop_admin_kit.dart' show isDesktopAdminWidth;

/// Durante o "voltar", desenha a tela uma vez e movimenta essa "foto".
///
/// Na volta as duas telas estão completas (a de cima saindo, a de baixo
/// reaparecendo) e, sem isto, as duas seriam redesenhadas a cada quadro por
/// baixo dos esmaecimentos. O movimento é o mesmo; o que anima dentro delas
/// fica parado pelos 300 ms. No avançar nada muda.
///
/// Se a volta é cancelada no meio (a animação inverte), a foto continua até a
/// animação parar numa das pontas; só então a tela volta a ser desenhada ao
/// vivo e a imagem é liberada.
///
/// Só no celular: em telas largas (a partir de 768 px) nenhuma rota muda.
///
/// É o que a troca de tela padrão do Android no Flutter faz; com vídeo nativo
/// (platform view) na tela, ela é desenhada normalmente.
class FrozenOnBack extends StatefulWidget {
  const FrozenOnBack({
    super.key,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
    this.enabled = true,
  });

  /// Entrada e saída da própria tela.
  final Animation<double> animation;

  /// Entrada e saída da tela que está por cima.
  final Animation<double> secondaryAnimation;

  /// Falso quando a rota não admite foto.
  final bool enabled;

  final Widget child;

  @override
  State<FrozenOnBack> createState() => _FrozenOnBackState();
}

class _FrozenOnBackState extends State<FrozenOnBack> {
  final _controller = SnapshotController();
  bool _wide = false;

  // Uma volta em andamento: da própria tela (saindo) ou da de cima (esta
  // voltando a aparecer).
  bool _leaving = false;
  bool _returning = false;

  @override
  void initState() {
    super.initState();
    _listen(widget);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _wide = isDesktopAdminWidth(context);
    _update();
  }

  @override
  void didUpdateWidget(FrozenOnBack old) {
    super.didUpdateWidget(old);
    if (old.animation != widget.animation ||
        old.secondaryAnimation != widget.secondaryAnimation) {
      _unlisten(old);
      _listen(widget);
    }
    _update();
  }

  @override
  void dispose() {
    _unlisten(widget);
    _controller.dispose();
    super.dispose();
  }

  void _listen(FrozenOnBack of) {
    of.animation.addStatusListener(_onStatus);
    of.secondaryAnimation.addStatusListener(_onStatus);
  }

  void _unlisten(FrozenOnBack of) {
    of.animation.removeStatusListener(_onStatus);
    of.secondaryAnimation.removeStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) => _update();

  /// Começa no "reverse" e só termina quando a animação para numa ponta: um
  /// "forward" no meio do caminho (volta cancelada) mantém o que havia.
  static bool _inBack(bool current, AnimationStatus status) => switch (status) {
        AnimationStatus.reverse => true,
        AnimationStatus.forward => current,
        AnimationStatus.completed || AnimationStatus.dismissed => false,
      };

  void _update() {
    _leaving = _inBack(_leaving, widget.animation.status);
    _returning = _inBack(_returning, widget.secondaryAnimation.status);
    _controller.allowSnapshotting =
        widget.enabled && !kIsWeb && !_wide && (_leaving || _returning);
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
        controller: _controller,
        mode: SnapshotMode.permissive,
        autoresize: true,
        child: widget.child,
      );
}
