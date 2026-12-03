import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../../../core/theme/app_animations.dart';
import '../../../../profile/domain/avatar_config.dart';
import '../../../../profile/domain/avatar_type.dart';
import '../../../../profile/domain/profile_role.dart';
import '../../../../profile/presentation/widgets/user_avatar.dart';
import '../../../domain/mental_case_map.dart';
import '../../mental_map_node_state.dart';
import '../mental_map_formulation_widgets.dart' show MentalMapFormulationTab;
import '../glass/map_night.dart' show MapLayerPill;
import '../mental_map_widgets.dart' show MentalMapHubNodeData;
import 'constellation_model.dart';
import 'constellation_painter.dart';

/// Selo do cabeçalho do palco (ex.: "4 questionário(s)").
class ConstellationBadge {
  const ConstellationBadge(this.label);
  final String label;
}

const double _worldHalf = 1000; // o mundo é um Stack de 2000 × 2000
const double _focusZoom = 1.6;
const double _focusCenterY = 205;
const double _fillMaxHeight = 1400;

/// Palco do Mapa mental: constelação em tela cheia com os 9 nós em camadas
/// (= abas Núcleo / História / Plano), câmera (pan, pinça, duplo toque,
/// botões), foco num nó, estado vazio "por acender" e reduzir movimento.
///
/// Escuro para a psicóloga; claro para a paciente. Só apresenta: os dados, os
/// textos e as rotas vêm dos mesmos [MentalMapHubNodeData] de antes.
class MentalMapConstellationStage extends StatefulWidget {
  const MentalMapConstellationStage({
    super.key,
    required this.center,
    required this.nodes,
    required this.patientView,
    required this.title,
    required this.badges,
    required this.layer,
    required this.onLayerChanged,
    this.onBack,
    this.fillViewport = false,
  });

  final MentalCaseMapCenter center;
  final List<MentalMapHubNodeData> nodes;

  /// Visão da paciente: tema claro, cores da marca, sem severidade no mapa.
  final bool patientView;
  final String title;
  final List<ConstellationBadge> badges;
  final MentalMapFormulationTab? layer;
  final ValueChanged<MentalMapFormulationTab?> onLayerChanged;
  final VoidCallback? onBack;

  /// Abertura sem a seção clara à vista: o palco ocupa no mínimo a altura da
  /// tela (inclusive sob a barra de gestos) e ganha a setinha "Ver mais
  /// conteúdo". Em tela baixa ou letra grande vale a altura de sempre.
  final bool fillViewport;

  /// Só para testes: estado interno do último palco montado.
  @visibleForTesting
  static ConstellationStageProbe? debugProbe;

  @override
  State<MentalMapConstellationStage> createState() =>
      _MentalMapConstellationStageState();
}

/// Chaves e rótulo da setinha de rolagem (testes e leitor de tela).
const kStageScrollHintKey = ValueKey('map-stage-scroll-hint');
const kStageScrollHintLabel = 'Ver mais conteúdo';

/// Leitura (só em teste) do que está em curso no palco.
@visibleForTesting
class ConstellationStageProbe {
  ConstellationStageProbe._(this._s);
  final _MentalMapConstellationStageState _s;

  bool get cameraAnimating => _s._camCtrl.isAnimating;
  bool get rippleAnimating => _s._ripple.isAnimating;
  bool get entranceAnimating => _s._entrance.isAnimating;
  bool get clockRunning => _s._ticker.isTicking && !_s._ticker.muted;
  double get cameraScale => _s._camN.value.s;
  ConstellationGeometryCache get cache => _s._geometry;
}

