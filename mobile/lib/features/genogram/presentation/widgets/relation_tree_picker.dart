import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_animations.dart';
import '../../../life_story/domain/life_story_enums.dart';

/// Tons da escolha de vínculo (claro/escuro).
class _Tone {
  const _Tone(this.node, this.text, this.soft, this.line);
  final Color node;
  final Color text;
  final Color soft;
  final Color line;

  static _Tone of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const _Tone(Color(0xFF19B5AB), Color(0xFF7FE3D8), Color(0xFF17403F),
              Color(0xFF4A5B7A))
          : const _Tone(Color(0xFF0E8F87), Color(0xFF0F766E), Color(0xFFD9F2EF),
              Color(0xFFB4C2DB));
}

/// "Irmã de Marina" (ou só "Irmã" quando não há nome da paciente).
String relationPhrase(RelationshipRole role, String? patientFirstName) {
  final name = patientFirstName?.trim();
  if (name == null || name.isEmpty) return role.label;
  return role == RelationshipRole.other
      ? 'Outra relação com $name'
      : '${role.label} de $name';
}

enum _Shape { circle, square, pill }

class _Node {
  const _Node(this.role, this.group, this.shape, this.x, this.y, this.branch);
  final RelationshipRole role;
  final String group;
  final _Shape shape;
  final double x;
  final double y;
  final String branch;
}

const _trunk = 'M244 232V196H172';

/// Os mesmos 18 vínculos de sempre; só a posição na árvore é nova.
const _nodes = <_Node>[
  _Node(RelationshipRole.grandmother, 'Avós', _Shape.circle, 146, 44,
      '${_trunk}V44H146'),
  _Node(RelationshipRole.grandfather, 'Avós', _Shape.square, 198, 44,
      '${_trunk}V44H198'),
  _Node(RelationshipRole.aunt, 'Tios e primos', _Shape.circle, 28, 128,
      '${_trunk}V78H52V100H28V128'),
  _Node(RelationshipRole.uncle, 'Tios e primos', _Shape.square, 76, 128,
      '${_trunk}V78H52V100H76V128'),
  _Node(RelationshipRole.mother, 'Pais', _Shape.circle, 146, 128,
      '${_trunk}V128H146'),
  _Node(RelationshipRole.father, 'Pais', _Shape.square, 198, 128,
      '${_trunk}V128H198'),
  _Node(RelationshipRole.stepmother, 'Pais', _Shape.circle, 252, 128,
      '${_trunk}V128H252'),
  _Node(RelationshipRole.stepfather, 'Pais', _Shape.square, 306, 128,
      '${_trunk}V128H306'),
  _Node(RelationshipRole.cousinF, 'Tios e primos', _Shape.circle, 28, 232,
      '${_trunk}V78H52V196H28V232'),
  _Node(RelationshipRole.cousinM, 'Tios e primos', _Shape.square, 76, 232,
      '${_trunk}V78H52V196H76V232'),
  _Node(RelationshipRole.sister, 'Irmãos', _Shape.circle, 124, 232,
      'M244 232V196H124V232'),
  _Node(RelationshipRole.brother, 'Irmãos', _Shape.square, 180, 232,
      'M244 232V196H180V232'),
  _Node(RelationshipRole.partner, 'Cônjuge', _Shape.pill, 244, 306,
      'M244 232V306'),
  _Node(RelationshipRole.exPartner, 'Cônjuge', _Shape.pill, 244, 350,
      'M244 232V350'),
  _Node(RelationshipRole.daughter, 'Filhos', _Shape.circle, 72, 330,
      'M244 232V274H98V296H72V330'),
  _Node(RelationshipRole.son, 'Filhos', _Shape.square, 124, 330,
      'M244 232V274H98V296H124V330'),
  _Node(RelationshipRole.caregiver, 'Outros', _Shape.pill, 92, 420, ''),
  _Node(RelationshipRole.other, 'Outros', _Shape.pill, 236, 420, ''),
];

const _base =
    'M146 44H198M172 44V196M52 78H172M52 78V196M28 100H76M28 100V128M76 100V128M28 128H76M146 128H198M28 196H76M28 196V232M76 196V232M124 196H244M124 196V232M180 196V232M244 196V306M244 274H98V296M72 296H124M72 296V330M124 296V330';
