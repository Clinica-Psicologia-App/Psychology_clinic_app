import 'dart:math' as math;
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_animations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../domain/exercise_definitions_data.dart';
import '../domain/psychoeducation_module.dart';
import '../providers/psychoeducation_providers.dart';
import '../../../shared/widgets/brand_loading.dart';
import 'psychoeducation_exercise_page.dart';
import 'psychoeducation_routes.dart';
import '../../../shared/widgets/app_header/app_form_bar.dart';

// Duração padrão das transições de página.
const _kPageDuration = Duration(milliseconds: 320);
const _kPageCurve = Curves.easeInOutCubic;

/// Leitor de um módulo de psicoeducação: apresentação → cards → fechamento,
/// numa jornada paginada.
///
/// [staffView] deve ser `true` apenas na rota do psicólogo — é o único
/// contexto onde o botão "Fazer exercício" é exibido.
class PsychoeducationModulePage extends ConsumerStatefulWidget {
  const PsychoeducationModulePage({
    super.key,
    required this.moduleId,
    this.staffView = false,
    this.initialCard,
  });

  final String moduleId;
  final bool staffView;

  /// Card em que o módulo abre (1 = primeiro card). A apresentação é a página
  /// 0, então o número do card é também o índice da página.
  final int? initialCard;

  @override
  ConsumerState<PsychoeducationModulePage> createState() =>
      _PsychoeducationModulePageState();
}

class _PsychoeducationModulePageState
    extends ConsumerState<PsychoeducationModulePage> {
  late final int _initialPage =
      (widget.initialCard ?? 0) < 0 ? 0 : (widget.initialCard ?? 0);
  late final _controller = PageController(initialPage: _initialPage);
  late int _page = _initialPage;
  bool _preloaded = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // Precarrega todas as imagens do módulo em background assim que o widget
  // recebe os dados — reduz o tempo de espera ao navegar pelos cards.
  void _preloadImages(PsychoeducationModule module) {
    if (_preloaded) return;
    _preloaded = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final urls = <String>[
        if (module.coverUrl != null) module.coverUrl!,
        for (final c in module.cards)
          if (c.imageUrl != null) c.imageUrl!,
      ];
      for (final url in urls) {
        precacheImage(CachedNetworkImageProvider(url), context);
      }
    });
  }

  /// Próximo módulo na ordem da jornada (nulo no último).
  PsychoeducationModule? _nextModule(
      List<PsychoeducationModule> all, PsychoeducationModule current) {
    final later = all.where((m) => m.number > current.number).toList()
      ..sort((a, b) => a.number.compareTo(b.number));
    return later.isEmpty ? null : later.first;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(psychoeducationJourneyProvider);
    final module = async.valueOrNull
        ?.where((m) => m.id == widget.moduleId)
        .cast<PsychoeducationModule?>()
        .firstOrNull;

    if (async.isLoading) {
      return const Scaffold(body: BrandLoader());
    }
    if (module == null) {
      return const Scaffold(
        appBar: AppFormBar(title: ''),
        body: Center(child: Text('Módulo não encontrado.')),
      );
    }

    _preloadImages(module);

    final color = module.color;
    final theme = Theme.of(context);

    final pages = <Widget>[
      _IntroPage(module: module),
      for (var i = 0; i < module.cards.length; i++)
        _CardPage(
          card: module.cards[i],
          index: i,
          total: module.cards.length,
          color: color,
        ),
      if (module.closing != null)
        _ClosingPage(
          text: module.closing!,
          color: color,
          next: _nextModule(async.valueOrNull!, module),
          staffView: widget.staffView,
        ),
    ];
    final total = pages.length;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppFormBar(
        title: module.title,
        subtitle: '${module.stage} · Módulo ${module.number}',
      ),
      body: Column(
        children: [
          _SegmentBar(page: _page, total: total, color: color),
          Expanded(
            child: PageView.builder(
              controller: _controller,
              onPageChanged: (i) => setState(() => _page = i),
              itemCount: total,
              itemBuilder: (context, index) {
                return AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    double offset = 0;
                    if (_controller.position.haveDimensions) {
                      offset = (_controller.page! - index).abs().clamp(0.0, 1.0);
                    }
                    final scale = 1.0 - offset * 0.06;
                    final opacity = 1.0 - offset * 0.35;
                    return Transform.scale(
                      scale: scale,
                      child: Opacity(opacity: opacity, child: child),
                    );
                  },
                  child: pages[index],
                );
              },
            ),
          ),
          _BottomBar(
            page: _page,
            total: total,
            color: color,
            hasExercise: widget.staffView &&
                kExerciseDefinitions.containsKey(module.number),
            onBack: _page == 0
                ? null
                : () => _controller.previousPage(
                      duration: _kPageDuration,
                      curve: _kPageCurve,
                    ),
            onNext: _page == total - 1
                ? () => Navigator.of(context).maybePop()
                : () => _controller.nextPage(
                      duration: _kPageDuration,
                      curve: _kPageCurve,
                    ),
            onExercise: _page == total - 1
                ? () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) =>
                          PsychoeducationExercisePage(module: module),
                    ))
                : null,
            isLast: _page == total - 1,
          ),
        ],
      ),
    );
  }
}

