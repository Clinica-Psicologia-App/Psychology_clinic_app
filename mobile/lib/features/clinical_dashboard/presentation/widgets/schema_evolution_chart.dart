import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/clay_card.dart';
import '../../../results/domain/schema_activation.dart';
import '../../domain/schema_evolution.dart';
import '../../providers/schema_evolution_provider.dart';

/// Frase de apoio no topo da seção (texto fixo; ver T5.5).
const String kSchemaEvolutionHint =
    'Média de cada esquema em cada aplicação. Acima da linha = ativado.';

String _fmt(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

String _fmtDate(DateTime? d) {
  if (d == null) return 's/ data';
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}/${two(l.month)}/${two(l.year % 100)}';
}

/// Seção "Evolução por esquema" do Histórico comparativo (só YSQ).
class SchemaEvolutionSection extends ConsumerWidget {
  const SchemaEvolutionSection({super.key, required this.query});

  final SchemaEvolutionQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(schemaEvolutionProvider(query));
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => const SizedBox.shrink(),
      data: (evolution) => SchemaEvolutionView(evolution: evolution),
    );
  }
}

/// Conteúdo da seção (sem dependência de provider, para teste e render).
class SchemaEvolutionView extends StatelessWidget {
  const SchemaEvolutionView({super.key, required this.evolution});

  final SchemaEvolution evolution;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activated =
        evolution.series.where((s) => s.activatedNow).toList(growable: false);
    final others =
        evolution.series.where((s) => !s.activatedNow).toList(growable: false);
    final latestUnread = evolution.latestUnreadDate;
    final earlierSkipped = evolution.skippedEarlierDates;
    final newestRead = evolution.applications.isEmpty
        ? null
        : evolution.applications.last.date;
    final mayBeMissing = evolution.currentMayBeMissing;
    final activatedTitle = !mayBeMissing
        ? 'Ativados na última aplicação'
        : 'Ativados na aplicação de ${_fmtDate(newestRead)}';