const _dashed = 'M198 128H306M244 306V350';

const _groupOrder = [
  'Pais',
  'Irmãos',
  'Avós',
  'Tios e primos',
  'Filhos',
  'Cônjuge',
  'Outros',
];

const _tagData = <(String, double, double)>[
  ('AVÓS', 154, 8),
  ('TIOS E PRIMOS', 4, 62),
  ('PAIS', 180, 96),
  ('IRMÃOS', 188, 180),
  ('CÔNJUGE', 254, 266),
  ('FILHOS', 134, 281),
  ('OUTROS', 20, 388),
];

/// Lê o `d` de um path SVG só com M, H, V e L absolutos (o que a árvore usa).
Path _parse(String d) {
  final path = Path();
  final tokens =
      RegExp(r'([MHVL])\s*(-?[\d.]+)(?:[\s,]+(-?[\d.]+))?').allMatches(d);
  var x = 0.0, y = 0.0;
  for (final m in tokens) {
    final c = m.group(1)!;
    final a = double.parse(m.group(2)!);
    switch (c) {
      case 'M':
        x = a;
        y = double.parse(m.group(3)!);
        path.moveTo(x, y);
      case 'L':
        x = a;
        y = double.parse(m.group(3)!);
        path.lineTo(x, y);
      case 'H':
        x = a;
        path.lineTo(x, y);
      case 'V':
        y = a;
        path.lineTo(x, y);
    }
  }
  return path;
}

class _TreePainter extends CustomPainter {
  _TreePainter({
    required this.line,
    required this.hi,
    required this.branch,
    required this.progress,
    required this.kx,
    required this.ky,
  });

  final Color line;
  final Color hi;
  final String branch;
  final double progress;
  final double kx;
  final double ky;

  Path _scaled(String d) =>
      _parse(d).transform(Matrix4.diagonal3Values(kx, ky, 1).storage);

  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_scaled(_base), base);
    for (final metric in _scaled(_dashed).computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(
            metric.extractPath(d, math.min(d + 4, metric.length)), base);
        d += 8;
      }
    }
    if (branch.isNotEmpty) {
      final p = Paint()
        ..color = hi
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      for (final metric in _scaled(branch).computeMetrics()) {
        canvas.drawPath(
            metric.extractPath(0, metric.length * progress.clamp(0, 1)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_TreePainter old) =>
      old.branch != branch ||
      old.progress != progress ||
      old.line != line ||
      old.hi != hi ||
      old.kx != kx ||
      old.ky != ky;
}

/// Escolha do vínculo numa mini árvore: a paciente no centro, avós em cima,
/// pais, tios e primos, irmãos, cônjuge e filhos. Tocar acende o vínculo e a
/// frase "Irmã de Marina" aparece; tocar de novo no escolhido desmarca.
/// A lista "Escolher em lista" faz exatamente a mesma escolha.
class RelationTreePicker extends StatefulWidget {
  const RelationTreePicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.patientName,
  });

  final RelationshipRole? selected;
  final ValueChanged<RelationshipRole?> onChanged;

  /// Nome da paciente (só o primeiro entra na frase).
  final String? patientName;

  @override
  State<RelationTreePicker> createState() => _RelationTreePickerState();
}

class _RelationTreePickerState extends State<RelationTreePicker> {
  bool _listOpen = false;
  bool _centered = false;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String? get _first {
    final n = widget.patientName?.trim();
    if (n == null || n.isEmpty) return null;
    return n.split(RegExp(r'\s+')).first;
  }

  void _pick(RelationshipRole role) =>
      widget.onChanged(widget.selected == role ? null : role);

