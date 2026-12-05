import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../../core/theme/app_severity.dart';

import '../constellation/constellation_model.dart' show kConstellationIdle;

/// Linguagem da constelação para o resto da página do Mapa mental: fundo
/// noturno contínuo, painéis de vidro (alfa, sem BackdropFilter), trilhas de
/// luz, estrelas e entrada ao rolar. Psicóloga = sempre noturno; paciente =
/// a mesma estrutura na versão clara (ou noturna se o tema do app for escuro).

const Color kMapNavy = Color(0xFF0D1B3D);
const Color kMapNavy2 = Color(0xFF1A2130);
const Color kMapTeal = Color(0xFF00B2A9);
const Color kMapBlue = Color(0xFF3B82F6);
const Color kMapViolet = Color(0xFF7B5CF6);
const Color kMapInkDark = Color(0xFFEDF1FA);
const Color kMapInk2Dark = Color(0xFFB0BDD5);
const Color kMapInk3Dark = Color(0xFF8E9DB8);

/// Cores de fundo do mapa: o azul, em claro e escuro, para equipe e paciente.
class MapPalette {
  const MapPalette._({
    required this.dark,
    required this.gradient,
    required this.base,
    required this.veil,
    required this.panel,
  });

  final bool dark;

  /// Fundo do palco e da carga: topo, meio e base.
  final List<Color> gradient;

  /// Cor da página, sob a barra de gestos.
  final Color base;

  /// Véu atrás do bloco de baixo.
  final Color veil;

  /// Caixa do aviso de atualização.
  final Color panel;

  static const blueLight = MapPalette._(
    dark: false,
    gradient: [Color(0xFFFFFFFF), Color(0xFFF0F9FF), Color(0xFFEFF6FF)],
    base: Color(0xFFEFF6FF),
    veil: Color(0xFFF0F9FF),
    panel: Colors.white,
  );

  static const blueDark = MapPalette._(
    dark: true,
    gradient: [kMapNavy, kMapNavy2, kMapNavy],
    base: kMapNavy,
    veil: kMapNavy,
    panel: Color(0xFF1B2A52),
  );

  static MapPalette of({required bool dark}) => dark ? blueDark : blueLight;
}

/// Aparência já resolvida da tela do mapa (escolha da conta ou padrão).
class MapLook extends InheritedWidget {
  const MapLook({super.key, required this.palette, required super.child});

  final MapPalette palette;

  /// Sem escopo (palco ou carga usados sozinhos): equipe sempre no azul
  /// escuro; paciente segue o tema do app.
  static MapPalette resolve(BuildContext context, {required bool patient}) =>
      context.dependOnInheritedWidgetOfExactType<MapLook>()?.palette ??
      MapPalette.of(
          dark: !patient || Theme.of(context).brightness == Brightness.dark);

  @override
  bool updateShouldNotify(MapLook old) => old.palette != palette;
}

/// Informa aos widgets do mapa se estão sobre o fundo noturno.
class MapNight extends InheritedWidget {
  const MapNight({super.key, required this.dark, required super.child});

  final bool dark;

