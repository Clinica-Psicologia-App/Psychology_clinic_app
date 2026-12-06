import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_animations.dart';
import 'constellation/constellation_loading.dart';
import 'constellation/constellation_model.dart';
import 'constellation/constellation_overview.dart';
import 'glass/map_night.dart';

/// Entrada do Mapa mental: a página nasce direto no fundo da constelação e o
/// carregamento é a própria constelação acendendo (laço de pulsos, uma estrela
/// por vez). Quando o dado chega — no mínimo 350 ms depois — o palco real
/// nasce por baixo, com a entrada de 0,9 s (trilhas crescem do centro, orbes
/// nascem sobre as estrelas), e este laço só sai de cena em 350 ms: não há
/// corte nem duas entradas.
///
/// Erro: o laço some em 350 ms, a constelação fica fraca e parada, com
/// mensagem e "Tentar novamente", no mesmo visual. Reduzir movimento: as 9
/// estrelas só respiram em opacidade e a passagem para o mapa é um cruzamento
/// de 0,2 s.
class MapEntryGate<T extends Object> extends StatefulWidget {
  const MapEntryGate({
    super.key,
    required this.async,
    required this.patientView,
    required this.builder,
    required this.onRetry,
  });

  /// O dado do mapa: cada visão entrega o seu (a paciente, só o recorte dela).
  final AsyncValue<T> async;

  /// Paciente: fundo claro (noturno só se o tema do app for escuro).
  final bool patientView;

  /// O mapa de verdade, montado quando o dado chega.
  final Widget Function(BuildContext context, T data) builder;
  final VoidCallback onRetry;

  /// Chaves e textos (testes).
  static const loadingKey = ValueKey('map-entry-loading');
  static const errorKey = ValueKey('map-entry-error');
  static const retryKey = ValueKey('map-entry-retry');
  static const captionKey = ValueKey('map-entry-caption');
  static const errorText = 'Não foi possível carregar o Mapa mental.';
  static const loadingText = 'Carregando o Mapa mental…';
  static const retryText = 'Tentar novamente';

  /// Mínimo de carga antes de transitar (evita piscar) e legenda tardia.
  static const minLoad = Duration(milliseconds: 350);
  static const captionAfter = Duration(milliseconds: 1200);

  @override
  State<MapEntryGate<T>> createState() => _MapEntryGateState<T>();
}

enum _Phase { loading, error, exiting, done }