  @override
  Widget build(BuildContext context) {
    final tone = _Tone.of(context);
    final theme = Theme.of(context);
    final sel = widget.selected;
    final animate = AppAnimations.shouldAnimate(context);
    final fast = AppAnimations.resolve(context, AppAnimations.standard);
    final node = sel == null ? null : _nodes.firstWhere((n) => n.role == sel);

    final phrase = Container(
      key: const Key('relation_phrase'),
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 50),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: sel == null ? null : tone.soft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: sel == null
              ? theme.colorScheme.outline
              : tone.node.withValues(alpha: 0.55),
          width: 1.5,
        ),
      ),
      child: sel == null
          ? Text(
              'Toque num lugar da árvore para escolher o vínculo.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            )
          : Row(children: [
              Container(
                width: 24,
                height: 24,
                decoration:
                    BoxDecoration(color: tone.node, shape: BoxShape.circle),
                child: const Icon(Icons.check_rounded,
                    size: 16, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      relationPhrase(sel, _first),
                      key: const Key('relation_phrase_text'),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: tone.text,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      node!.group,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ]),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedSwitcher(
          duration: fast,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.12), end: Offset.zero)
                  .animate(anim),
              child: child,
            ),
          ),
          child: KeyedSubtree(key: ValueKey(sel), child: phrase),
        ),
        const SizedBox(height: 12),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: theme.colorScheme.surfaceContainerLow,
            border: Border.all(
                color: theme.colorScheme.outline.withValues(alpha: 0.4)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: LayoutBuilder(
              builder: (context, box) {
                final g = _TreeGeometry.of(context);
                final tree = _Tree(
                  key: const Key('relation_tree'),
                  selected: sel,
                  node: node,
                  tone: tone,
                  animate: animate,
                  patientName: widget.patientName,
                  geo: g,
                  onPick: _pick,
                );
                final canvas =
                    SizedBox(width: g.width, height: g.height, child: tree);
                if (g.width <= box.maxWidth) {
                  return SizedBox(
                      height: g.height, child: Center(child: canvas));
                }
                // Não cabe: a árvore mantém o tamanho (letra legível) e rola
                // para os lados. Abre com a paciente INTEIRA à vista (círculo e
                // nome) e, havendo vínculo escolhido, o mais perto dele possível.
                if (!_centered) {
                  _centered = true;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!_scroll.hasClients) return;
                    final vw = box.maxWidth;
                    final patientLeft = g.px(244) - 24 - 8;
                    final patientRight = g.px(244) + 30 + 90 * g.s;
                    final desired = (node == null
                            ? g.px(244)
                            : (g.px(244) + g.px(node.x)) / 2) -
                        vw / 2;
                    final lo = patientRight - vw;
                    final hi = patientLeft;
                    final target = (lo <= hi ? desired.clamp(lo, hi) : lo)
                        .clamp(0.0, _scroll.position.maxScrollExtent);
                    _scroll.jumpTo(target.toDouble());
                  });
                }
                final surface = theme.colorScheme.surfaceContainerLow;
                Widget fade(bool left) => Positioned(
                      left: left ? 0 : null,
                      right: left ? null : 0,
                      top: 0,
                      bottom: 14,
                      width: 28,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          key: Key(left
                              ? 'relation_fade_left'
                              : 'relation_fade_right'),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: left
                                  ? Alignment.centerLeft
                                  : Alignment.centerRight,
                              end: left
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              colors: [surface, surface.withValues(alpha: 0)],
                            ),
                          ),
                        ),
                      ),
                    );
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                      child: Row(children: [
                        Icon(Icons.swipe_rounded,
                            size: 18,
                            color: theme.colorScheme.onSurfaceVariant),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Deslize para os lados para ver toda a família.',
                            key: const Key('relation_scroll_hint'),
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ]),
                    ),
                    SizedBox(
                      height: g.height + 14,
                      child: Stack(children: [
                        Scrollbar(
                          controller: _scroll,
                          thumbVisibility: true,
                          child: SingleChildScrollView(
                            key: const Key('relation_tree_scroll'),
                            controller: _scroll,
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            child: canvas,
                          ),
                        ),
                        // Bordas esmaecidas onde ainda há mais conteúdo.
                        ListenableBuilder(
                          listenable: _scroll,
                          builder: (context, _) {
                            final has = _scroll.hasClients &&
                                _scroll.position.hasContentDimensions;
                            final off = has ? _scroll.offset : 0.0;
                            final max =
                                has ? _scroll.position.maxScrollExtent : 1.0;
                            return Positioned.fill(
                              child: Stack(children: [
                                if (off > 1) fade(true),
                                if (off < max - 1) fade(false),
                              ]),
                            );
                          },
                        ),
                      ]),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 10),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: theme.colorScheme.outline),
          ),
          child: Column(children: [
            InkWell(
              key: const Key('relation_list_toggle'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => _listOpen = !_listOpen),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(children: [
                    const Icon(Icons.format_list_bulleted_rounded, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Escolher em lista',
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600)),
                    ),
                    Icon(_listOpen
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded),
                  ]),
                ),
              ),
            ),
            if (_listOpen)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: _RoleList(
                  selected: sel,
                  tone: tone,
                  onPick: _pick,
                ),
              ),
          ]),
        ),
      ],
    );
  }
}