  /// Sem escopo (widget usado sozinho) = versão clara.
  static bool isDark(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MapNight>()?.dark ?? false;

  @override
  bool updateShouldNotify(MapNight old) => old.dark != dark;
}

/// Cor de TEXTO para uma cor de severidade: no escuro clareia até AA.
Color mapSeverityText(Color c, bool dark) =>
    dark ? Color.lerp(c, Colors.white, .52)! : mapInkOnLight(c);

/// Severidade a partir da chave do backend. Reconhece também
/// `severity_low/moderate/high` (gravadas pelo banco) além das chaves antigas
/// (green/yellow/amber/orange/red). Desconhecida = sem severidade.
AppSeverity mapSeverityOf(String? key) {
  switch (key?.trim().toLowerCase()) {
    case 'severity_low':
      return AppSeverity.low;
    case 'severity_moderate':
      return AppSeverity.moderate;
    case 'severity_high':
      return AppSeverity.high;
  }
  return AppSeverity.fromColorKey(key);
}

/// Número no formato pt-BR: vírgula, sem casas quando inteiro, 1 casa quando
/// não (20 → "20"; 4.8 → "4,8").
String mapFormatNumber(double v) {
  final r = (v * 10).round() / 10;
  if (r == r.roundToDouble()) return r.round().toString();
  return r.toStringAsFixed(1).replaceAll('.', ',');
}

/// Fração da trilha: escore / máximo real. Sem máximo = sem trilha (null).
double? mapTrailFraction(double? score, double? max) {
  if (score == null || max == null || max <= 0) return null;
  return (score / max).clamp(0.0, 1.0);
}

/// Escurece [c] até o texto ter contraste ≥ 4,5:1 sobre branco e sobre a
/// própria cor a 12% (fundo do número em destaque).
Color mapInkOnLight(Color c) {
  var t = 0.0;
  Color ink() => Color.lerp(c, Colors.black, t)!;
  bool ok(Color k) {
    final bg = Color.alphaBlend(c.withValues(alpha: .12), Colors.white);
    final l = k.computeLuminance();
    final lb = bg.computeLuminance();
    return (lb + .05) / (l + .05) >= 4.5;
  }

  while (!ok(ink()) && t < 1) {
    t += .05;
  }
  return ink();
}

/// Tema do conteúdo sobre o fundo noturno (textos, botões, divisores).
ThemeData mapNightTheme(ThemeData base) {
  const scheme = ColorScheme.dark(
    primary: Color(0xFF3FD0C7),
    onPrimary: kMapNavy,
    secondary: Color(0xFF3FD0C7),
    onSecondary: kMapNavy,
    tertiary: Color(0xFFA78BFA),
    surface: kMapNavy,
    onSurface: kMapInkDark,
    onSurfaceVariant: kMapInk2Dark,
    error: Color(0xFFFCA5A5),
    onError: kMapNavy,
    errorContainer: Color(0xFF4A1D24),
    onErrorContainer: Color(0xFFFECACA),
    outline: Color(0x33FFFFFF),
    outlineVariant: Color(0x24FFFFFF),
    surfaceContainerLowest: Color(0x0DFFFFFF),
    surfaceContainerLow: Color(0x0FFFFFFF),
    surfaceContainer: Color(0x14FFFFFF),
    surfaceContainerHigh: Color(0x1AFFFFFF),
    surfaceContainerHighest: Color(0x1FFFFFFF),
    primaryContainer: Color(0x333FD0C7),
    onPrimaryContainer: kMapInkDark,
  );
  return base.copyWith(
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: kMapNavy,
    textTheme: base.textTheme.apply(
      bodyColor: kMapInkDark,
      displayColor: kMapInkDark,
    ),
    dividerColor: const Color(0x24FFFFFF),
    dividerTheme: const DividerThemeData(color: Color(0x24FFFFFF)),
    listTileTheme: const ListTileThemeData(
      textColor: kMapInkDark,
      iconColor: kMapInk2Dark,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: const Color(0xFF3FD0C7),
        minimumSize: const Size(48, 48),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: const Color(0x14FFFFFF),
      labelStyle: const TextStyle(color: kMapInkDark),
      side: const BorderSide(color: Color(0x2EFFFFFF)),
    ),
  );
}

/// Cores de texto da página (títulos, apoio, discreto).
class MapInk {
  const MapInk._(this.text, this.text2, this.text3);
  final Color text;
  final Color text2;
  final Color text3;

  static MapInk of(BuildContext context) {
    if (MapNight.isDark(context)) {
      return const MapInk._(kMapInkDark, kMapInk2Dark, kMapInk3Dark);
    }
    final cs = Theme.of(context).colorScheme;
    return MapInk._(cs.onSurface, cs.onSurfaceVariant,
        cs.onSurfaceVariant.withValues(alpha: .85));
  }
}

/// Decoração de um sub-painel (dentro de um painel de vidro).
BoxDecoration mapSubPanelDecoration(
  BuildContext context, {
  double radius = 16,
  Color? accent,
}) {
  final dark = MapNight.isDark(context);
  return BoxDecoration(
    color: dark
        ? Colors.white.withValues(alpha: .04)
        : (accent ?? kMapBlue).withValues(alpha: .05),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color:
          dark ? Colors.white.withValues(alpha: .10) : const Color(0xFFE2E9F6),
    ),
  );
}

