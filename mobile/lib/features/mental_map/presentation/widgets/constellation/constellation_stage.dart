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
import '../../../domain/mental_map_tree.dart';
import '../../mental_map_node_state.dart';
import '../mental_map_formulation_widgets.dart' show MentalMapFormulationTab;
import '../glass/map_night.dart' show MapLayerPill, MapLook, MapPalette, mapFormatNumber;
import '../mental_map_widgets.dart' show MentalMapHubNodeData;
import 'constellation_model.dart';
import 'constellation_overview.dart';
import 'constellation_painter.dart';
import 'tree_layout.dart';
import 'tree_view.dart';

/// Selo do cabeçalho do palco (ex.: "4 questionário(s)").
class ConstellationBadge {
  const ConstellationBadge(this.label);
  final String label;
}

/// Botão do cabeçalho (síntese clínica da psicóloga; "i" da paciente).
class ConstellationTopAction {
  const ConstellationTopAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

/// Aviso fixo no cabeçalho do palco (falha ao atualizar o mapa).
class ConstellationNotice {
  const ConstellationNotice({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  static const messageKey = ValueKey('map-refresh-notice');
}

const double _worldHalf = 1000; // o mundo é um Stack de 2000 × 2000
const double _kPillHeight = 48;
const double _kZoomWidth = 162; // 3 botões de 48 + margens
const _kOverStyle =
    TextStyle(fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w700);
const _kTitleStyle =
    TextStyle(fontSize: 17, height: 1.2, fontWeight: FontWeight.w700);
const _kBadgeStyle = TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700);
const _kNoticeStyle =
    TextStyle(fontSize: 12.5, height: 1.3, fontWeight: FontWeight.w700);
const _kHudStyle = TextStyle(fontSize: 13, fontWeight: FontWeight.w700);
const _kStatStyle = TextStyle(fontSize: 11.5, height: 1.4);
const _kPillStyle =
    TextStyle(fontSize: 12.5, height: 1.15, fontWeight: FontWeight.w700);
const _kNodeTitle =
    TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w700);
const _kNodeSub = TextStyle(fontSize: 10, height: 1.2);

class _NodeLabel {
  const _NodeLabel(this.title, this.sub, this.width, this.size);
  final TextStyle title;
  final TextStyle sub;

  /// Largura da caixa do rótulo e o tamanho real do texto dentro dela.
  final double width;
  final Size size;
}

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
    required this.tree,
    required this.onAction,
    this.topAction,
    this.themeAction,
    this.onBack,
    this.notice,
    this.presentWidget,
  });

  final ConstellationNotice? notice;
  final Widget? presentWidget;

  final ConstellationTopAction? topAction;

  /// Botão sol/lua do tema do mapa, antes da ação da tela.
  final ConstellationTopAction? themeAction;

  final MentalCaseMapCenter center;
  final List<MentalMapHubNodeData> nodes;

  /// Fonte única dos círculos abertos: ramos, rótulos e ações.
  final MentalMapTreeNode tree;

  /// Toque numa ponta (a página decide a rota).
  final ValueChanged<MentalMapTreeAction> onAction;

  /// Visão da paciente: tema claro, cores da marca, sem severidade no mapa.
  final bool patientView;
  final String title;
  final List<ConstellationBadge> badges;
  final MentalMapFormulationTab? layer;
  final ValueChanged<MentalMapFormulationTab?> onLayerChanged;
  final VoidCallback? onBack;

  /// Só para testes: estado interno do último palco montado.
  @visibleForTesting
  static ConstellationStageProbe? debugProbe;

  @override
  State<MentalMapConstellationStage> createState() =>
      _MentalMapConstellationStageState();
}

/// Leitura (só em teste) do que está em curso no palco.
@visibleForTesting
class ConstellationStageProbe {
  ConstellationStageProbe._(this._s);
  final _MentalMapConstellationStageState _s;

  bool get cameraAnimating => _s._camCtrl.isAnimating;
  bool get rippleAnimating => _s._ripple.isAnimating;
  bool get entranceAnimating => _s._entrance.isAnimating;
  bool get clockRunning => _s._ticker.isTicking && !_s._ticker.muted;
  bool get keptAlive => _s.wantKeepAlive;
  double get cameraScale => _s._camN.value.s;
  ConstellationGeometryCache get cache => _s._geometry;
}