class _MentalMapConstellationStageState
    extends State<MentalMapConstellationStage> with TickerProviderStateMixin {
  final _camN = ValueNotifier(const ConstellationCamera(0, 0, 1, 360));
  final _clock = ValueNotifier<double>(0);
  final _geometry = ConstellationGeometryCache();
  late final AnimationController _entrance;
  late final AnimationController _ripple;
  late final AnimationController _camCtrl;
  late final AnimationController _ambient; // nebulosa + respiração do centro
  late final Ticker _ticker;

  ConstellationCamera _camFrom = const ConstellationCamera(0, 0, 1, 360);
  ConstellationCamera _camTo = const ConstellationCamera(0, 0, 1, 360);

  String? _focus;
  bool _reduce = false;
  bool _offscreen = false;
  bool _started = false;
  double _width = 412;
  double _inset = 0;
  double _lastInset = -1;
  bool _camInit = false;
  ScrollPosition? _scroll;
  bool _hintVisible = true;
  double _stageHeight = 0;

  final Map<int, Offset> _pointers = {};
  double? _pinchStartDist;
  double _pinchStartScale = 1;
  Offset _doubleTapAt = Offset.zero;

  bool get _dark =>
      !widget.patientView || Theme.of(context).brightness == Brightness.dark;
  double get _homeScale => constellationHomeScale(_width);
  double get _cy0 => kConstellationCenterY + _inset;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900));
    _ripple = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _camCtrl = AnimationController(vsync: this)
      ..addListener(_onCamTick)
      ..addStatusListener((st) {
        // ao terminar, reavalia se o arrasto do palco deve valer (zoom > inicial)
        if (st == AnimationStatus.completed && mounted) setState(() {});
      });
    _ambient = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 4200));
    _ticker = createTicker((d) => _clock.value = d.inMicroseconds / 1e6);
    MentalMapConstellationStage.debugProbe = ConstellationStageProbe._(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = !AppAnimations.shouldAnimate(context);
    final pos = Scrollable.maybeOf(context)?.position;
    if (pos != _scroll) {
      _scroll?.removeListener(_onScroll);
      _scroll = pos;
      _scroll?.addListener(_onScroll);
    }
    if (!_started) {
      _started = true;
      _reduce = reduce;
      if (reduce) {
        _entrance.value = 1;
      } else {
        _entrance.forward();
      }
    } else if (reduce != _reduce) {
      _reduce = reduce;
      if (reduce) {
        _entrance.value = 1;
        // Ainda dentro do build: o assentamento da câmera e da onda vai para
        // o fim do quadro (notificar agora marcaria widgets para reconstruir
        // durante a construção).
        WidgetsBinding.instance.addPostFrameCallback((_) => _settleMotion());
      }
    }
    _syncActivity();
  }

  @override
  void didUpdateWidget(MentalMapConstellationStage old) {
    super.didUpdateWidget(old);
    if (old.layer != widget.layer && _focus == null) _goHome();
  }

  @override
  void dispose() {
    if (MentalMapConstellationStage.debugProbe?._s == this) {
      MentalMapConstellationStage.debugProbe = null;
    }
    _scroll?.removeListener(_onScroll);
    _ticker.dispose();
    _entrance.dispose();
    _ripple.dispose();
    _camCtrl.dispose();
    _ambient.dispose();
    _camN.dispose();
    _clock.dispose();
    super.dispose();
  }

  /// "Reduzir movimento" ligado no meio de uma animação: leva câmera, onda e
  /// entrada direto ao estado final (as partículas passam a pontos fixos pelo
  /// próprio painter, que recebe reduceMotion).
  void _settleMotion() {
    if (!mounted || !_reduce) return;
    if (_camCtrl.isAnimating) {
      _camCtrl.stop();
      _camN.value = _camTo;
    }
    _ripple
      ..stop()
      ..value = 0;
    _entrance.value = 1;
    setState(() {});
  }

  // ---- atividade (relógio, nebulosa) ------------------------------------
  void _onScroll() {
    final hint = (_scroll?.pixels ?? 0) < 8;
    if (hint != _hintVisible && mounted) setState(() => _hintVisible = hint);
    final off = (_scroll?.pixels ?? 0) > kConstellationMapHeight + _inset - 40;
    if (off != _offscreen) {
      _offscreen = off;
      _syncActivity();
    }
  }

  /// O relógio (partículas, estrelas, halos) e a nebulosa só correm com a tela
  /// do palco visível e sem "reduzir movimento".
  void _syncActivity() {
    final run = !_reduce && !_offscreen;
    if (run) {
      if (!_ticker.isActive) _ticker.start();
      _ticker.muted = false;
      if (!_ambient.isAnimating) _ambient.repeat(reverse: true);
    } else {
      if (_ticker.isActive) _ticker.muted = true;
      _ambient.stop();
    }
  }

  /// Setinha: rola até a seção clara, logo abaixo do palco.
  void _scrollToContent() {
    final pos = _scroll;
    if (pos == null) return;
    // Pára um inset de status antes: o título da seção clara fica abaixo do
    // relógio; no recuo do topo só aparece o fundo escuro do palco.
    final top = MediaQuery.paddingOf(context).top;
    final to = (_stageHeight - top).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if (_reduce) {
      pos.jumpTo(to.toDouble());
    } else {
      pos.animateTo(to.toDouble(),
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic);
    }
  }

  // ---- câmera ------------------------------------------------------------
  void _onCamTick() {
    _camN.value = ConstellationCamera.lerp(
      _camFrom,
      _camTo,
      Curves.easeInOutCubic.transform(_camCtrl.value),
    );
  }

  void _goTo(ConstellationCamera target, {int ms = 420}) {
    if (_reduce) {
      _camCtrl.stop();
      _camN.value = target;
      return;
    }
    _camFrom = _camN.value;
    _camTo = target;
    _camCtrl.duration = Duration(milliseconds: ms);
    _camCtrl.forward(from: 0);
  }

  ConstellationCamera get _homeCamera => widget.layer == null
      ? ConstellationCamera(0, 0, _homeScale, _cy0)
      : constellationLayerCamera(widget.layer!, _width, _cy0);

  void _goHome() => _goTo(_homeCamera);

  bool get _panEnabled => _focus != null || _camN.value.s > _homeScale + .05;

  void _zoomBy(double f, [Offset? at]) {
    final cam = _camN.value;
    final px = at?.dx ?? _width / 2;
    final py = at?.dy ?? cam.cy;
    final s2 = (cam.s * f).clamp(.7, 2.6).toDouble();
    final wx = cam.x + (px - _width / 2) / cam.s;
    final wy = cam.y + (py - cam.cy) / cam.s;
    _goTo(
      ConstellationCamera(
        (wx - (px - _width / 2) / s2).clamp(-220.0, 220.0).toDouble(),
        (wy - (py - cam.cy) / s2).clamp(-240.0, 240.0).toDouble(),
        s2,
        cam.cy,
      ),
      ms: 250,
    );
    setState(() {});
  }

  void _recenter() {
    widget.onLayerChanged(null);
    _goTo(ConstellationCamera(0, 0, _homeScale, _cy0));
  }

  // ---- gestos ------------------------------------------------------------
  void _pointerDown(PointerDownEvent e) {
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 2) {
      final pts = _pointers.values.toList();
      _pinchStartDist = (pts[0] - pts[1]).distance;
      _pinchStartScale = _camN.value.s;
      _camCtrl.stop();
    }
  }

  void _pointerMove(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 2 &&
        _pinchStartDist != null &&
        _pinchStartDist! > 0) {
      final pts = _pointers.values.toList();
      final cam = _camN.value;
      final ratio = (pts[0] - pts[1]).distance / _pinchStartDist!;
      _camN.value = ConstellationCamera(
        cam.x,
        cam.y,
        (_pinchStartScale * ratio).clamp(.7, 2.6).toDouble(),
        cam.cy,
      );
    }
  }

  void _pointerUp(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.length < 2) _pinchStartDist = null;
    if (mounted) setState(() {});
  }

  void _pan(DragUpdateDetails d) {
    if (_pointers.length >= 2) return;
    _camCtrl.stop();
    final cam = _camN.value;
    _camN.value = ConstellationCamera(
      (cam.x - d.delta.dx / cam.s).clamp(-220.0, 220.0).toDouble(),
      (cam.y - d.delta.dy / cam.s).clamp(-240.0, 240.0).toDouble(),
      cam.s,
      cam.cy,
    );
  }

  // ---- foco num nó -------------------------------------------------------
  Future<void> _openNode(MentalMapHubNodeData node) async {
    final slot = constellationSlotFor(node.id);
    if (slot == null) return;
    setState(() => _focus = node.id);
    if (!_reduce) _ripple.forward(from: 0);
    Scrollable.ensureVisible(
      context,
      duration: _reduce ? Duration.zero : const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
    final o = slot.offset;
    _goTo(ConstellationCamera(
        o.dx, o.dy + 10, _focusZoom, _focusCenterY + _inset));
    final open = node.openDetail;
    if (open != null) {
      await open();
    } else {
      node.onTap?.call();
      return;
    }
    if (!mounted) return;
    setState(() => _focus = null);
    _goHome();
  }

  // ---- construção --------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    _inset = MediaQuery.paddingOf(context).top;
    final dark = _dark;
    final patient = widget.patientView;
    // Espaço próprio do bloco de baixo (nome, resumo e camadas): os nós ficam
    // onde estão e o bloco ganha altura com o texto grande, em vez de subir
    // por cima deles.
    final textScale = MediaQuery.textScalerOf(context).scale(10) / 10;
    final hudRoom = 56 + 300 * (textScale - 1).clamp(0.0, 1.0);
    final baseHeight = kConstellationMapHeight + _inset + hudRoom;
    // Abertura da psicóloga: o palco cobre a tela toda (até o teto). A faixa de
    // baixo (setinha + barra de gestos) empurra o HUD para cima pelo mesmo tanto
    // que aumenta o palco, então o HUD nunca chega aos nós. Tudo é medido a
    // partir da base do próprio palco.
    final fill = widget.fillViewport;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final screenH = MediaQuery.sizeOf(context).height;
    const hintBand = 56.0; // 48 da setinha + 8 de respiro
    final extra = fill ? hintBand + bottomInset - 36 : 0.0;
    final height = fill
        ? math.max(baseHeight + extra, math.min(screenH, _fillMaxHeight))
        : baseHeight;
    _stageHeight = height;
    // A setinha só existe quando a base do palco coincide com a base da tela
    // (ela fica logo acima da barra de gestos). Tela baixa, letra grande ou
    // tela mais alta que o teto: sem setinha, o HUD continua na base do palco.
    final showHint = fill && (height - screenH).abs() <= .5;
    final hintBottom = bottomInset;
    final hudBottom = fill ? hintBand + bottomInset : 36.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final geometryChanged = w != _width || _inset != _lastInset;
        _width = w;
        _lastInset = _inset;
        if (!_camInit) {
          // primeiro layout: câmera inicial sem notificar (ninguém ouve ainda)
          _camInit = true;
          _camN.value = _homeCamera;
        } else if (geometryChanged && _focus == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _camN.value = _homeCamera;
          });
        }

        final paintNodes = <ConstellationPaintNode>[];
        final nodeById = {for (final n in widget.nodes) n.id: n};
        var i = 0;
        for (final slot in kConstellationSlots) {
          final n = nodeById[slot.id];
          if (n == null) continue;
          paintNodes.add(ConstellationPaintNode(
            id: slot.id,
            layer: slot.layer,
            offset: slot.offset,
            style: constellationNodeStyle(n, index: i, patient: patient),
            items: n.items.length,
            index: i,
          ));
          i++;
        }
        final empty = paintNodes.every((n) => !n.style.active);
        final active = paintNodes.where((n) => n.style.active).length;
        final summary = active == 1 ? '1 área ativa' : '$active áreas ativas';

        return GestureDetector(
          child: RawGestureDetector(
            // Só arrasta a câmera com zoom ou foco. O limiar é o mesmo da
            // rolagem da página (e o palco é o filho mais fundo), então o
            // arrasto vence a rolagem quando está ligado.
            gestures: _panEnabled
                ? {
                    PanGestureRecognizer: GestureRecognizerFactoryWithHandlers<
                        PanGestureRecognizer>(
                      () => PanGestureRecognizer(),
                      (r) {
                        r
                          ..gestureSettings =
                              const DeviceGestureSettings(touchSlop: 9)
                          ..onUpdate = _pan;
                      },
                    ),
                  }
                : const <Type, GestureRecognizerFactory>{},
            child: Listener(
              onPointerDown: _pointerDown,
              onPointerMove: _pointerMove,
              onPointerUp: _pointerUp,
              onPointerCancel: _pointerUp,
              child: SizedBox(
                height: height,
                width: w,
                child: ClipRect(
                  child: Stack(
                    children: [
                      Positioned.fill(
                          child: _Backdrop(dark: dark, ambient: _ambient)),
                      // Duplo toque só no fundo: um detector de duplo toque num
                      // ancestral atrasaria em 300 ms o toque dos nós e botões.
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onDoubleTapDown: (d) =>
                              _doubleTapAt = d.localPosition,
                          onDoubleTap: () => _zoomBy(1.5, _doubleTapAt),
                          child: ExcludeSemantics(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: ConstellationPainter(
                                  camera: _camN,
                                  clock: _clock,
                                  entrance: _entrance,
                                  ripple: _ripple,
                                  nodes: paintNodes,
                                  focusId: _focus,
                                  layer: widget.layer,
                                  patient: patient,
                                  dark: dark,
                                  empty: empty,
                                  reduceMotion: _reduce,
                                  cache: _geometry,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: ValueListenableBuilder<ConstellationCamera>(
                          valueListenable: _camN,
                          builder: (context, cam, _) => _World(
                            width: w,
                            camera: cam,
                            entrance: _entrance,
                            ambient: _ambient,
                            center: widget.center,
                            empty: empty,
                            dark: dark,
                            patient: patient,
                            focus: _focus,
                            layer: widget.layer,
                            nodes: widget.nodes,
                            paintNodes: paintNodes,
                            onRecenter: _recenter,
                            onNode: _openNode,
                          ),
                        ),
                      ),
                      _Header(
                        inset: _inset,
                        dark: dark,
                        patient: patient,
                        title: widget.title,
                        initials: widget.center.initials,
                        badges: widget.badges,
                        onBack: widget.onBack,
                        reduce: _reduce,
                      ),
                      Positioned(
                        left: 14,
                        right: 172,
                        top: 106 + _inset,
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 220),
                          opacity: _focus == null ? 1 : 0,
                          child: _TitleBlock(dark: dark),
                        ),
                      ),
                      Positioned(
                        right: 10,
                        top: 100 + _inset,
                        child: _ZoomButtons(
                          dark: dark,
                          onIn: () => _zoomBy(1.35),
                          onOut: () => _zoomBy(1 / 1.35),
                          onHome: _recenter,
                        ),
                      ),
                      // Véu atrás do HUD: com zoom por camada os nós passam por
                      // baixo do texto, que precisa continuar legível.
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 190,
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 220),
                            opacity: _focus == null ? 1 : 0,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    (dark
                                            ? const Color(0xFF0D1B3D)
                                            : const Color(0xFFF0F9FF))
                                        .withValues(alpha: 0),
                                    (dark
                                            ? const Color(0xFF0D1B3D)
                                            : const Color(0xFFF0F9FF))
                                        .withValues(alpha: .88),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 12,
                        right: 12,
                        // 22 px a mais: a folha de conteúdo sobe sobre o palco
                        bottom: hudBottom,
                        child: IgnorePointer(
                          ignoring: _focus != null,
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 220),
                            opacity: _focus == null ? 1 : 0,
                            child: _Hud(
                              dark: dark,
                              patientName: widget.center.patientName,
                              summary: summary,
                              stat: [
                                widget.center.activeProblemsLabel,
                                widget.center.activeGoalsLabel,
                                widget.center.lastCheckInLabel,
                              ].join(' · '),
                              layer: widget.layer,
                              onLayer: (l) {
                                widget.onLayerChanged(
                                    l == widget.layer ? null : l);
                              },
                            ),
                          ),
                        ),
                      ),
                      if (showHint)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: hintBottom,
                          child: Center(
                            child: _ScrollHint(
                              dark: dark,
                              visible: _hintVisible && _focus == null,
                              reduce: _reduce,
                              onTap: _scrollToContent,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Setinha discreta na base do palco: indica que há mais conteúdo abaixo.
class _ScrollHint extends StatelessWidget {
  const _ScrollHint({
    required this.dark,
    required this.visible,
    required this.reduce,
    required this.onTap,
  });

  final bool dark;
  final bool visible;
  final bool reduce;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = dark ? Colors.white : const Color(0xFF0D1B3D);
    return ExcludeSemantics(
      excluding: !visible,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          duration: Duration(milliseconds: reduce ? 0 : 200),
          opacity: visible ? 1 : 0,
          child: Semantics(
            button: true,
            label: kStageScrollHintLabel,
            onTap: onTap,
            excludeSemantics: true,
            child: GestureDetector(
              key: kStageScrollHintKey,
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 30,
                  color: ink.withValues(alpha: .6),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Fundo: gradiente + nebulosa lenta (só transform, em camada própria)
// =============================================================================

class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.dark, required this.ambient});

  final bool dark;
  final Animation<double> ambient;

  @override
  Widget build(BuildContext context) {
    final base = dark
        ? const [Color(0xFF0D1B3D), Color(0xFF1A2130), Color(0xFF0D1B3D)]
        : const [Color(0xFFFFFFFF), Color(0xFFF0F9FF), Color(0xFFEFF6FF)];
    final a = dark ? 1.0 : .5;
    Widget glow(Alignment al, Color c, double alpha) => Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: al,
                radius: .6,
                colors: [
                  c.withValues(alpha: alpha * a),
                  c.withValues(alpha: 0)
                ],
              ),
            ),
          ),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: base,
          stops: const [0, .55, 1],
        ),
      ),
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: ambient,
            builder: (context, child) {
              final k = ambient.value;
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..translateByDouble(12 * k, -12 * k, 0, 1)
                  ..scaleByDouble(1 + .08 * k, 1 + .08 * k, 1, 1),
                child: child,
              );
            },
            child: Stack(
              children: [
                glow(Alignment.center, const Color(0xFF7B5CF6), .30),
                glow(const Alignment(-.56, -.56), const Color(0xFF00B2A9), .20),
                glow(const Alignment(.64, .56), const Color(0xFF3B82F6), .20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Mundo: centro + nós (widgets) sob a matriz da câmera
// =============================================================================

class _World extends StatelessWidget {
  const _World({
    required this.width,
    required this.camera,
    required this.entrance,
    required this.ambient,
    required this.center,
    required this.empty,
    required this.dark,
    required this.patient,
    required this.focus,
    required this.layer,
    required this.nodes,
    required this.paintNodes,
    required this.onRecenter,
    required this.onNode,
  });

  final double width;
  final ConstellationCamera camera;
  final Animation<double> entrance;
  final Animation<double> ambient;
  final MentalCaseMapCenter center;
  final bool empty;
  final bool dark;
  final bool patient;
  final String? focus;
  final MentalMapFormulationTab? layer;
  final List<MentalMapHubNodeData> nodes;
  final List<ConstellationPaintNode> paintNodes;
  final VoidCallback onRecenter;
  final ValueChanged<MentalMapHubNodeData> onNode;

  @override
  Widget build(BuildContext context) {
    final byId = {for (final n in nodes) n.id: n};
    final s = camera.s;
    final matrix = Matrix4.identity()
      ..translateByDouble(width / 2 - camera.x * s - _worldHalf * s,
          camera.cy - camera.y * s - _worldHalf * s, 0, 1)
      ..scaleByDouble(s, s, 1, 1);
    return ClipRect(
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: 0,
        minHeight: 0,
        maxWidth: _worldHalf * 2,
        maxHeight: _worldHalf * 2,
        child: Transform(
          transform: matrix,
          child: SizedBox(
            width: _worldHalf * 2,
            height: _worldHalf * 2,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: _worldHalf - 38,
                  top: _worldHalf - 38,
                  width: 76,
                  height: 76,
                  child: _Center(
                    center: center,
                    entrance: entrance,
                    ambient: ambient,
                    empty: empty,
                    dim: focus != null,
                    onTap: onRecenter,
                  ),
                ),
                for (final pn in paintNodes)
                  if (byId[pn.id] case final n?)
                    Positioned(
                      left: _worldHalf + pn.offset.dx - 47,
                      top: _worldHalf + pn.offset.dy - 32,
                      width: 94,
                      height: 64,
                      child: _NodeView(
                        data: n,
                        style: pn.style,
                        index: pn.order,
                        entrance: entrance,
                        dark: dark,
                        patient: patient,
                        labelDx: constellationSlotFor(pn.id)?.labelDx ?? 0,
                        focused: focus == pn.id,
                        dim: (focus != null && focus != pn.id) ||
                            (layer != null && layer != pn.layer),
                        onTap: () => onNode(n),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Center extends StatelessWidget {
  const _Center({
    required this.center,
    required this.entrance,
    required this.ambient,
    required this.empty,
    required this.dim,
    required this.onTap,
  });

  final MentalCaseMapCenter center;
  final Animation<double> entrance;
  final Animation<double> ambient;
  final bool empty;
  final bool dim;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: entrance,
      builder: (context, child) {
        final p = Curves.easeOutBack
            .transform((entrance.value * 900 / 350).clamp(0.0, 1.0));
        return Opacity(
          opacity: (p * 2).clamp(0.0, 1.0),
          child: Transform.scale(
              scale: (4 / 38 + (1 - 4 / 38) * p).clamp(0.0, 1.3), child: child),
        );
      },
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 250),
        opacity: dim ? .5 : 1,
        child: Semantics(
          button: true,
          label: 'Paciente ${center.patientName}: recentralizar',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                if (!empty)
                  Positioned(
                    left: -8,
                    right: -8,
                    top: -8,
                    bottom: -8,
                    child: ExcludeSemantics(
                      child: RepaintBoundary(
                        child: ScaleTransition(
                          scale: Tween(begin: .9, end: 1.25).animate(ambient),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(colors: [
                                const Color(0xFF7B5CF6).withValues(alpha: .45),
                                const Color(0xFF7B5CF6).withValues(alpha: 0),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: empty
                        ? null
                        : const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFF00B2A9),
                              Color(0xFF3B82F6),
                              Color(0xFF7B5CF6),
                            ],
                          ),
                    color: empty ? Colors.white.withValues(alpha: .06) : null,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: empty ? .4 : .35),
                      width: 2,
                    ),
                    boxShadow: empty
                        ? null
                        : [
                            BoxShadow(
                              color:
                                  const Color(0xFF3B82F6).withValues(alpha: .6),
                              blurRadius: 28,
                            ),
                          ],
                  ),
                  child: SizedBox(
                    width: 76,
                    height: 76,
                    child: Center(
                      child: ClipOval(
                        child: UserAvatar.parts(
                          fullName: center.patientName,
                          initials: center.initials,
                          role: ProfileRole.patient,
                          avatarType: _avatarType(center.avatarType),
                          photoUrl: center.photoUrl,
                          avatarConfig:
                              AvatarConfig.fromJson(center.avatarConfig),
                          size: 68,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

AvatarType _avatarType(MentalCaseMapAvatarType t) => switch (t) {
      MentalCaseMapAvatarType.photo => AvatarType.photo,
      MentalCaseMapAvatarType.custom => AvatarType.custom,
      MentalCaseMapAvatarType.initials => AvatarType.initials,
    };

// =============================================================================
// Nó (orbe + ícone + rótulo + semântica)
// =============================================================================

class _NodeView extends StatelessWidget {
  const _NodeView({
    required this.data,
    required this.style,
    required this.index,
    required this.entrance,
    required this.dark,
    required this.patient,
    required this.labelDx,
    required this.focused,
    required this.dim,
    required this.onTap,
  });

  /// Deslocamento horizontal do rótulo (para não encostar no vizinho).
  final double labelDx;
  final MentalMapHubNodeData data;
  final ConstellationNodeStyle style;
  final int index;
  final Animation<double> entrance;
  final bool dark;
  final bool patient;
  final bool focused;
  final bool dim;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = style.color;
    final d = style.diameter;
    final light = patient && !dark;
    final state = data.visualState;
    final sub = patient ? mentalMapNodeStateLabel(state) : data.subtitle;
    final inactive = !style.active;

    Widget orb;
    if (inactive) {
      orb = DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: light ? Colors.white : Colors.white.withValues(alpha: .04),
        ),
        child: Icon(
          data.icon,
          size: d * .46,
          color: light
              ? const Color(0xFF718096)
              : Colors.white.withValues(alpha: .55),
        ),
      );
    } else if (patient) {
      orb = DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(c, Colors.white, .3)!, c],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.white.withValues(alpha: .55),
              blurRadius: 6,
              offset: const Offset(-3, -3),
            ),
            BoxShadow(
              color: c.withValues(alpha: .30),
              blurRadius: 16,
              offset: const Offset(4, 6),
            ),
          ],
        ),
        child: Icon(data.icon, size: d * .46, color: Colors.white),
      );
    } else {
      orb = DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: const Alignment(-.3, -.4),
            radius: .95,
            colors: [
              Color.lerp(c, Colors.white, .5)!,
              c,
              Color.lerp(c, const Color(0xFF0D1B3D), .62)!,
            ],
            stops: const [0, .58, 1],
          ),
          border:
              Border.all(color: Colors.white.withValues(alpha: .4), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: c.withValues(alpha: .75),
              blurRadius: style.intensity * 24 + 8,
            ),
          ],
        ),
        child: Icon(data.icon, size: d * .46, color: Colors.white),
      );
    }

    final badge = switch (state) {
      MentalMapNodeVisualState.blocked => const Icon(Icons.lock, size: 10),
      MentalMapNodeVisualState.pending => const Text('+',
          style:
              TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1)),
      _ => null,
    };

    final titleColor = light ? const Color(0xFF0D1B3D) : Colors.white;
    final subColor =
        light ? const Color(0xFF4A5568) : Color.lerp(c, Colors.white, .55)!;

    final cell = Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        AnimatedScale(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          scale: focused ? 1.12 : 1,
          child: SizedBox(
            width: d,
            height: d,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(child: orb),
                if (badge != null)
                  Positioned(
                    right: -3,
                    top: -3,
                    child: Container(
                      width: 18,
                      height: 18,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: light ? Colors.white : const Color(0xFF2A3449),
                        border: Border.all(
                          color: light
                              ? const Color(0xFFCBD7EC)
                              : Colors.white.withValues(alpha: .4),
                        ),
                      ),
                      child: IconTheme(
                        data: IconThemeData(
                          color:
                              patient ? const Color(0xFF4A5568) : Colors.white,
                        ),
                        child: DefaultTextStyle.merge(
                          style: TextStyle(
                            color: patient
                                ? const Color(0xFF4A5568)
                                : Colors.white,
                          ),
                          child: badge,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Positioned(
          top: 32 + d / 2 + 4,
          left: labelDx,
          right: -labelDx,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    data.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                    ),
                  ),
                  Text(
                    sub,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style:
                        TextStyle(fontSize: 10, height: 1.2, color: subColor),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    return AnimatedBuilder(
      animation: entrance,
      builder: (context, child) {
        final p = Curves.easeOutBack.transform(
            ((entrance.value * 900 - (150 + index * 40)) / 320)
                .clamp(0.0, 1.0));
        return Opacity(
          opacity: (p * 2).clamp(0.0, 1.0),
          child: Transform.scale(scale: p.clamp(0.0, 1.3), child: child),
        );
      },
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 250),
        opacity: dim ? .28 : 1,
        child: Semantics(
          button: true,
          label: '${data.title}: ${data.subtitle}',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: cell,
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Cabeçalho, título, zoom e HUD (sobrepostos ao palco)
// =============================================================================

class _Header extends StatelessWidget {
  const _Header({
    required this.inset,
    required this.dark,
    required this.patient,
    required this.title,
    required this.initials,
    required this.badges,
    required this.onBack,
    required this.reduce,
  });

  final double inset;
  final bool dark;
  final bool patient;
  final String title;
  final String initials;
  final List<ConstellationBadge> badges;
  final VoidCallback? onBack;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : const Color(0xFF0D1B3D);
    final content = Padding(
      padding: EdgeInsets.fromLTRB(14, inset + 10, 14, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Semantics(
                button: true,
                label: 'Voltar',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onBack ?? () => Navigator.of(context).maybePop(),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: dark
                          ? Colors.white.withValues(alpha: .10)
                          : const Color(0xFF0D1B3D).withValues(alpha: .06),
                    ),
                    child: Icon(Icons.arrow_back_ios_new_rounded,
                        size: 20, color: fg),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MAPA MENTAL',
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                        color: fg.withValues(alpha: .7),
                      ),
                    ),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF00B2A9),
                      Color(0xFF3B82F6),
                      Color(0xFF7B5CF6)
                    ],
                  ),
                ),
                child: Text(
                  initials,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final b in badges)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    color: patient && !dark
                        ? const Color(0xFFE6F7F6)
                        : Colors.white.withValues(alpha: .10),
                    border: Border.all(
                      color: patient && !dark
                          ? const Color(0xFFBFE9E6)
                          : Colors.white.withValues(alpha: .16),
                    ),
                  ),
                  child: Text(
                    b.label,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: patient && !dark ? const Color(0xFF065F46) : fg,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: reduce
          ? content
          : TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              builder: (context, v, child) => Opacity(
                opacity: v,
                child: Transform.translate(
                    offset: Offset(0, -10 * (1 - v)), child: child),
              ),
              child: content,
            ),
    );
  }
}

class _TitleBlock extends StatelessWidget {
  const _TitleBlock({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : const Color(0xFF0D1B3D);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Formulação visual do caso',
          style:
              TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: fg),
        ),
        Text(
          'Núcleo clínico e contexto terapêutico',
          style: TextStyle(fontSize: 11, color: fg.withValues(alpha: .7)),
        ),
      ],
    );
  }
}