// ---------------------------------------------------------------- fundo

/// Fundo contínuo atrás de todo o conteúdo: gradiente, nebulosas e estrelas
/// pintados uma vez (nada anima).
class MapNightBackdrop extends StatelessWidget {
  const MapNightBackdrop({super.key, required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(painter: _BackdropPainter(dark: dark)),
        ),
      ),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter({required this.dark});

  final bool dark;
  Size? _starsFor;
  _Stars? _stars;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final base = dark
        ? const [kMapNavy, kMapNavy2, kMapNavy]
        : const [Color(0xFFFFFFFF), Color(0xFFF0F9FF), Color(0xFFEFF6FF)];
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          base,
          const [0, .5, 1],
        ),
    );
    final a = dark ? 1.0 : .45;
    // Nebulosas a cada ~900 px, alternando lado e cor.
    const colors = [kMapViolet, kMapTeal, kMapBlue];
    var i = 0;
    for (var y = 260.0; y < size.height; y += 900) {
      final c = colors[i % 3];
      final x = i.isEven ? size.width * .86 : size.width * .1;
      final r = size.width * .85;
      canvas.drawCircle(
        Offset(x, y),
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(x, y),
            r,
            [c.withValues(alpha: .20 * a), c.withValues(alpha: 0)],
          ),
      );
      i++;
    }
    if (!dark) return;
    if (_starsFor != size) {
      _starsFor = size;
      _stars = _makeStars(size);
    }
    canvas.drawRawPoints(
      ui.PointMode.points,
      _stars!.small,
      Paint()
        ..color = Colors.white.withValues(alpha: .5)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawRawPoints(
      ui.PointMode.points,
      _stars!.big,
      Paint()
        ..color = Colors.white.withValues(alpha: .8)
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
  }

  _Stars _makeStars(Size size) {
    var seed = 7;
    double next() {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      return seed / 0x7fffffff;
    }

    final n = math.min(420, (size.width * size.height / 9000).round());
    final small = Float32List(n * 2);
    final big = Float32List((n ~/ 6) * 2);
    for (var i = 0; i < n; i++) {
      small[i * 2] = next() * size.width;
      small[i * 2 + 1] = next() * size.height;
    }
    for (var i = 0; i < n ~/ 6; i++) {
      big[i * 2] = next() * size.width;
      big[i * 2 + 1] = next() * size.height;
    }
    return _Stars(small, big);
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => old.dark != dark;
}

/// Par de listas de pontos (estrelas pequenas e grandes).
class _Stars {
  _Stars(this.small, this.big);
  final Float32List small;
  final Float32List big;
}

// --------------------------------------------------------------- painel

/// Painel de vidro: alfa sobre o fundo, borda luminosa, linha de luz no topo e
/// halo na cor do módulo. Claro: branco 86% com sombra suave.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.accent = kMapTeal,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.radius = 16,
  });

  final Widget child;
  final Color accent;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = MapNight.isDark(context);
    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dark
              ? Colors.white.withValues(alpha: .055)
              : Colors.white.withValues(alpha: .86),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: dark
                ? Colors.white.withValues(alpha: .14)
                : const Color(0xFFE2E9F6),
          ),
          boxShadow: [
            BoxShadow(
              color: dark
                  ? accent.withValues(alpha: .16)
                  : kMapNavy.withValues(alpha: .06),
              blurRadius: dark ? 24 : 18,
              offset: dark ? Offset.zero : const Offset(0, 8),
            ),
          ],
        ),
        child: Stack(
          children: [
            Padding(padding: padding, child: child),
            Positioned(
              top: 0,
              left: radius,
              right: radius,
              height: 2,
              child: ExcludeSemantics(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        accent.withValues(alpha: 0),
                        accent.withValues(alpha: dark ? .9 : .55),
                        accent.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mini-nó: o mesmo orbe do palco em miniatura (substitui caixas de ícone).
class NodeIcon extends StatelessWidget {
  const NodeIcon({
    super.key,
    required this.icon,
    required this.accent,
    this.size = 38,
    this.off = false,
  });

  final IconData icon;
  final Color accent;
  final double size;
  final bool off;

  @override
  Widget build(BuildContext context) {
    final dark = MapNight.isDark(context);
    final c = off ? kConstellationIdle : accent;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: const Alignment(-.3, -.35),
            colors: [
              c.withValues(alpha: dark ? .55 : .26),
              c.withValues(alpha: dark ? .16 : .08),
            ],
          ),
          border: Border.all(
            color: c.withValues(alpha: off ? .5 : .75),
            width: 1.4,
          ),
          boxShadow: off
              ? null
              : [BoxShadow(color: c.withValues(alpha: .30), blurRadius: 10)],
        ),
        child: Icon(
          icon,
          size: size * .5,
          color: dark ? Colors.white : Color.lerp(c, kMapNavy, .35),
        ),
      ),
    );
  }
}