class _MentalMapConstellationStageState
    extends State<MentalMapConstellationStage>
    with TickerProviderStateMixin, AutomaticKeepAliveClientMixin {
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

  /// Caminho aberto na árvore (ids; vazio = constelação).
  List<String> _path = const [];
  late final AnimationController _treeCtrl;
  late final AnimationController _pulse;
  final _levelFocus = FocusNode(debugLabel: 'nivel-do-mapa');
  String? _pulseId;
  TreeFrame? _frame;
  TreeFrame? _ghost;
  Map<String, TreeSpot> _from = const {};
  double? _aimedCy;

  /// Círculo de origem do caminho aberto.
  String? get _focus => _path.isEmpty ? null : _path.first;

  @override
  bool get wantKeepAlive => _path.isNotEmpty;

  bool _reduce = false;
  bool _offscreen = false;
  bool _started = false;
  double _width = 412;
  double _inset = 0;
  double _lastInset = -1;
  double _lastCy = -1;
  OverviewLayout? _overview;
  bool _camInit = false;
  ScrollPosition? _scroll;
  double _stageHeight = 0;

  final Map<int, Offset> _pointers = {};
  double? _pinchStartDist;
  double _pinchStartScale = 1;
  Offset _doubleTapAt = Offset.zero;

  bool get _dark =>
      MapLook.resolve(context, patient: widget.patientView).dark;
  static const double _homeScale = 1;
  double get _cy0 => _overview?.cy ?? kConstellationCenterY + _inset;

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
    _treeCtrl = AnimationController(vsync: this, duration: kTreeTransition)
      ..addStatusListener((st) {
        // fim da troca: o nível anterior sai da árvore de widgets
        if (st == AnimationStatus.completed && mounted) {
          setState(() => _ghost = null);
        }
      });
    _pulse = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 450));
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
    _treeCtrl.dispose();
    _pulse.dispose();
    _levelFocus.dispose();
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
    _treeCtrl.stop();
    _pulse.value = 0;
    _ghost = null;
    setState(() {});
  }

  @override
  void didUpdateWidget(MentalMapConstellationStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Dado novo sem o ramo aberto (sumiu ou virou Pendente): volta de verdade
    // à visão geral.
    if (_path.isNotEmpty && _chain().length < _path.length) _dropToOverview();
  }

  /// Sem animação de saída: o nível que estava aberto já não existe.
  void _dropToOverview() {
    _treeCtrl.stop();
    _path = const [];
    _frame = null;
    _ghost = null;
    _from = const {};
    _aimedCy = null;
    updateKeepAlive();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _path.isEmpty) _goHome();
    });
  }

  // ---- atividade (relógio, nebulosa) ------------------------------------
  void _onScroll() {
    final off = (_scroll?.pixels ?? 0) > _stageHeight - 40;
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

  // As camadas não movem a câmera: só apagam os outros círculos.
  ConstellationCamera get _homeCamera =>
      ConstellationCamera(0, 0, _homeScale, _cy0);

  void _goHome() => _goTo(_homeCamera);

  bool get _panEnabled => _focus != null || _camN.value.s > _homeScale + .05;

  void _zoomBy(double f, [Offset? at]) {
    final cam = _camN.value;
    final px = at?.dx ?? _width / 2;
    final py = at?.dy ?? cam.cy;
    // limites do protótipo
    final s2 = (cam.s * f).clamp(.8, 1.6).toDouble();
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
    if (_path.isNotEmpty) _setPath(const []);
    widget.onLayerChanged(null);
    _goTo(ConstellationCamera(0, 0, _homeScale, _cy0));
  }

  // ---- gestos ------------------------------------------------------------
  void _pointerDown(PointerDownEvent e) {
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 2 && _path.isEmpty) {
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

  // ---- árvore -------------------------------------------------------------
  MentalMapTreeNode? _circle(String id) {
    for (final n in widget.tree.children) {
      if (n.id == id) return n;
    }
    return null;
  }

  /// Nós do caminho aberto que ainda existem (o dado pode ter mudado).
  List<MentalMapTreeNode> _chain() {
    final out = <MentalMapTreeNode>[];
    var level = widget.tree.children;
    for (final id in _path) {
      final found = level.where((n) => n.id == id).firstOrNull;
      if (found == null || found.isPending) break;
      out.add(found);
      level = found.children;
    }
    return out;
  }

  void _openCircle(MentalMapHubNodeData node) {
    final circle = _circle(node.id);
    if (circle == null || circle.isPending) {
      // Pendente: sem ação, só o pulso.
      if (!_reduce) {
        setState(() => _pulseId = node.id);
        _pulse.forward(from: 0);
      }
      return;
    }
    if (!_reduce) _ripple.forward(from: 0);
    _setPath([circle.id]);
  }

  /// Fecha um nível.
  void _up() {
    final chain = _chain();
    if (chain.isEmpty) return;
    _setPath([for (final n in chain.take(chain.length - 1)) n.id]);
  }

  void _setDepth(int depth) => _setPath(_path.take(depth).toList());

  /// Onde estão os círculos da constelação agora (de onde o nível "voa").
  Map<String, TreeSpot> _overviewSpots() {
    final cam = _camN.value;
    Offset at(Offset world) => Offset(
          _width / 2 + (world.dx - cam.x) * cam.s,
          cam.cy + (world.dy - cam.y) * cam.s,
        );
    return {
      'root': TreeSpot(at(Offset.zero), 38 * cam.s),
      for (final e in (_overview?.offsets ?? const <String, Offset>{}).entries)
        e.key: TreeSpot(at(e.value), 25 * cam.s),
    };
  }

  void _setPath(List<String> next) {
    final from = _frame?.spots ?? _overviewSpots();
    setState(() {
      _ghost = _reduce ? null : _frame;
      _from = from;
      _path = next;
      _aimedCy = null;
    });
    updateKeepAlive();
    if (_reduce) {
      _treeCtrl.value = 1;
    } else {
      _treeCtrl.forward(from: 0);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_path.isEmpty) {
        _goHome();
        return;
      }
      _aimCamera();
      _levelFocus.requestFocus();
      final scroll = _scroll;
      if (scroll != null && scroll.pixels > 0) {
        if (_reduce) {
          scroll.jumpTo(0);
        } else {
          scroll.animateTo(0,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic);
        }
      }
    });
  }

  /// Leva o círculo escolhido para trás do centro do nível; os outros apagam.
  void _aimCamera() {
    final frame = _frame;
    final id = _focus;
    if (frame == null || id == null) return;
    final at = _overview?.offsets[id];
    if (at == null) return;
    _aimedCy = frame.layout.focus.dy;
    _goTo(
      ConstellationCamera(at.dx, at.dy, _homeScale * 1.5, _aimedCy!),
      ms: 480,
    );
  }

  /// Texto pequeno sob o nome. Sem nota e nível na visão restrita (a árvore já
  /// chega sem eles). A observação do nó só aparece no foco.
  String? _subOf(MentalMapTreeNode node, {bool focus = false}) {
    final parts = <String>[];
    if (node.id.startsWith('schemas/domain/')) {
      final n = node.children.length;
      parts.add(n == 1 ? '1 esquema' : '$n esquemas');
    }
    if (node.detail != null) parts.add(node.detail!);
    // Data da aplicação: só no foco e só para a psicóloga.
    final date = node.updatedAt;
    if (focus && !widget.patientView && date != null) {
      final d = date.toLocal();
      String two(int v) => v.toString().padLeft(2, '0');
      parts.add('${two(d.day)}/${two(d.month)}/${d.year}');
    }
    final rating = node.rating;
    if (rating != null) {
      final score = rating.score;
      final max = rating.maxPossibleScore;
      final level = rating.levelLabel;
      if (node.id.startsWith('problems/') && score != null && max != null) {
        parts.add('${mapFormatNumber(score)}/${mapFormatNumber(max)}');
      } else if (node.id.startsWith('personality/') && level != null) {
        parts.add(level);
      } else {
        if (score != null) {
          parts.add(max == null
              ? mapFormatNumber(score)
              : '${mapFormatNumber(score)} de ${mapFormatNumber(max)}');
        }
        if (level != null) parts.add(level);
      }
    }
    if (node.isSensitive) parts.add('Sensível');
    if (focus && node.note != null) parts.add(node.note!);
    return parts.isEmpty ? null : parts.join(' · ');
  }

  String _spoken(String label, String? sub) =>
      sub == null ? label : '$label, $sub';

  TreeFrame _buildFrame(
    BuildContext context,
    List<MentalMapTreeNode> chain,
    List<ConstellationPaintNode> paintNodes, {
    required double width,
    required double height,
  }) {
    final patient = widget.patientView;
    final circle = chain.first;
    final data = widget.nodes.where((n) => n.id == circle.id).firstOrNull;
    final circleIcon = data?.icon ?? Icons.hub_outlined;
    final circleColor = patient
        ? treePatientColor(circle.id)
        : paintNodes.where((n) => n.id == circle.id).firstOrNull?.style.color ??
            kConstellationBrand[1];
    final colors = <Color>[circleColor];
    for (var i = 1; i < chain.length; i++) {
      colors.add(chain[i].id.startsWith('schemas/domain/')
          ? treeDomainColor(chain[i - 1].children.indexOf(chain[i]),
              patient: patient)
          : colors.last);
    }
    final cur = chain.last;
    final parent = chain.length > 1 ? chain[chain.length - 2] : null;
    IconData iconOf(MentalMapTreeNode n) =>
        n.isSensitive ? Icons.lock_outline_rounded : circleIcon;

    final up = parent == null
        ? TreeBubble(
            key: 'root',
            title: widget.center.patientName,
            color: const Color(0xFF3B82F6),
            initials: widget.center.initials,
            semanticsLabel: 'Voltar ao centro do mapa',
            onTap: _up,
          )
        : TreeBubble(
            key: parent.id,
            title: parent.label,
            color: colors[colors.length - 2],
            icon: iconOf(parent),
            semanticsLabel: 'Voltar para ${parent.label}',
            onTap: _up,
          );
    final focusSub = _subOf(cur, focus: true);
    final focus = TreeBubble(
      key: cur.id,
      title: cur.label,
      sub: focusSub,
      color: colors.last,
      icon: iconOf(cur),
      semanticsLabel: _spoken(cur.label, focusSub),
    );
    final kids = <TreeBubble>[];
    for (final (i, child) in cur.children.indexed) {
      final sub = _subOf(child);
      kids.add(TreeBubble(
        key: child.id,
        title: child.label,
        sub: child.isPending ? 'Pendente' : sub,
        color: child.id.startsWith('schemas/domain/')
            ? treeDomainColor(i, patient: patient)
            : colors.last,
        icon: child.isSensitive ? Icons.lock_outline_rounded : null,
        count: child.children.isEmpty ? null : child.children.length,
        isPending: child.isPending,
        semanticsLabel:
            _spoken(child.label, child.isPending ? 'Pendente, sem ramos' : sub),
        onTap: () => _setPath([for (final n in chain) n.id, child.id]),
      ));
    }
    for (final (i, action) in cur.actions.indexed) {
      kids.add(TreeBubble(
        key: '${cur.id}#$i',
        title: action.type.label,
        color: colors.last,
        isAction: true,
        semanticsLabel: action.type.label,
        onTap: () => widget.onAction(action),
      ));
    }

    final kidWidth =
        treeKidWidth(width, MediaQuery.textScalerOf(context).scale(10) / 10);
    final upLabel = parent == null
        ? null
        : measureTreeLabel(context,
            title: parent.label,
            sub: null,
            maxWidth: treeUpLabelWidth(width),
            titleSize: 11.5,
            subSize: 10.5);
    final focusLabel = measureTreeLabel(context,
        title: focus.title,
        sub: focus.sub,
        maxWidth: treeFocusWidth(width),
        titleSize: 15.5,
        subSize: 11);
    final kidLabels = [
      for (final k in kids)
        measureTreeLabel(context,
            title: k.title,
            sub: k.sub,
            maxWidth: kidWidth,
            titleSize: 12.5,
            subSize: 10.5),
    ];
    final headerBottom = _inset +
        10 +
        _headerRow(context, width).height +
        8 +
        _noticeSpace(context, width) +
        TreeTrail.heightFor(context, width, [for (final n in chain) n.label]);
    final layout = layoutTree(
      width: width,
      height: height,
      top: headerBottom + 6,
      bottomInset: MediaQuery.paddingOf(context).bottom,
      upLabel: upLabel?.size ?? Size.zero,
      focusLabel: focusLabel.size,
      kidLabelHeights: [for (final l in kidLabels) l.size.height],
      kidWidth: kidWidth,
    );
    return TreeFrame(
      key: cur.id,
      layout: layout,
      up: up,
      upLabel: upLabel,
      focus: focus,
      focusLabel: focusLabel,
      kids: kids,
      kidLabels: kidLabels,
      kidWidth: kidWidth,
    );
  }

  // ---- medidas -------------------------------------------------------------
  double _textHeight(
      BuildContext context, String text, TextStyle style, double maxWidth,
      [int? maxLines]) {
    final tp = TextPainter(
      text: TextSpan(
          text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: maxLines,
    )..layout(maxWidth: maxWidth);
    final h = tp.height;
    tp.dispose();
    return h;
  }

  double _textWidth(BuildContext context, String text, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(
          text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final w = tp.width;
    tp.dispose();
    return w;
  }

  /// Linha do voltar + nome: o nome em até 2 linhas, sem cortar palavra.
  ({double height, TextStyle title}) _headerRow(
      BuildContext context, double width) {
    final room = width -
        28 -
        48 -
        10 -
        8 -
        40 -
        (widget.topAction == null ? 0 : 56) -
        (widget.themeAction == null ? 0 : 56);
    final title = fitWords(context, widget.title,
        DefaultTextStyle.of(context).style.merge(_kTitleStyle), room);
    final h = _textHeight(context, 'MAPA MENTAL', _kOverStyle, room, 1) +
        _textHeight(context, widget.title, title, room, 2);
    return (height: math.max(48, h.ceilToDouble() + 1), title: title);
  }

  /// Medidas do aviso: largura do botão, letra da mensagem e altura da caixa.
  ({double button, TextStyle message, double height}) _noticeBox(
      BuildContext context, double width, ConstellationNotice notice) {
    final button =
        _textWidth(context, notice.actionLabel, _kNoticeStyle).ceilToDouble() +
            24;
    // margens do cabeçalho, recuo interno, vão e borda
    final room = math.max(1.0, width - 28 - 12 - 8 - 4 - 2 - button);
    final style = fitWords(context, notice.message,
        DefaultTextStyle.of(context).style.merge(_kNoticeStyle), room);
    final text = _textHeight(context, notice.message, style, room);
    return (
      button: button,
      message: style,
      height: math.max(48, text.ceilToDouble()) + 10,
    );
  }

  /// Espaço que o aviso ocupa no cabeçalho (0 sem aviso).
  double _noticeSpace(BuildContext context, double width) {
    final notice = widget.notice;
    return notice == null ? 0 : _noticeBox(context, width, notice).height + 8;
  }

  /// Base do cabeçalho da visão inicial (selos, título e zoom entram nela).
  double _overviewHeaderBottom(BuildContext context, double width) {
    var h = _inset +
        10 +
        _headerRow(context, width).height +
        8 +
        _noticeSpace(context, width);
    if (!widget.patientView && widget.badges.isNotEmpty) {
      final max = width - 28;
      var rows = 1;
      var x = 0.0;
      var badge = 0.0;
      for (final b in widget.badges) {
        final w = math.min(max,
            _textWidth(context, b.label, _kBadgeStyle).ceilToDouble() + 20);
        badge = math.max(
            badge,
            _textHeight(context, b.label, _kBadgeStyle, max).ceilToDouble() +
                10);
        if (x > 0 && x + 6 + w > max) {
          rows++;
          x = w;
        } else {
          x += (x > 0 ? 6 : 0) + w;
        }
      }
      h += rows * badge + (rows - 1) * 6 + 8;
    }
    var last = 48.0;
    if (!widget.patientView) {
      final room = width - 28 - _kZoomWidth - 8;
      last = math.max(
          last,
          _textHeight(context, _TitleBlock.title, _TitleBlock.titleStyle, room) +
              _textHeight(
                  context, _TitleBlock.subtitle, _TitleBlock.subStyle, room));
    }
    return h + last.ceilToDouble();
  }

  double _hudHeight(
      BuildContext context, double width, String name, String? stat) {
    final room = width - 24;
    var h = _textHeight(context, name, _kHudStyle, room);
    h += stat == null ? 8 : 2 + _textHeight(context, stat, _kStatStyle, room) + 8;
    return h.ceilToDouble() + _kPillHeight;
  }

  /// Fator de letra das pílulas das camadas para nenhuma palavra quebrar.
  double _pillTextFactor(BuildContext context, double width) {
    final inner = (width - 24 - 12) / 3 - 16;
    var factor = 1.0;
    for (final l in MentalMapFormulationTab.values) {
      for (final word in constellationLayerLabel(l).split(' ')) {
        final w = _textWidth(context, word, _kPillStyle);
        if (w > inner) factor = math.min(factor, inner / w * .98);
      }
    }
    return factor;
  }

  /// Rótulo de um círculo (nome e estado) já ajustado à largura.
  _NodeLabel _nodeLabel(
      BuildContext context, String title, String sub, double width) {
    final base = DefaultTextStyle.of(context).style;
    final t = fitWords(context, title, base.merge(_kNodeTitle), width);
    final s = fitWords(context, sub, base.merge(_kNodeSub), width);
    final w = math.min(width,
        math.max(_textWidth(context, title, t), _textWidth(context, sub, s)));
    final h = _textHeight(context, title, t, width, 2) +
        _textHeight(context, sub, s, width, 2);
    return _NodeLabel(t, s, width, Size(w, h.ceilToDouble()));
  }

  // ---- construção --------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final chain = _chain();
    final open = chain.isNotEmpty;
    _inset = MediaQuery.paddingOf(context).top;
    final dark = _dark;
    final patient = widget.patientView;
    final textScale = MediaQuery.textScalerOf(context).scale(10) / 10;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final screenH = MediaQuery.sizeOf(context).height;

    // O botão voltar do sistema fecha um nível antes de sair da tela.
    return PopScope(
      canPop: !open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _up();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
        final w = constraints.maxWidth;
        final nodeById = {for (final n in widget.nodes) n.id: n};
        final styles = <String, ConstellationNodeStyle>{};
        final labels = <String, _NodeLabel>{};
        final labelWidth = overviewLabelWidth(w, textScale);
        for (final slot in kConstellationSlots) {
          final n = nodeById[slot.id];
          if (n == null) continue;
          styles[slot.id] =
              constellationNodeStyle(n, index: styles.length, patient: patient);
          labels[slot.id] = _nodeLabel(
              context,
              n.title,
              patient ? mentalMapNodeStateLabel(n.visualState) : n.subtitle,
              labelWidth);
        }
        final active = styles.values.where((s) => s.active).length;
        final summary = active == 1 ? '1 área ativa' : '$active áreas ativas';
        // A paciente vê só o próprio nome e as áreas: sem demandas ou check-in.
        final hudName = patient
            ? '${widget.center.patientName} · $summary'
            : 'Paciente ${widget.center.patientName} · $summary';
        final stat = patient
            ? null
            : [
                widget.center.activeProblemsLabel,
                widget.center.activeGoalsLabel,
                widget.center.lastCheckInLabel,
              ].join(' · ');
        final hudHeight = _hudHeight(context, w, hudName, stat);
        final overview = layoutOverview(
          width: w,
          screenHeight: screenH,
          headerBottom: _overviewHeaderBottom(context, w),
          hudHeight: hudHeight,
          bottomInset: bottomInset,
          textScale: textScale,
          nodes: {
            for (final e in styles.entries)
              e.key: OverviewNodeBox(
                  radius: e.value.diameter / 2 + 5, label: labels[e.key]!.size),
          },
        );
        _overview = overview;
        final geometryChanged =
            w != _width || _inset != _lastInset || overview.cy != _lastCy;
        _width = w;
        _lastInset = _inset;
        _lastCy = overview.cy;
        if (!_camInit) {
          // primeiro layout: câmera inicial sem notificar (ninguém ouve ainda)
          _camInit = true;
          _camN.value = _homeCamera;
        } else if (geometryChanged && !open) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _camN.value = _homeCamera;
          });
        }

        final paintNodes = <ConstellationPaintNode>[];
        for (final slot in kConstellationSlots) {
          final style = styles[slot.id];
          if (style == null) continue;
          paintNodes.add(ConstellationPaintNode(
            id: slot.id,
            layer: slot.layer,
            offset: overview.offsets[slot.id]!,
            style: style,
            items: nodeById[slot.id]!.items.length,
            index: paintNodes.length,
          ));
        }

        // Nível aberto: o palco é a tela (ou mais, se não couber: rola).
        final frame = open
            ? _buildFrame(context, chain, paintNodes,
                width: w, height: screenH)
            : null;
        _frame = frame;
        if (frame != null &&
            !_camCtrl.isAnimating &&
            _aimedCy != null &&
            (geometryChanged || _aimedCy != frame.layout.focus.dy)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _aimCamera();
          });
        }
        final height = frame?.layout.height ?? overview.height;
        _stageHeight = height;
        final fadeMs = Duration(milliseconds: _reduce ? 0 : 480);
        Widget world(Widget child) => IgnorePointer(
              ignoring: open,
              child: ExcludeSemantics(
                excluding: open,
                child: AnimatedOpacity(
                  duration: fadeMs,
                  curve: Curves.easeOutCubic,
                  opacity: open ? .07 : 1,
                  child: child,
                ),
              ),
            );
        Widget overviewOnly(Widget child) => IgnorePointer(
              ignoring: open,
              child: ExcludeSemantics(
                excluding: open,
                child: AnimatedOpacity(
                  duration: Duration(milliseconds: _reduce ? 0 : 220),
                  opacity: open ? 0 : 1,
                  child: child,
                ),
              ),
            );

        final empty = paintNodes.every((n) => !n.style.active);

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
                          onDoubleTap: open
                              ? null
                              : () => _zoomBy(1.5, _doubleTapAt),
                          child: ExcludeSemantics(
                            child: AnimatedOpacity(
                              duration: fadeMs,
                              opacity: open ? .07 : 1,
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
                                    ringScale:
                                        Offset(overview.sx, overview.sy),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: world(ValueListenableBuilder<ConstellationCamera>(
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
                            onNode: _openCircle,
                            pulse: _pulse,
                            pulseId: _pulseId,
                            labels: labels,
                          ),
                        )),
                      ),
                      _Header(
                        inset: _inset,
                        dark: dark,
                        patient: patient,
                        title: widget.title,
                        titleStyle: _headerRow(context, w).title,
                        initials: widget.center.initials,
                        badges: patient ? const [] : widget.badges,
                        onBack: open ? _up : widget.onBack,
                        topAction: widget.topAction,
                        themeAction: widget.themeAction,
                        presentWidget: widget.presentWidget,
                        reduce: _reduce,
                        notice: switch (widget.notice) {
                          null => null,
                          final n => _NoticeBar(
                              notice: n,
                              dark: dark,
                              box: _noticeBox(context, w, n),
                            ),
                        },
                        below: open
                            ? TreeTrail(
                                labels: [for (final n in chain) n.label],
                                rootIcon: widget.nodes
                                        .where((n) => n.id == chain.first.id)
                                        .firstOrNull
                                        ?.icon ??
                                    Icons.hub_outlined,
                                dark: dark,
                                onDepth: _setDepth,
                              )
                            : null,
                        zoom: _ZoomButtons(
                          dark: dark,
                          onIn: () => _zoomBy(1.12),
                          onOut: () => _zoomBy(.89),
                          onHome: _recenter,
                        ),
                      ),
                      // Véu atrás do HUD: com zoom por camada os nós passam por
                      // baixo do texto, que precisa continuar legível.
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: hudHeight +
                            bottomInset +
                            kOverviewBottomMargin +
                            40,
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 220),
                            opacity: open ? 0 : 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    MapPalette.of(dark: dark)
                                        .veil
                                        .withValues(alpha: 0),
                                    MapPalette.of(dark: dark)
                                        .veil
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
                        bottom: bottomInset + kOverviewBottomMargin,
                        child: overviewOnly(_Hud(
                          dark: dark,
                          name: hudName,
                          stat: stat,
                          layer: widget.layer,
                          pillTextFactor: _pillTextFactor(context, w),
                          onLayer: (l) {
                            widget.onLayerChanged(
                                l == widget.layer ? null : l);
                          },
                        )),
                      ),
                      Positioned.fill(
                        child: TreeLevels(
                          frame: frame,
                          ghost: _ghost,
                          from: _from,
                          animation: _treeCtrl,
                          reduce: _reduce,
                          dark: dark,
                          focusNode: _levelFocus,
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
    final base = MapPalette.of(dark: dark).gradient;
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
    required this.pulse,
    required this.pulseId,
    required this.labels,
  });

  final Map<String, _NodeLabel> labels;

  final Animation<double> pulse;
  final String? pulseId;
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
                        label: labels[pn.id]!,
                        focused: focus == pn.id,
                        dim: (focus != null && focus != pn.id) ||
                            (layer != null && layer != pn.layer),
                        onTap: () => onNode(n),
                        pulse: pulseId == pn.id ? pulse : null,
                        showLabel: focus == null,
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
          onTap: onTap,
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
    required this.label,
    required this.focused,
    required this.dim,
    required this.onTap,
    this.pulse,
    this.showLabel = true,
  });

  /// Com um nível aberto os círculos recuam sem rótulo.
  final bool showLabel;

  /// Pulso do toque num círculo Pendente.
  final Animation<double>? pulse;

  /// Nome e estado já medidos (nenhuma palavra quebra).
  final _NodeLabel label;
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
    final light = !dark;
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

    // Pendente não tem ação: sem "+".
    final badge = state == MentalMapNodeVisualState.blocked
        ? const Icon(Icons.lock, size: 10)
        : null;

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
                          color: patient || light
                              ? const Color(0xFF4A5568)
                              : Colors.white,
                        ),
                        child: DefaultTextStyle.merge(
                          style: TextStyle(
                            color: patient || light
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
          left: (94 - label.width) / 2,
          width: label.width,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: AnimatedOpacity(
              duration: const Duration(milliseconds: 220),
              opacity: showLabel ? 1 : 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    data.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: label.title.copyWith(color: titleColor),
                  ),
                  Text(
                    sub,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: label.sub.copyWith(color: subColor),
                  ),
                ],
              ),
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
          enabled: state != MentalMapNodeVisualState.pending,
          label: '${data.title}: ${data.subtitle}',
          onTap: state == MentalMapNodeVisualState.pending ? null : onTap,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: pulse == null
                ? cell
                : AnimatedBuilder(
                    animation: pulse!,
                    builder: (context, child) => Transform.scale(
                      scale: 1 + .15 * math.sin(math.pi * pulse!.value),
                      child: child,
                    ),
                    child: cell,
                  ),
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
    required this.titleStyle,
    required this.initials,
    required this.badges,
    required this.onBack,
    required this.topAction,
    required this.themeAction,
    required this.reduce,
    required this.zoom,
    this.below,
    this.notice,
    this.presentWidget,
  });

  final Widget? notice;
  final Widget? presentWidget;

  /// Nível aberto: a trilha no lugar dos selos, do título e do zoom.
  final Widget? below;
  final Widget zoom;
  final ConstellationTopAction? topAction;
  final ConstellationTopAction? themeAction;
  final double inset;
  final bool dark;
  final bool patient;
  final String title;
  final TextStyle titleStyle;
  final String initials;
  final List<ConstellationBadge> badges;
  final VoidCallback? onBack;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : const Color(0xFF0D1B3D);
    Widget square(IconData icon, String label, VoidCallback onTap) => Semantics(
          container: true,
          button: true,
          label: label,
          onTap: onTap,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: dark
                    ? Colors.white.withValues(alpha: .10)
                    : const Color(0xFF0D1B3D).withValues(alpha: .06),
              ),
              child: Icon(icon, size: 20, color: fg),
            ),
          ),
        );
    final content = Padding(
      padding: EdgeInsets.fromLTRB(14, inset + 10, 14, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              square(Icons.arrow_back_ios_new_rounded, 'Voltar',
                  onBack ?? () => Navigator.of(context).maybePop()),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MAPA MENTAL',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          _kOverStyle.copyWith(color: fg.withValues(alpha: .7)),
                    ),
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: titleStyle.copyWith(color: fg),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (themeAction case final action?) ...[
                square(action.icon, action.label, action.onTap),
                const SizedBox(width: 8),
              ],
              if (topAction case final action?) ...[
                square(action.icon, action.label, action.onTap),
                const SizedBox(width: 8),
              ],
              if (presentWidget case final pw?
                  when MediaQuery.sizeOf(context).width >= 1024) ...[
                pw,
                const SizedBox(width: 8),
              ],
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
                  textScaler: TextScaler.noScaling,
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
          if (notice case final bar?) ...[bar, const SizedBox(height: 8)],
          if (below != null)
            below!
          else ...[
            if (badges.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final b in badges)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(99),
                        color: dark
                            ? Colors.white.withValues(alpha: .10)
                            : Colors.white,
                        border: Border.all(
                            color: dark
                                ? Colors.white.withValues(alpha: .16)
                                : const Color(0xFFCBD7EC)),
                      ),
                      child: Text(b.label,
                          style: _kBadgeStyle.copyWith(color: fg)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: patient
                      ? const SizedBox.shrink()
                      : _TitleBlock(dark: dark),
                ),
                const SizedBox(width: 8),
                zoom,
              ],
            ),
          ],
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