class _ZoomButtons extends StatelessWidget {
  const _ZoomButtons({
    required this.dark,
    required this.onIn,
    required this.onOut,
    required this.onHome,
  });

  final bool dark;
  final VoidCallback onIn;
  final VoidCallback onOut;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData icon, String label, VoidCallback onTap) => Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              width: 48,
              height: 48,
              margin: const EdgeInsets.only(left: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: dark
                    ? Colors.white.withValues(alpha: .10)
                    : Colors.white.withValues(alpha: .8),
                border: Border.all(
                  color: dark
                      ? Colors.white.withValues(alpha: .14)
                      : const Color(0xFFCBD7EC),
                ),
              ),
              child: Icon(
                icon,
                size: 20,
                color: dark ? Colors.white : const Color(0xFF0D1B3D),
              ),
            ),
          ),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        btn(Icons.add, 'Aproximar', onIn),
        btn(Icons.remove, 'Afastar', onOut),
        btn(Icons.filter_center_focus, 'Recentralizar', onHome),
      ],
    );
  }
}

class _Hud extends StatelessWidget {
  const _Hud({
    required this.dark,
    required this.patientName,
    required this.summary,
    required this.stat,
    required this.layer,
    required this.onLayer,
  });

  final bool dark;
  final String patientName;
  final String summary;
  final String stat;
  final MentalMapFormulationTab? layer;
  final ValueChanged<MentalMapFormulationTab> onLayer;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : const Color(0xFF0D1B3D);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: 'Paciente $patientName, $summary',
          excludeSemantics: true,
          child: Text(
            'Paciente $patientName · $summary',
            textAlign: TextAlign.center,
            style:
                TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 2, 0, 8),
          child: Text(
            stat,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.4,
              color: fg.withValues(alpha: .75),
            ),
          ),
        ),
        // Sempre uma linha de altura fixa: o rótulo longo quebra dentro da
        // pílula e o bloco não cresce por cima dos nós.
        Row(
          children: [
            for (final l in MentalMapFormulationTab.values) ...[
              if (l != MentalMapFormulationTab.values.first)
                const SizedBox(width: 6),
              Expanded(
                child: MapLayerPill(
                  label: constellationLayerLabel(l),
                  selected: layer == l,
                  dark: dark,
                  compact: true,
                  onTap: () => onLayer(l),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