class _RoleList extends StatelessWidget {
  const _RoleList(
      {required this.selected, required this.tone, required this.onPick});

  final RelationshipRole? selected;
  final _Tone tone;
  final ValueChanged<RelationshipRole> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final g in _groupOrder) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Text(g,
                style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700)),
          ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final n in _nodes.where((n) => n.group == g))
              Semantics(
                button: true,
                selected: selected == n.role,
                label: '${n.role.label}, grupo $g',
                excludeSemantics: true,
                child: InkWell(
                  key: Key('relation_list_${n.role.key}'),
                  borderRadius: BorderRadius.circular(99),
                  onTap: () => onPick(n.role),
                  child: Container(
                    constraints:
                        const BoxConstraints(minHeight: 48, minWidth: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected == n.role ? tone.node : null,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                          color: selected == n.role
                              ? tone.node
                              : theme.colorScheme.outline),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (selected == n.role) ...[
                        const Icon(Icons.check_rounded,
                            size: 15, color: Colors.white),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        n.role.label,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: selected == n.role ? Colors.white : null,
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
        ],
      ],
    );
  }
}

/// Medidas da árvore: crescem com a letra do aparelho (até ~1,3) para os
/// rótulos nunca ficarem miúdos nem se encostarem.
class _TreeGeometry {
  _TreeGeometry(this.s)
      : kx = 1.3 * s,
        ky = math.max(1.2, s);

  /// Escala da letra (1 a 1,3).
  final double s;
  final double kx;
  final double ky;

  static const labelSize = 12.0;

  static _TreeGeometry of(BuildContext context) {
    final raw = MediaQuery.textScalerOf(context).scale(labelSize) / labelSize;
    return _TreeGeometry(raw.clamp(1.0, 1.3));
  }

  double px(double x) => x * kx;
  double py(double y) => y * ky;
  double get width => 332 * kx + 56 * s;
  double get height => 452 * ky;
}

class _Tree extends StatelessWidget {
  const _Tree({
    super.key,
    required this.selected,
    required this.node,
    required this.tone,
    required this.animate,
    required this.patientName,
    required this.geo,
    required this.onPick,
  });

  final RelationshipRole? selected;
  final _Node? node;
  final _Tone tone;
  final bool animate;
  final String? patientName;
  final _TreeGeometry geo;
  final ValueChanged<RelationshipRole> onPick;

  String get _initials {
    final parts = (patientName ?? '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'PA';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // O texto da árvore já vem na escala certa (geo.s): o zoom do aparelho
    // entra uma vez só, nas medidas.
    final fixedText =
        MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(geo.s));
    final branch = node?.branch ?? '';
    final first = patientName?.trim().split(RegExp(r'\s+')).first;

    Widget painter(double t) => CustomPaint(
          size: Size(geo.width, geo.height),
          painter: _TreePainter(
              line: tone.line,
              hi: tone.node,
              branch: branch,
              progress: t,
              kx: geo.kx,
              ky: geo.ky),
        );

    return MediaQuery(
      data: fixedText,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(
          child: animate && branch.isNotEmpty
              ? TweenAnimationBuilder<double>(
                  key: ValueKey(selected),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  builder: (_, t, __) => painter(t),
                )
              : painter(1),
        ),
        Positioned(
          left: 8,
          right: 8,
          top: geo.py(382),
          height: geo.py(62),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tone.line),
            ),
          ),
        ),
        for (final t in _tagData)
          Positioned(
            left: geo.px(t.$2),
            top: geo.py(t.$3),
            child: Text(t.$1,
                key: ValueKey('relation_tree_label:${t.$1}'),
                style: TextStyle(
                  fontSize: _TreeGeometry.labelSize,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: theme.colorScheme.onSurfaceVariant,
                )),
          ),
        Positioned(
          left: geo.px(244) - 24,
          top: geo.py(232) - 24,
          child: ExcludeSemantics(
            child: Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                    colors: [Color(0xFF3166C6), Color(0xFF7B5CF6)]),
                border: Border.all(color: theme.colorScheme.surface, width: 3),
              ),
              child: Text(_initials,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700)),
            ),
          ),
        ),
        Positioned(
          left: geo.px(244) + 30,
          top: geo.py(232) - 20,
          width: geo.width - geo.px(244) - 34,
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(first ?? 'Paciente',
                    key: const ValueKey('relation_tree_label:nome'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: _TreeGeometry.labelSize,
                        fontWeight: FontWeight.w700)),
                if (first != null)
                  Text('paciente',
                      key: const ValueKey('relation_tree_label:paciente'),
                      style: TextStyle(
                          fontSize: _TreeGeometry.labelSize,
                          color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        ),
        for (final n in _nodes)
          _NodeButton(
            node: n,
            geo: geo,
            selected: selected == n.role,
            tone: tone,
            onTap: () => onPick(n.role),
          ),
      ]),
    );
  }
}