    Widget notice(String text) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: ClayCard(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline,
                      size: 20, color: theme.colorScheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text(text, style: theme.textTheme.bodyMedium)),
                ],
              ),
            ),
          ),
        );

    Widget group(String title, List<SchemaEvolutionSeries> list) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
            child: Text(
              '$title (${list.length})',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          LayoutBuilder(
            builder: (context, c) {
              const gap = 10.0;
              final cols = c.maxWidth >= 1000
                  ? 3
                  : c.maxWidth >= 600
                      ? 2
                      : 1;
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final s in list)
                    SizedBox(
                      width: w,
                      child: _SchemaEvolutionCard(
                        series: s,
                        applications: evolution.applications,
                        currentLabel: mayBeMissing ? 'última lida' : 'agora',
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 12, 2, 0),
          child: Text(
            'Evolução por esquema',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            kSchemaEvolutionHint,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        if (latestUnread != null)
          notice(
            'Não foi possível ler a aplicação de ${_fmtDate(latestUnread)}; '
            'o gráfico mostra as anteriores.',
          ),
        if (evolution.undatedUnreadCount > 0)
          notice(
            evolution.undatedUnreadCount == 1
                ? 'Uma aplicação não pôde ser lida; o gráfico mostra as que '
                    'foram lidas.'
                : 'Algumas aplicações não puderam ser lidas; o gráfico mostra '
                    'as que foram lidas.',
          ),
        if (earlierSkipped.isNotEmpty)
          notice(
            earlierSkipped.length == 1
                ? 'A aplicação de ${_fmtDate(earlierSkipped.first)} não pôde '
                    'ser lida e ficou fora do gráfico.'
                : 'As aplicações de '
                    '${earlierSkipped.map(_fmtDate).join(', ')} não puderam '
                    'ser lidas e ficaram fora do gráfico.',
          ),
        if (!evolution.canCompare && evolution.applications.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ClayCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Só há uma aplicação concluída. O gráfico aparece a partir '
                  'da 2ª aplicação.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ),
          )
        else ...[
          if (activated.isNotEmpty) group(activatedTitle, activated),
          if (others.isNotEmpty) group('Demais esquemas', others),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}

class _SchemaEvolutionCard extends StatelessWidget {
  const _SchemaEvolutionCard({
    required this.series,
    required this.applications,
    required this.currentLabel,
  });

  final SchemaEvolutionSeries series;
  final List<SchemaEvolutionApplication> applications;
  final String currentLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = series.delta;
    final change = d.abs() < 0.05
        ? 'sem mudança'
        : d > 0
            ? 'subiu ${_fmt(d)}'
            : 'caiu ${_fmt(-d)}';
    return ClayCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              series.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              'Antes ${_fmt(series.first.average)} · '
              '$currentLabel ${_fmt(series.last.average)} · $change',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 118,
              width: double.infinity,
              child: Semantics(
                label: '${series.name}: ${series.points.length} aplicações, '
                    'de ${_fmt(series.first.average)} para '
                    '${_fmt(series.last.average)}. Limiar de ativação '
                    '${_fmt(kSchemaActivationThreshold)}.',
                child: ExcludeSemantics(
                  child: CustomPaint(
                    painter: _EvolutionPainter(
                      points: series.points,
                      dates: [for (final a in applications) a.date],
                      line: theme.colorScheme.primary,
                      surface: theme.colorScheme.surface,
                      grid: theme.colorScheme.outlineVariant,
                      text: theme.colorScheme.onSurfaceVariant,
                      strong: theme.colorScheme.onSurface,
                      baseStyle: theme.textTheme.bodySmall ??
                          const TextStyle(fontSize: 12),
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

class _EvolutionPainter extends CustomPainter {
  _EvolutionPainter({
    required this.points,
    required this.dates,
    required this.line,
    required this.surface,
    required this.grid,
    required this.text,
    required this.strong,
    required this.baseStyle,
  });

  final List<SchemaEvolutionPoint> points;
  final List<DateTime?> dates;
  final Color line;
  final Color surface;
  final Color grid;
  final Color text;
  final Color strong;
  final TextStyle baseStyle;

  static const double _min = 1;
  static const double _max = 6;

  TextPainter _tp(String s, {Color? color, bool bold = false, double? size}) {
    return TextPainter(
      text: TextSpan(
        text: s,
        style: baseStyle.copyWith(
          color: color ?? text,
          fontSize: size ?? 11,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          height: 1.1,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 18.0;
    const right = 58.0;
    const top = 14.0;
    const bottom = 18.0;
    final plot = Rect.fromLTRB(
      left,
      top,
      math.max(left + 1, size.width - right),
      math.max(top + 1, size.height - bottom),
    );
    double yOf(double v) =>
        plot.bottom - (v - _min) / (_max - _min) * plot.height;
    final n = dates.length;
    double xOf(int i) => n <= 1
        ? plot.center.dx
        : plot.left + 14 + i * ((plot.width - 28) / (n - 1));

    // Faixa "ativado" (acima do limiar) e moldura da escala 1–6.
    final yT = yOf(kSchemaActivationThreshold);
    canvas.drawRect(
      Rect.fromLTRB(plot.left, plot.top, plot.right, yT),
      Paint()..color = line.withValues(alpha: 0.08),
    );
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    canvas.drawLine(plot.bottomLeft, plot.bottomRight, gridPaint);
    final t6 = _tp('6');
    t6.paint(canvas, Offset(left - 4 - t6.width, plot.top - t6.height / 2));
    final t1 = _tp('1');
    t1.paint(canvas, Offset(left - 4 - t1.width, plot.bottom - t1.height - 1));

    // Linha do limiar, tracejada, com rótulo escrito.
    final dash = Paint()
      ..color = strong.withValues(alpha: 0.7)
      ..strokeWidth = 1.2;
    for (var x = plot.left; x < plot.right; x += 7) {
      canvas.drawLine(
        Offset(x, yT),
        Offset(math.min(x + 4, plot.right), yT),
        dash,
      );
    }
    // Rótulo do limiar escrito ao lado da linha (fora da área dos pontos).
    final l1 = _tp(
      'limiar ${_fmt(kSchemaActivationThreshold)}',
      color: strong,
      bold: true,
      size: 10,
    );
    final l2 = _tp('= ativado', color: strong, bold: true, size: 10);
    l1.paint(canvas, Offset(plot.right + 4, yT - l1.height));
    l2.paint(canvas, Offset(plot.right + 4, yT + 1));

    // Linha e pontos.
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final p = Offset(xOf(points[i].applicationIndex), yOf(points[i].average));
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round,
    );
    final showAllValues = points.length <= 4;
    for (var i = 0; i < points.length; i++) {
      final pt = points[i];
      final c = Offset(xOf(pt.applicationIndex), yOf(pt.average));
      canvas.drawCircle(c, 5, Paint()..color = pt.activated ? line : surface);
      canvas.drawCircle(
        c,
        5,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      final isEdge = i == 0 || i == points.length - 1;
      if (showAllValues || isEdge) {
        final v = _tp(_fmt(pt.average), color: strong, bold: true);
        final above = c.dy - v.height - 7 >= 0;
        final dy = above ? c.dy - v.height - 6 : c.dy + 7;
        final dx = (c.dx - v.width / 2).clamp(0.0, size.width - v.width);
        v.paint(canvas, Offset(dx, dy));
      }
    }

    // Eixo: datas das aplicações (todas se couberem; senão primeira/última).
    final slot = n <= 1 ? plot.width : (plot.width - 28) / (n - 1);
    final labelAll = slot >= 46;
    for (var i = 0; i < n; i++) {
      if (!labelAll && i != 0 && i != n - 1) continue;
      final d = _tp(_fmtDate(dates[i]), size: 10);
      final dx = (xOf(i) - d.width / 2).clamp(0.0, size.width - d.width);
      d.paint(canvas, Offset(dx, plot.bottom + 4));
    }
  }

  @override
  bool shouldRepaint(covariant _EvolutionPainter old) =>
      old.points != points ||
      old.dates != dates ||
      old.line != line ||
      old.strong != strong;
}