class _NoticeBar extends StatelessWidget {
  const _NoticeBar({
    required this.notice,
    required this.dark,
    required this.box,
  });

  final ConstellationNotice notice;
  final bool dark;
  final ({double button, TextStyle message, double height}) box;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : const Color(0xFF0D1B3D);
    final link = dark ? const Color(0xFF7DD3FC) : const Color(0xFF1D4ED8);
    return Container(
      height: box.height,
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: MapPalette.of(dark: dark).panel,
        border: Border.all(
            color: dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                notice.message,
                key: ConstellationNotice.messageKey,
                style: box.message.copyWith(color: fg),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            container: true,
            button: true,
            label: notice.actionLabel,
            onTap: notice.onAction,
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: notice.onAction,
              child: SizedBox(
                width: box.button,
                height: 48,
                child: Center(
                  child: Text(notice.actionLabel,
                      maxLines: 1,
                      softWrap: false,
                      style: _kNoticeStyle.copyWith(color: link)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TitleBlock extends StatelessWidget {
  const _TitleBlock({required this.dark});

  final bool dark;

  static const title = 'Formulação visual do caso';
  static const subtitle = 'Núcleo clínico e contexto terapêutico';
  static const titleStyle =
      TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.25);
  static const subStyle = TextStyle(fontSize: 11, height: 1.3);

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : const Color(0xFF0D1B3D);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: titleStyle.copyWith(color: fg)),
        Text(subtitle,
            style: subStyle.copyWith(color: fg.withValues(alpha: .7))),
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
          onTap: onTap,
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
    required this.name,
    required this.stat,
    required this.layer,
    required this.pillTextFactor,
    required this.onLayer,
  });

  final bool dark;

  /// "Paciente X · N áreas ativas" (a paciente vê só o próprio nome).
  final String name;

  /// Demandas, objetivos e check-in: só a psicóloga.
  final String? stat;
  final MentalMapFormulationTab? layer;
  final double pillTextFactor;
  final ValueChanged<MentalMapFormulationTab> onLayer;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : const Color(0xFF0D1B3D);
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: name.replaceFirst(' · ', ', '),
          excludeSemantics: true,
          child: Text(
            name,
            textAlign: TextAlign.center,
            style: _kHudStyle.copyWith(color: fg),
          ),
        ),
        if (stat != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 2, 0, 8),
            child: Text(
              stat!,
              textAlign: TextAlign.center,
              style: _kStatStyle.copyWith(color: fg.withValues(alpha: .75)),
            ),
          )
        else
          const SizedBox(height: 8),
        // Sempre uma linha de altura fixa: o rótulo longo quebra dentro da
        // pílula e o bloco não cresce por cima dos nós.
        MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale * pillTextFactor)),
          child: Row(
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
                    height: _kPillHeight,
                    onTap: () => onLayer(l),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