/// Cabeçalho de seção: mini-nó + título + subtítulo, com fio tracejado acima.
class MapSectionHeader extends StatelessWidget {
  const MapSectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.accent = kMapTeal,
    this.connector = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color accent;

  /// Fio tracejado de 22 px acima (liga uma seção à anterior).
  final bool connector;

  @override
  Widget build(BuildContext context) {
    final ink = MapInk.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (connector)
          ExcludeSemantics(
            child: SizedBox(
              height: 22,
              width: 38,
              child: CustomPaint(
                painter: _ConnectorPainter(
                  MapNight.isDark(context)
                      ? Colors.white.withValues(alpha: .28)
                      : const Color(0xFFB7C6E2),
                ),
              ),
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NodeIcon(icon: icon, accent: accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: ink.text,
                      ),
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: ink.text2,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ConnectorPainter extends CustomPainter {
  _ConnectorPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (var y = 0.0; y < size.height - 2; y += 6) {
      canvas.drawLine(
          Offset(size.width / 2, y), Offset(size.width / 2, y + 3), p);
    }
  }

  @override
  bool shouldRepaint(_ConnectorPainter old) => old.color != color;
}

// -------------------------------------------------------------- entrada

class _RevealScope extends InheritedWidget {
  const _RevealScope({
    required this.revealed,
    required this.instant,
    required super.child,
  });

  /// A seção já entrou (ou está entrando).
  final bool revealed;

  /// Entrou sem animar (já estava acima da tela / reduzir movimento): as
  /// trilhas e estrelas mostram o estado final, sem crescer fora da tela.
  final bool instant;

  static _RevealScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RevealScope>();

  @override
  bool updateShouldNotify(_RevealScope old) =>
      old.revealed != revealed || old.instant != instant;
}

/// Chave do fade de entrada (os testes procuram por ela).
const Key kMapRevealFadeKey = ValueKey('map-reveal-fade');

/// Entrada ao rolar: fade + subida de 16 px em 300 ms, uma vez, em cascata de
/// 55 ms entre os que aparecem juntos (teto 900 ms). Antes de entrar nada
/// anima; "reduzir movimento" mostra o estado final direto.
class MapReveal extends StatefulWidget {
  const MapReveal({super.key, required this.child});

  final Widget child;

  static int _batch = 0;
  static bool _resetScheduled = false;

  static int _slot() {
    final s = _batch++;
    if (!_resetScheduled) {
      _resetScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _batch = 0;
        _resetScheduled = false;
      });
    }
    return s;
  }

  /// A seção já entrou? (as trilhas de luz só crescem depois disso)
  static bool revealedOf(BuildContext context) =>
      _RevealScope.maybeOf(context)?.revealed ?? true;

  /// Entrou sem animação (estado final direto).
  static bool instantOf(BuildContext context) =>
      _RevealScope.maybeOf(context)?.instant ?? false;

  @override
  State<MapReveal> createState() => _MapRevealState();
}

class _MapRevealState extends State<MapReveal>
    with SingleTickerProviderStateMixin {
  AnimationController? _c;
  bool _revealed = false;
  bool _done = false;
  bool _instant = false;
  bool _queued = false;
  ScrollPosition? _pos;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _finish(instant: true, notify: false);
      return;
    }
    if (_done) return;
    final pos = Scrollable.maybeOf(context)?.position;
    if (pos != _pos) {
      _pos?.removeListener(_queueCheck);
      _pos = pos?..addListener(_queueCheck);
    }
    if (!_revealed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    }
  }

  /// Estado final: para o controller, solta o ouvinte de rolagem.
  void _finish({bool instant = false, bool notify = true}) {
    _pos?.removeListener(_queueCheck);
    _pos = null;
    _c?.stop();
    final changed = !_done || (instant && !_instant);
    _revealed = true;
    _done = true;
    _instant = _instant || instant;
    if (notify && changed && mounted) setState(() {});
  }

  /// O aviso de rolagem chega antes do layout: confere só depois do quadro.
  void _queueCheck() {
    if (_queued || _done) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      _check();
    });
  }

  /// Decide pela interseção real com a viewport (topo e base).
  void _check() {
    if (_done || !mounted) return;
    final ro = context.findRenderObject();
    if (ro is! RenderBox || !ro.attached || !ro.hasSize) return;
    final top = ro.localToGlobal(Offset.zero).dy;
    final bottom = top + ro.size.height;
    final h = MediaQuery.sizeOf(context).height;
    final visible = bottom > 0 && top < h - 24;
    if (!_revealed) {
      if (bottom <= 0) {
        // já ficou acima da tela (salto de rolagem): estado final, sem animar
        _finish(instant: true);
        return;
      }
      if (!visible) return;
      final delay = math.min(900 - 300, MapReveal._slot() * 55);
      final c = AnimationController(
        vsync: this,
        duration: Duration(milliseconds: 300 + delay),
      )..addStatusListener((st) {
          if (st == AnimationStatus.completed) _finish();
        });
      _c = c;
      setState(() => _revealed = true);
      c.forward();
    } else if (!visible) {
      // saiu da tela durante a entrada: vai ao final e para o controller
      _finish();
    }
  }

  @override
  void dispose() {
    _pos?.removeListener(_queueCheck);
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final Animation<double> curve;
    if (_done) {
      curve = const AlwaysStoppedAnimation<double>(1);
    } else if (c == null) {
      curve = const AlwaysStoppedAnimation<double>(0);
    } else {
      final total = c.duration!.inMilliseconds;
      curve = CurvedAnimation(
        parent: c,
        curve: Interval(1 - 300 / total, 1, curve: Curves.easeOutCubic),
      );
    }
    // Mesma árvore antes, durante e depois da entrada (os filhos não são
    // recriados quando ela termina).
    return _RevealScope(
      revealed: _revealed,
      instant: _instant,
      child: FadeTransition(
        key: kMapRevealFadeKey,
        opacity: curve,
        alwaysIncludeSemantics: true,
        child: AnimatedBuilder(
          animation: curve,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, 16 * (1 - curve.value)),
            child: child,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- trilha

/// Barra como trilha de luz: trilho de 4 px, preenchimento em gradiente, cabeça
/// branca de 8 px e brilho (blur estático) proporcional a [glow] (0..1).
class LightTrailBar extends StatelessWidget {
  const LightTrailBar({
    super.key,
    required this.fraction,
    required this.color,
    this.glow = .5,
    this.compact = false,
  });

  /// Versão enxuta (resumo por módulo): trilho e cabeça menores.
  final bool compact;
  final double fraction;
  final Color color;
  final double glow;

  @override
  Widget build(BuildContext context) {
    final dark = MapNight.isDark(context);
    final f = fraction.clamp(0.0, 1.0);
    final animate = !MediaQuery.disableAnimationsOf(context);
    final revealed = MapReveal.revealedOf(context);
    final instant = MapReveal.instantOf(context);

    // Claro: trilho de 7 px com marcas, cabeça de 14 px com anel colorido.
    final th = dark ? 4.0 : (compact ? 5.0 : 7.0);
    final head = dark ? 8.0 : (compact ? 10.0 : 14.0);
    Widget build(double t) => SizedBox(
          height: dark ? 14 : (compact ? 16 : 22),
          child: LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth * f * t;
              return Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(
                    height: th,
                    decoration: BoxDecoration(
                      color: dark
                          ? Colors.white.withValues(alpha: .10)
                          : color.withValues(alpha: .13),
                      borderRadius: BorderRadius.circular(th / 2),
                    ),
                  ),
                  Container(
                    width: w,
                    height: th,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(th / 2),
                      gradient: LinearGradient(
                        colors: [
                          dark
                              ? color.withValues(alpha: .45)
                              : Color.lerp(color, Colors.white, .45)!,
                          color,
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: .20 + .35 * glow),
                          blurRadius: 2 + 14 * glow,
                        ),
                      ],
                    ),
                  ),
                  if (f > 0)
                    Positioned(
                      left: (w - head / 2).clamp(0.0, math.max(0.0, box.maxWidth - head)),
                      child: Container(
                        width: head,
                        height: head,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          border: dark
                              ? null
                              : Border.all(color: color, width: compact ? 2.5 : 3),
                          boxShadow: [
                            BoxShadow(
                              color: color.withValues(alpha: .8),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        );

    if (!animate || instant) return build(1);
    if (!revealed) return build(0);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => build(t),
    );
  }
}

// ------------------------------------------------------ medidor / número

/// Medidor de 0 a 10 em pílulas coloridas (check-in). Decorativo: o valor
/// já está no texto ao lado.
class PillMeter extends StatelessWidget {
  const PillMeter({
    super.key,
    required this.value,
    required this.color,
    this.max = 10,
  });

  final num value;
  final Color color;
  final int max;

  @override
  Widget build(BuildContext context) {
    final dark = MapNight.isDark(context);
    final on = value.round().clamp(0, max);
    return ExcludeSemantics(
      child: SizedBox(
        height: 18,
        child: Row(
          children: [
            for (var i = 0; i < max; i++) ...[
              if (i > 0) const SizedBox(width: 3),
              Expanded(
                child: Container(
                  height: 10,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    color: i < on
                        ? null
                        : (dark
                            ? Colors.white.withValues(alpha: .10)
                            : color.withValues(alpha: .13)),
                    gradient: i < on
                        ? LinearGradient(colors: [
                            Color.lerp(
                                color, Colors.white, .35 * (1 - i / max))!,
                            color,
                          ])
                        : null,
                    boxShadow: i < on && i == on - 1
                        ? [
                            BoxShadow(
                              color: color.withValues(alpha: .55),
                              blurRadius: 8,
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Número de pontuação em destaque: pílula com a cor da severidade a 12% e
/// texto escurecido até AA (claro) ou clareado (escuro).
class ScoreBadge extends StatelessWidget {
  const ScoreBadge({
    super.key,
    required this.text,
    required this.color,
    this.suffix,
  });

  final String text;
  final Color color;

  /// Ex.: "de 36" (máximo real), em texto menor ao lado do número.
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    final dark = MapNight.isDark(context);
    final theme = Theme.of(context);
    final ink = mapSeverityText(color, dark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? .16 : .12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: .45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            text,
            style: theme.textTheme.titleSmall?.copyWith(
              color: ink,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (suffix != null) ...[
            const SizedBox(width: 4),
            Text(
              suffix!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Mini-nó numerado (ranking): disco com anel de luz e halo.
class RankNode extends StatelessWidget {
  const RankNode({super.key, required this.rank, required this.color});

  final int rank;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final dark = MapNight.isDark(context);
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: dark ? .22 : .12),
        border: Border.all(color: color, width: 2),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: .35), blurRadius: 8),
        ],
      ),
      child: Text(
        '$rank',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: mapSeverityText(color, dark),
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }
}

// ------------------------------------------------------------- estrela

/// Chip de hipótese/foco: pílula com estrela de 4 pontas.
class StarChip extends StatelessWidget {
  const StarChip({super.key, required this.label, this.accent = kMapTeal});

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final dark = MapNight.isDark(context);
    final ink = MapInk.of(context);
    final animate = !MediaQuery.disableAnimationsOf(context) &&
        MapReveal.revealedOf(context) &&
        !MapReveal.instantOf(context);
    Widget star(double t) => Transform.rotate(
          angle: (1 - t) * math.pi / 2,
          child: Transform.scale(
            scale: .4 + .6 * t,
            child: CustomPaint(
              size: const Size(14, 14),
              painter: _StarPainter(dark ? Colors.white : accent, accent),
            ),
          ),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: accent.withValues(alpha: dark ? .14 : .10),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: accent.withValues(alpha: dark ? .5 : .45)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: animate
                  ? TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOutBack,
                      builder: (context, t, _) => star(t.clamp(0.0, 1.0)),
                    )
                  : star(1),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: ink.text,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StarPainter extends CustomPainter {
  _StarPainter(this.core, this.glow);
  final Color core;
  final Color glow;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final k = r * .28;
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + k * .4, c.dy - k * .4, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx + k * .4, c.dy + k * .4, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx - k * .4, c.dy + k * .4, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx - k * .4, c.dy - k * .4, c.dx, c.dy - r)
      ..close();
    canvas.drawCircle(c, r, Paint()..color = glow.withValues(alpha: .25));
    canvas.drawPath(path, Paint()..color = core);
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.core != core || old.glow != glow;
}

// --------------------------------------------------------------- pílula

/// Gradiente da pílula selecionada: tons da marca escurecidos para o texto
/// branco ter contraste ≥ 4,5:1 em todo o gradiente.
const List<Color> kMapPillGradient = [
  Color(0xFF00796F),
  Color(0xFF0369A1),
  Color(0xFF2547C9),
];

/// Pílula de camada (Núcleo/História/Plano): a mesma do palco e das abas.
class MapLayerPill extends StatelessWidget {
  const MapLayerPill({
    super.key,
    required this.label,
    required this.selected,
    required this.dark,
    required this.onTap,
    this.height = 44,
    this.compact = false,
  });

  final String label;
  final bool selected;
  final bool dark;
  final VoidCallback onTap;
  final double height;

  /// Margem curta, para três pílulas dividirem a largura na mesma linha.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : kMapNavy;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: height,
          padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            gradient: selected
                ? const LinearGradient(colors: kMapPillGradient)
                : null,
            color: selected
                ? null
                : (dark ? Colors.white.withValues(alpha: .08) : Colors.white),
            border: Border.all(
              color: selected
                  ? Colors.transparent
                  : (dark
                      ? Colors.white.withValues(alpha: .18)
                      : const Color(0xFFCBD7EC)),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // "Plano de tratamento" quebra em duas linhas, não estoura.
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                    color: selected ? Colors.white : fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------- vazio e aviso (vidro)

/// Estado vazio: mini-nó apagado + título, mensagem e dica (textos do app).
class MapEmptyPanel extends StatelessWidget {
  const MapEmptyPanel({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.hint,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final ink = MapInk.of(context);
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      alignment: Alignment.topCenter,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          NodeIcon(icon: icon, accent: kConstellationIdle, size: 52, off: true),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: ink.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: ink.text2, height: 1.4),
          ),
          if (hint != null) ...[
            const SizedBox(height: 6),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: ink.text3, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

/// Aviso informativo em vidro (Visão integrada / validação).
class MapInfoBanner extends StatelessWidget {
  const MapInfoBanner({
    super.key,
    required this.message,
    required this.icon,
    this.title,
    this.accent = kMapBlue,
  });

  final String message;
  final IconData icon;
  final String? title;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final ink = MapInk.of(context);
    final theme = Theme.of(context);
    return GlassPanel(
      accent: accent,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NodeIcon(icon: icon, accent: accent, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(
                    title!,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: ink.text,
                    ),
                  ),
                if (title != null) const SizedBox(height: 2),
                Text(
                  message,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(height: 1.45, color: ink.text2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