class _MapEntryGateState<T extends Object> extends State<MapEntryGate<T>>
    with TickerProviderStateMixin {
  final _tl = ValueNotifier<double>(0); // ms desde o início da carga
  late final AnimationController _exit; // saída do laço (350 ms / 200 ms)
  late final AnimationController _err; // laço sai no erro (350 ms)
  late final AnimationController _pulse; // respiração do ícone (1 s × 2 = 2 s)
  late final Ticker _ticker;
  Timer? _minTimer;

  _Phase _phase = _Phase.loading;
  bool _booted = false;
  bool _reduce = false;
  bool _retryPending = false;

  /// Dado que disparou a saída: o palco se desenha a partir dele até a saída
  /// terminar, mesmo que o provider mude no meio.
  T? _snap;

  @override
  void initState() {
    super.initState();
    _exit = AnimationController(vsync: this)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) {
          _ticker.stop();
          _pulse.stop(); // overlay sumiu; ícone não anima mais
          setState(() => _phase = _Phase.done);
        }
      });
    _err = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 350))
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed && _phase == _Phase.error) {
          _ticker.stop(); // constelação fraca, parada
        }
      });
    _pulse = AnimationController(
        vsync: this, duration: const Duration(seconds: 1));
    _ticker = createTicker((d) => _tl.value = d.inMicroseconds / 1000);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = !AppAnimations.shouldAnimate(context);
    if (_reduce) {
      _pulse.stop();
      _pulse.value = 0;
    } else if (!_pulse.isAnimating && _phase != _Phase.done) {
      _pulse.repeat(reverse: true);
    }
    if (!_booted) {
      _booted = true;
      if (widget.async.valueOrNull != null) {
        // Dado já à mão (sem carga): direto ao mapa, que faz a própria entrada.
        _phase = _Phase.done;
      } else {
        _ticker.start();
        if (!widget.async.isLoading && widget.async.hasError) {
          _toError(notify: false);
        }
      }
    }
  }

  @override
  void didUpdateWidget(MapEntryGate<T> old) {
    super.didUpdateWidget(old);
    if (_phase == _Phase.exiting && widget.async.valueOrNull == null) {
      _cancelExit();
      return;
    }
    _sync();
  }

  @override
  void dispose() {
    _minTimer?.cancel();
    _ticker.dispose();
    _exit.dispose();
    _err.dispose();
    _pulse.dispose();
    _tl.dispose();
    super.dispose();
  }

  void _sync() {
    final a = widget.async;
    if (_phase == _Phase.exiting || _phase == _Phase.done) return;
    if (a.valueOrNull != null) {
      if (_minTimer?.isActive ?? false) return;
      final wait = MapEntryGate.minLoad.inMilliseconds - _tl.value;
      if (_phase == _Phase.error || wait <= 0) {
        _startExit();
      } else {
        _minTimer = Timer(Duration(milliseconds: wait.ceil()), () {
          if (!mounted) return;
          widget.async.valueOrNull != null ? _startExit() : _sync();
        });
      }
      return;
    }
    if (a.isLoading) {
      _retryPending = false;
      if (_phase == _Phase.error) _restart();
      return;
    }
    if (a.hasError && !_retryPending && _phase == _Phase.loading) _toError();
  }

  /// O dado sumiu no meio da saída: cancela e vai ao estado correspondente
  /// (sem quadro vazio).
  void _cancelExit() {
    _exit.stop();
    _exit.value = 0;
    _snap = null;
    final a = widget.async;
    if (a.isLoading) {
      _retryPending = false;
      _restart();
    } else {
      _retryPending = false;
      _err.value = 0;
      _toError();
    }
  }

  void _startExit() {
    if (_phase == _Phase.exiting || _phase == _Phase.done) return;
    _snap = widget.async.valueOrNull;
    if (_snap == null) return;
    _exit.duration = Duration(milliseconds: _reduce ? 200 : 350);
    if (!_ticker.isActive) _ticker.start();
    setState(() => _phase = _Phase.exiting);
    _exit.forward(from: 0);
  }

  void _toError({bool notify = true}) {
    _minTimer?.cancel();
    _pulse.stop(); // ícone parado no erro, igual às estrelas
    _err.duration = Duration(milliseconds: _reduce ? 200 : 350);
    if (notify) {
      setState(() => _phase = _Phase.error);
    } else {
      _phase = _Phase.error;
    }
    _err.forward(from: 0);
  }

  void _restart() {
    _err.value = 0;
    _tl.value = 0;
    setState(() => _phase = _Phase.loading);
    _ticker
      ..stop()
      ..start();
    if (!_reduce && !_pulse.isAnimating) _pulse.repeat(reverse: true);
  }

  void _retry() {
    _retryPending = true;
    widget.onRetry();
    _restart();
  }

  @override
  Widget build(BuildContext context) {
    final show = _phase != _Phase.done;
    // O mapa só é montado quando o dado chega: a entrada dele começa aqui.
    final data = _phase == _Phase.exiting
        ? _snap
        : (widget.async.valueOrNull ?? (_phase == _Phase.done ? _snap : null));
    if (_phase == _Phase.done && data != null) _snap = data;
    final body = (_phase == _Phase.exiting || _phase == _Phase.done) &&
            data != null
        ? KeyedSubtree(
            key: const ValueKey('map-body'),
            child: IgnorePointer(
              ignoring: _phase == _Phase.exiting,
              child: widget.builder(context, data),
            ),
          )
        : null;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (body != null) body,
        if (show) _overlay(context),
      ],
    );
  }

  Widget _overlay(BuildContext context) {
    final palette = MapLook.resolve(context, patient: widget.patientView);
    final dark = palette.dark;
    final ink = dark ? kMapInkDark : const Color(0xFF0D1B3D);
    final inset = MediaQuery.paddingOf(context).top;
    final width = MediaQuery.sizeOf(context).width;
    final cy = kConstellationCenterY + inset;
    // Centro visual real da constelação (coincide com o ponto central pintado).
    final visualCy = layoutOverview(
      width: width,
      screenHeight: MediaQuery.sizeOf(context).height,
      headerBottom: inset + (widget.patientView ? 114 : 148),
      hudHeight: widget.patientView ? 74 : 92,
      bottomInset: MediaQuery.paddingOf(context).bottom,
      textScale: MediaQuery.textScalerOf(context).scale(10) / 10,
      nodes: {
        for (final slot in kConstellationSlots)
          slot.id: const OverviewNodeBox(radius: 31, label: Size(72, 26)),
      },
    ).cy;
    final colors = palette.gradient;
    final error = _phase == _Phase.error;
    final exiting = _phase == _Phase.exiting;

    return Positioned.fill(
      key: const ValueKey('map-overlay'),
      child: IgnorePointer(
        ignoring: exiting,
        child: AnimatedBuilder(
          animation: _exit,
          builder: (context, child) =>
              Opacity(opacity: (1 - _exit.value).clamp(0.0, 1.0), child: child),
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: colors,
                    stops: const [0, .55, 1],
                  ),
                ),
              ),
              ExcludeSemantics(
                child: RepaintBoundary(
                  child: CustomPaint(
                    key: MapEntryGate.loadingKey,
                    painter: ConstellationLoadingPainter(
                      clock: _tl,
                      erro: _err,
                      scale: constellationHomeScale(width),
                      cy: cy,
                      patient: widget.patientView,
                      dark: dark,
                      reduce: _reduce,
                    ),
                    size: Size.infinite,
                  ),
                ),
              ),
              // Ícone do EsquemaCore sobre a constelação — decorativo.
              Positioned(
                top: visualCy - 32,
                left: 0,
                right: 0,
                height: 64,
                child: ExcludeSemantics(
                  child: Center(
                    child: AnimatedBuilder(
                      animation: _pulse,
                      builder: (context, child) => Transform.scale(
                        scale: _reduce ? 1.0 : 1.0 + _pulse.value * 0.04,
                        child: child,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: .22),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.asset(
                            'assets/branding/esquema_core_icon.png',
                            width: 64,
                            height: 64,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Voltar e o sobretítulo existem desde o primeiro quadro.
              Positioned(
                left: 14,
                top: inset + 10,
                right: 14,
                child: Row(
                  children: [
                    Semantics(
                      button: true,
                      label: 'Voltar',
                      excludeSemantics: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.of(context).maybePop(),
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color: dark
                                ? Colors.white.withValues(alpha: .10)
                                : const Color(0xFF0D1B3D)
                                    .withValues(alpha: .06),
                          ),
                          child: Icon(Icons.arrow_back_ios_new_rounded,
                              size: 20, color: ink),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Mesma altura do bloco do cabeçalho real (sobretítulo +
                    // nome), para o sobretítulo não pular na passagem.
                    Column(
                      children: [
                        Text(
                          'MAPA MENTAL',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w700,
                            color: ink.withValues(alpha: .7),
                          ),
                        ),
                        const SizedBox(height: 17 * 1.2),
                      ],
                    ),
                  ],
                ),
              ),
              if (!error)
                Positioned(
                  left: 24,
                  right: 24,
                  top: cy + 276,
                  child: Semantics(
                    label: 'Carregando o mapa mental',
                    liveRegion: true,
                    excludeSemantics: true,
                    child: ValueListenableBuilder<double>(
                      valueListenable: _tl,
                      builder: (context, ms, _) => AnimatedOpacity(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut,
                        opacity: !exiting &&
                                ms >
                                    MapEntryGate.captionAfter.inMilliseconds
                            ? .72
                            : 0,
                        child: Text(
                          MapEntryGate.loadingText,
                          key: MapEntryGate.captionKey,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            letterSpacing: .1,
                            color: ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 24,
                right: 24,
                top: cy + 236,
                child: AnimatedSwitcher(
                  duration: Duration(milliseconds: _reduce ? 0 : 250),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: _reduce
                        ? child
                        : SlideTransition(
                            position: Tween(
                                    begin: const Offset(0, .08),
                                    end: Offset.zero)
                                .chain(CurveTween(curve: Curves.easeOutCubic))
                                .animate(anim),
                            child: child,
                          ),
                  ),
                  child: error
                      ? _ErrorCard(
                          key: MapEntryGate.errorKey,
                          ink: ink,
                          onRetry: _retry,
                        )
                      : const SizedBox.shrink(key: ValueKey('no-error')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({super.key, required this.ink, required this.onRetry});

  final Color ink;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            MapEntryGate.errorText,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.35,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Semantics(
          button: true,
          label: MapEntryGate.retryText,
          excludeSemantics: true,
          child: GestureDetector(
            key: MapEntryGate.retryKey,
            behavior: HitTestBehavior.opaque,
            onTap: onRetry,
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: const LinearGradient(colors: kMapPillGradient),
              ),
              child: const Text(
                MapEntryGate.retryText,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