/// Progresso do leitor em segmentos (um por página), só enquanto lê.
class _SegmentBar extends StatelessWidget {
  const _SegmentBar(
      {required this.page, required this.total, required this.color});
  final int page;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final off = color.withValues(alpha: 0.16);
    return Semantics(
      label: 'Página ${page + 1} de $total',
      child: _narrow(Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.xs),
        child: ExcludeSemantics(
          child: Row(
            children: [
              for (var i = 0; i < total; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: AnimatedContainer(
                    duration: AppAnimations.resolve(
                        context, AppAnimations.standard),
                    height: 5,
                    decoration: BoxDecoration(
                      color: i <= page ? color : off,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      )),
    );
  }
}

/// Largura máxima do conteúdo de leitura (web): centralizado.
const _kReadWidth = 720.0;

Widget _narrow(Widget child) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _kReadWidth),
        child: child,
      ),
    );

/// Texto de leitura: letra 17 e entrelinha folgada.
TextStyle? _readStyle(ThemeData theme, {Color? color}) =>
    theme.textTheme.bodyLarge?.copyWith(
      fontSize: 17,
      height: 1.55,
      color: color ?? theme.colorScheme.onSurface,
    );

class _IntroPage extends StatelessWidget {
  const _IntroPage({required this.module});
  final PsychoeducationModule module;

  @override
  Widget build(BuildContext context) {
    final coverUrl = module.coverUrl;
    if (coverUrl != null) {
      return _ImageCard(
        imageUrl: coverUrl,
        label: module.stage,
        title: module.title,
        color: module.color,
      );
    }
    final theme = Theme.of(context);
    final color = module.color;
    return _narrow(SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpacing.lg),
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [color, color.withValues(alpha: 0.7)],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text('${module.number}',
                style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(module.stage.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                  color: color, fontWeight: FontWeight.w800, letterSpacing: 1)),
          const SizedBox(height: 4),
          Text(module.title,
              style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800, color: theme.colorScheme.onSurface)),
          if (module.presentation != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(module.presentation!, style: _readStyle(theme)),
          ],
        ],
      ),
    ));
  }
}