class _NodeButton extends StatelessWidget {
  const _NodeButton({
    required this.node,
    required this.geo,
    required this.selected,
    required this.tone,
    required this.onTap,
  });

  final _Node node;
  final _TreeGeometry geo;
  final bool selected;
  final _Tone tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = node.role.label;
    final isPill = node.shape == _Shape.pill;
    final on = selected;
    final cx = geo.px(node.x);
    final cy = geo.py(node.y);

    final labelStyle = TextStyle(
      fontSize: _TreeGeometry.labelSize,
      fontWeight: on ? FontWeight.w700 : FontWeight.w600,
      height: 1.2,
      color: on ? tone.text : theme.colorScheme.onSurface,
    );

    final Widget figure;
    if (isPill) {
      figure = Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: on ? tone.node : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
              color: on ? tone.node : theme.colorScheme.onSurfaceVariant,
              width: 2),
          boxShadow: on ? _ring() : null,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (on) ...[
            const Icon(Icons.check_rounded, size: 15, color: Colors.white),
            const SizedBox(width: 4),
          ],
          Text(label,
              key: ValueKey('relation_tree_label:$label'),
              maxLines: 1,
              softWrap: false,
              style: labelStyle.copyWith(
                  color: on ? Colors.white : theme.colorScheme.onSurface)),
        ]),
      );
    } else {
      figure = Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: on ? tone.node : theme.colorScheme.surface,
            shape: node.shape == _Shape.circle
                ? BoxShape.circle
                : BoxShape.rectangle,
            borderRadius:
                node.shape == _Shape.square ? BorderRadius.circular(5) : null,
            border: Border.all(
                color: on ? tone.node : theme.colorScheme.onSurfaceVariant,
                width: 2),
            boxShadow: on ? _ring() : null,
          ),
          child: on
              ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
              : null,
        ),
        const SizedBox(height: 2),
        Text(label,
            key: ValueKey('relation_tree_label:$label'),
            textAlign: TextAlign.center,
            maxLines: 1,
            softWrap: false,
            style: labelStyle),
      ]);
    }

    // Área de toque: nunca menor que 48 px, centrada no desenho.
    final w = isPill ? 190 * geo.s : math.max(48.0, 54 * geo.kx - 2);
    final h = isPill ? 52.0 : 36 + 2 + 12 * 1.2 * geo.s + 12;
    return Positioned(
      left: cx - w / 2,
      top: isPill ? cy - h / 2 : cy - 18 - 6,
      width: w,
      height: h,
      child: Semantics(
        button: true,
        selected: on,
        label: '$label, grupo ${node.group}',
        excludeSemantics: true,
        child: InkWell(
          key: Key('relation_node_${node.role.key}'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Align(
            alignment: isPill ? Alignment.center : Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.only(top: isPill ? 0 : 6),
              child: OverflowBox(
                maxWidth: isPill ? w : 130 * geo.s,
                child: figure,
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<BoxShadow> _ring() => [
        BoxShadow(color: tone.node.withValues(alpha: 0.25), spreadRadius: 4),
      ];
}