class _CardPage extends StatelessWidget {
  const _CardPage({
    required this.card,
    required this.index,
    required this.total,
    required this.color,
  });
  final PsychoeducationCard card;
  final int index;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (card.imageUrl != null) {
      return _ImageCard(
        imageUrl: card.imageUrl!,
        label: 'Card ${index + 1} de $total',
        title: card.title,
        color: color,
      );
    }
    final theme = Theme.of(context);
    return _narrow(SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.xl),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: theme.shadowColor.withValues(alpha: 0.06),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('CARD ${index + 1} DE $total',
                    style: theme.textTheme.labelSmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1)),
                const SizedBox(height: 6),
                Text(card.title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurface)),
                if (card.patientText != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(card.patientText!, style: _readStyle(theme)),
                ],
              ],
            ),
          ),
          if (card.reflection != null)
            _Box(
              icon: Icons.lightbulb_outline_rounded,
              label: 'Reflexão',
              text: card.reflection!,
              color: color,
            ),
          if (card.exercise != null)
            _Box(
              icon: Icons.edit_note,
              label: 'Exercício',
              text: card.exercise!,
              color: AppColors.turquoise,
            ),
        ],
      ),
    ));
  }
}

class _ImageCard extends StatelessWidget {
  const _ImageCard({
    required this.imageUrl,
    this.label,
    this.title,
    this.color,
  });
  final String imageUrl;
  final String? label;
  final String? title;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? AppColors.purple;

    return InteractiveViewer(
      minScale: 1.0,
      maxScale: 4.0,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Fundo embaçado — mesma imagem com blur para preencher as barras
          // laterais/superiores sem cortar o conteúdo.
          CachedNetworkImage(
            imageUrl: imageUrl,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            placeholder: (_, __) => Container(color: accent.withValues(alpha: 0.08)),
            errorWidget: (_, __, ___) => const SizedBox.shrink(),
          ),
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              color: Colors.black.withValues(alpha: 0.35),
            ),
          ),
          // Imagem principal em contain — nunca corta o conteúdo
          CachedNetworkImage(
            imageUrl: imageUrl,
            fit: BoxFit.contain,
            width: double.infinity,
            height: double.infinity,
            placeholder: (_, __) => _ImagePlaceholder(color: accent),
            errorWidget: (_, __, ___) => _ImageError(color: accent),
          ),
          // Dica de zoom
          Positioned(
            top: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.zoom_in, size: 12, color: Colors.white),
                  SizedBox(width: 3),
                  Text(
                    'Pinça para ampliar',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: color.withValues(alpha: 0.08),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 36,
              height: 36,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Carregando imagem…',
              style: TextStyle(
                color: color.withValues(alpha: 0.7),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImageError extends StatelessWidget {
  const _ImageError({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: color.withValues(alpha: 0.06),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.image_not_supported_outlined, size: 40, color: color.withValues(alpha: 0.5)),
            const SizedBox(height: 8),
            Text(
              'Imagem indisponível',
              style: TextStyle(
                color: color.withValues(alpha: 0.6),
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({
    required this.icon,
    required this.label,
    required this.text,
    required this.color,
  });
  final IconData icon;
  final String label;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.lg),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Text(label,
                style: theme.textTheme.labelLarge
                    ?.copyWith(color: color, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 6),
          Text(text, style: _readStyle(theme)),
        ],
      ),
    );
  }
}

/// Fechamento do módulo: celebração única (anel e marca que se desenham, sem
/// movimento quando o aparelho pede para reduzir) e, se houver, o módulo a
/// seguir. Não guarda nem mostra progresso: o app não registra módulos lidos.
class _ClosingPage extends StatelessWidget {
  const _ClosingPage({
    required this.text,
    required this.color,
    required this.staffView,
    this.next,
  });
  final String text;
  final Color color;
  final bool staffView;
  final PsychoeducationModule? next;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = next;
    return _narrow(SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.xl),
          Container(
            padding: const EdgeInsets.all(AppSpacing.xl),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: theme.shadowColor.withValues(alpha: 0.06),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                _Celebration(color: color),
                const SizedBox(height: AppSpacing.sm),
                Text('Módulo concluído',
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: AppSpacing.sm),
                Text(text,
                    textAlign: TextAlign.center, style: _readStyle(theme)),
              ],
            ),
          ),
          if (n != null) ...[
            const SizedBox(height: AppSpacing.md),
            Material(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => context.pushReplacement(staffView
                    ? PsychoeducationRoutes.psychologistModule(n.id)
                    : PsychoeducationRoutes.patientModule(n.id)),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 64),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: n.color,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text('${n.number}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('A seguir',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                      color:
                                          theme.colorScheme.onSurfaceVariant)),
                              Text(n.title,
                                  style: theme.textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded,
                            color: theme.colorScheme.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ));
  }
}

/// Anel e marca de "concluído" que se desenham uma vez, com pontos ao redor.
class _Celebration extends StatefulWidget {
  const _Celebration({required this.color});
  final Color color;

  @override
  State<_Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<_Celebration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: AppAnimations.celebration);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppAnimations.shouldAnimate(context)) {
      _c.forward();
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          width: 112,
          height: 112,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) =>
                CustomPaint(painter: _CelebrationPainter(widget.color, _c.value)),
          ),
        ),
      );
}

class _CelebrationPainter extends CustomPainter {
  _CelebrationPainter(this.color, this.t);
  final Color color;
  final double t;

  static const _dots = [
    Color(0xFF00B2A9),
    Color(0xFF7B5CF6),
    Color(0xFFF59E0B),
    Color(0xFF3B82F6),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final ring = Curves.easeOutCubic.transform((t / 0.6).clamp(0.0, 1.0));
    final tick = Curves.easeOutCubic.transform(((t - 0.4) / 0.4).clamp(0.0, 1.0));
    final dots = Curves.easeOut.transform(((t - 0.5) / 0.5).clamp(0.0, 1.0));
    const teal = Color(0xFF00B2A9);

    final ringPaint = Paint()
      ..color = teal
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: c, radius: 34), -1.5708,
        6.28319 * ring, false, ringPaint);

    final path = Path()
      ..moveTo(c.dx - 14, c.dy + 1)
      ..lineTo(c.dx - 4, c.dy + 11)
      ..lineTo(c.dx + 16, c.dy - 10);
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * tick), ringPaint);
    }

    for (var i = 0; i < 10; i++) {
      final a = i * 36 * 3.14159265 / 180;
      final r = 46 + (1 - dots) * -10;
      final pos = Offset(c.dx + _cos(a) * r, c.dy + _sin(a) * r);
      canvas.drawCircle(
        pos,
        (i.isOdd ? 3.0 : 4.5) * dots,
        Paint()..color = _dots[i % 4].withValues(alpha: dots),
      );
    }
  }

  static double _cos(double a) => math.cos(a);
  static double _sin(double a) => math.sin(a);

  @override
  bool shouldRepaint(_CelebrationPainter old) => old.t != t || old.color != color;
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.page,
    required this.total,
    required this.color,
    required this.onBack,
    required this.onNext,
    required this.isLast,
    required this.hasExercise,
    this.onExercise,
  });
  final int page;
  final int total;
  final Color color;
  final VoidCallback? onBack;
  final VoidCallback onNext;
  final bool isLast;
  final bool hasExercise;
  final VoidCallback? onExercise;

  @override
  Widget build(BuildContext context) {
    final showExerciseButton = isLast && hasExercise;
    const minSize = Size(0, 52);
    return SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _kReadWidth),
          child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showExerciseButton) ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onExercise,
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Fazer exercício'),
                  style: FilledButton.styleFrom(
                      backgroundColor: color, minimumSize: minSize),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onBack,
                    style: OutlinedButton.styleFrom(minimumSize: minSize),
                    child: const Text('Voltar'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: showExerciseButton
                      ? TextButton(
                          onPressed: onNext,
                          style: TextButton.styleFrom(minimumSize: minSize),
                          child: const Text('Concluir'),
                        )
                      : FilledButton(
                          onPressed: onNext,
                          style: FilledButton.styleFrom(
                              backgroundColor: color, minimumSize: minSize),
                          child: Text(isLast ? 'Concluir' : 'Avançar'),
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
        ),
      ),
    );
  }
}
