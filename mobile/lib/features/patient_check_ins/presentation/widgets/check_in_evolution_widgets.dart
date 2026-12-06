import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_animations.dart';
import '../../domain/check_in_evolution.dart';
import '../../domain/patient_check_in.dart';

/// Cor de cada escala nos gráficos (identidade, não valência).
Color scaleColor(CheckInScale s) => switch (s) {
      CheckInScale.mood => const Color(0xFF0F9F8A),
      CheckInScale.anxiety => const Color(0xFF7C5CF6),
      CheckInScale.energy => const Color(0xFFE07B0B),
      CheckInScale.sleep => const Color(0xFF3B82F6),
      CheckInScale.stress => const Color(0xFFD6336C),
    };

const _navy = Color(0xFF0B1B3F);
const _tabBlue = Color(0xFF2F5FC4);

/// "−2,3" / "+3,4": diferença com sinal e vírgula.
String signed(double v) {
  final r = double.parse(v.toStringAsFixed(1));
  if (r == 0) return '0,0';
  return '${r > 0 ? '+' : '−'}${oneDecimal(r.abs())}';
}

// ── Seletor segmentado ──────────────────────────────────────────────────────

/// Abas e janelas de tempo: pastilha que marca a opção atual (alvo de 48 px).
class CheckInSegmented<T> extends StatelessWidget {
  const CheckInSegmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.filled = false,
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  /// `true`: a opção atual vai em azul cheio (abas); `false`: pastilha clara.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final duration = AppAnimations.resolve(context, AppAnimations.fast);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          for (final (value, label) in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: value == selected,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onChanged(value),
                  child: AnimatedContainer(
                    duration: duration,
                    constraints: const BoxConstraints(minHeight: 44),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: value == selected
                          ? (filled ? _tabBlue : theme.colorScheme.surface)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: value == selected
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: value == selected
                            ? (filled
                                ? Colors.white
                                : theme.colorScheme.onSurface)
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Resumo e legenda ────────────────────────────────────────────────────────

class EvolutionSummary extends StatelessWidget {
  const EvolutionSummary({super.key, required this.evolution});

  final CheckInEvolution evolution;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final bold = base?.copyWith(
      fontWeight: FontWeight.w800,
      color: theme.colorScheme.onSurface,
      fontSize: 17,
    );
    final n = evolution.checkInCount;
    final d = evolution.daysWithout;
    final prev = evolution.range.days;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(style: base, children: [
            TextSpan(text: '$n', style: bold),
            TextSpan(text: n == 1 ? ' check-in' : ' check-ins'),
            const TextSpan(text: ' · '),
            TextSpan(text: '$d', style: bold),
            TextSpan(text: d == 1 ? ' dia sem check-in' : ' dias sem check-in'),
          ]),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _Legend(
              swatch: Container(
                width: 16,
                height: 14,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              label: 'dia sem check-in',
            ),
            _Legend(
              swatch: SizedBox(
                width: 22,
                height: 2,
                child: CustomPaint(painter: _DashSwatch(theme.colorScheme.outline)),
              ),
              label: 'média do período',
            ),
            if (evolution.hasPrevious)
              _Legend(
                swatch: SizedBox(
                  width: 34,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.arrow_drop_up,
                          size: 16, color: theme.colorScheme.onSurfaceVariant),
                      Icon(Icons.arrow_drop_down,
                          size: 16, color: theme.colorScheme.onSurfaceVariant),
                    ],
                  ),
                ),
                label: 'diferença para os ${prev ?? 0} dias anteriores',
              ),
          ],
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.swatch, required this.label});
  final Widget swatch;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        swatch,
        const SizedBox(width: 6),
        Flexible(
          child: Text(label,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ),
      ],
    );
  }
}

class _DashSwatch extends CustomPainter {
  _DashSwatch(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2;
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, 1), Offset(math.min(x + 3, size.width), 1), p);
    }
  }

  @override
  bool shouldRepaint(_DashSwatch old) => old.color != color;
}

// ── Gráfico de uma escala ───────────────────────────────────────────────────

class EvolutionChartCard extends StatelessWidget {
  const EvolutionChartCard({
    super.key,
    required this.evolution,
    required this.scale,
    required this.selected,
    required this.onSelect,
  });

  final CheckInEvolution evolution;
  final CheckInScale scale;

  /// Índice do dia marcado nos cinco gráficos (nulo = nenhum).
  final int? selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stats = evolution.stats[scale]!;
    final color = scaleColor(scale);
    final avg = stats.average;
    final delta = stats.delta;
    final first = evolution.days.first;
    final last = evolution.days.last;

    final semantics = StringBuffer(scale.label)
      ..write(': ')
      ..write(avg == null ? 'sem registros no período' : 'média ${oneDecimal(avg)}');
    if (delta != null) {
      semantics.write(', ${delta >= 0 ? 'acima' : 'abaixo'} em '
          '${oneDecimal(delta.abs())} do período anterior');
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Título e média: se não couberem lado a lado, a média desce para a
          // linha de baixo; o título nunca quebra no meio da palavra.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            spacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration:
                        BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Text(scale.label,
                      softWrap: false,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800)),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text('média ',
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                  Text(avg == null ? '—' : oneDecimal(avg),
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  if (delta != null) ...[
                    const SizedBox(width: 8),
                    _DeltaPill(delta: delta),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Semantics(
            label: semantics.toString(),
            child: LayoutBuilder(builder: (context, c) {
              void pick(double dx) {
                final i = _nearestWithData(dx, c.maxWidth, stats.values);
                if (i != null) onSelect(i);
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => pick(d.localPosition.dx),
                onHorizontalDragUpdate: (d) => pick(d.localPosition.dx),
                child: SizedBox(
                  height: 112,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: EvolutionChartPainter(
                      values: stats.values,
                      average: avg,
                      color: color,
                      selected: selected,
                      gapColor: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.9),
                      gridColor:
                          theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
                      avgColor: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                      surface: theme.colorScheme.surface,
                      badgeColor: _navy,
                      labelStyle: theme.textTheme.labelLarge,
                    ),
                  ),
                ),
              );
            }),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(dayMonthLabel(first),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              Text(dayMonthLabel(last),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Índice do dia com check-in mais perto de [dx]; nulo se não houver nenhum.
int? _nearestWithData(double dx, double width, List<double?> values) {
  final n = values.length;
  if (n == 0) return null;
  final step = (width - _kPadH * 2) / n;
  int? best;
  var bestDist = double.infinity;
  for (var i = 0; i < n; i++) {
    if (values[i] == null) continue;
    final x = _kPadH + (i + 0.5) * step;
    final d = (x - dx).abs();
    if (d < bestDist) {
      bestDist = d;
      best = i;
    }
  }
  return best;
}

const _kPadH = 4.0;

class _DeltaPill extends StatelessWidget {
  const _DeltaPill({required this.delta});
  final double delta;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = double.parse(delta.toStringAsFixed(1));
    final icon = r > 0
        ? Icons.arrow_drop_up
        : (r < 0 ? Icons.arrow_drop_down : Icons.remove);
    return Semantics(
      label: r == 0
          ? 'sem diferença'
          : '${r > 0 ? 'acima' : 'abaixo'} ${oneDecimal(r.abs())}',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 3, 9, 3),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
              Text(
                oneDecimal(r.abs()),
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EvolutionChartPainter extends CustomPainter {
  EvolutionChartPainter({
    required this.values,
    required this.average,
    required this.color,
    required this.selected,
    required this.gapColor,
    required this.gridColor,
    required this.avgColor,
    required this.surface,
    required this.badgeColor,
    this.labelStyle,
  });

  final TextStyle? labelStyle;
  final List<double?> values;
  final double? average;
  final Color color;
  final int? selected;
  final Color gapColor;
  final Color gridColor;
  final Color avgColor;
  final Color surface;
  final Color badgeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final n = values.length;
    if (n == 0) return;
    const top = 22.0;
    const bottom = 6.0;
    final w = size.width - _kPadH * 2;
    final h = size.height - top - bottom;
    final step = w / n;
    double x(int i) => _kPadH + (i + 0.5) * step;
    double y(num v) => top + (1 - v / 10) * h;

    // Dias sem check-in: faixa cinza (dias seguidos viram uma faixa só).
    final gap = Paint()..color = gapColor;
    var i = 0;
    while (i < n) {
      if (values[i] != null) {
        i++;
        continue;
      }
      var j = i;
      while (j + 1 < n && values[j + 1] == null) {
        j++;
      }
      canvas.drawRect(
        Rect.fromLTRB(_kPadH + i * step, 4, _kPadH + (j + 1) * step, size.height - bottom),
        gap,
      );
      i = j + 1;
    }

    // Linhas de referência 0, 5 e 10.
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final v in const [0, 5, 10]) {
      canvas.drawLine(Offset(_kPadH, y(v)), Offset(size.width - _kPadH, y(v)), grid);
    }

    // Média do período (tracejada).
    if (average != null) {
      final p = Paint()
        ..color = avgColor
        ..strokeWidth = 1.5;
      final yy = y(average!);
      for (var dx = _kPadH; dx < size.width - _kPadH; dx += 8) {
        canvas.drawLine(Offset(dx, yy),
            Offset(math.min(dx + 4, size.width - _kPadH), yy), p);
      }
    }

    // Linhas só entre dias seguidos com check-in; pontos em todos.
    final line = Paint()
      ..color = color
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    for (var k = 0; k < n - 1; k++) {
      final a = values[k];
      final b = values[k + 1];
      if (a != null && b != null) {
        canvas.drawLine(Offset(x(k), y(a)), Offset(x(k + 1), y(b)), line);
      }
    }
    final r = (step * 0.38).clamp(1.6, 4.2);
    final dot = Paint()..color = color;
    for (var k = 0; k < n; k++) {
      final v = values[k];
      if (v != null) canvas.drawCircle(Offset(x(k), y(v)), r, dot);
    }

    // Dia marcado: linha vertical, anel e etiqueta com o valor.
    final s = selected;
    if (s != null && s >= 0 && s < n && values[s] != null) {
      final v = values[s]!;
      final sx = x(s);
      canvas.drawLine(
        Offset(sx, 4),
        Offset(sx, size.height - bottom),
        Paint()
          ..color = badgeColor.withValues(alpha: 0.55)
          ..strokeWidth = 1.5,
      );
      canvas.drawCircle(Offset(sx, y(v)), 8, Paint()..color = surface);
      canvas.drawCircle(
        Offset(sx, y(v)),
        8,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: v == v.roundToDouble() ? '${v.round()}' : oneDecimal(v),
          style: (labelStyle ?? const TextStyle()).copyWith(
              color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final bw = tp.width + 14;
      var bx = sx - bw / 2;
      bx = bx.clamp(0.0, size.width - bw);
      final badgeTop = (y(v) - 12 - 22).clamp(0.0, size.height - 22);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(bx, badgeTop, bw, 22), const Radius.circular(8)),
        Paint()..color = badgeColor,
      );
      tp.paint(canvas, Offset(bx + 7, badgeTop + (22 - tp.height) / 2));
    }
  }

  @override
  bool shouldRepaint(EvolutionChartPainter old) =>
      old.values != values ||
      old.average != average ||
      old.selected != selected ||
      old.color != color ||
      old.gapColor != gapColor ||
      old.labelStyle != labelStyle;
}

// ── Emoções e modos mais frequentes ─────────────────────────────────────────

class FrequencyCard extends StatelessWidget {
  const FrequencyCard({
    super.key,
    required this.title,
    required this.items,
    required this.color,
    this.compact = false,
  });

  final String title;
  final List<CountedItem> items;
  final Color color;

  /// Sem cartão próprio (dentro de outro bloco).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (items.isEmpty) return const SizedBox.shrink();
    final max = items.map((e) => e.count).reduce(math.max);
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        for (final it in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(it.label, style: theme.textTheme.bodyMedium),
                      if (it.nickname != null)
                        Text('"${it.nickname}"',
                            style: theme.textTheme.bodySmall?.copyWith(
                                fontStyle: FontStyle.italic,
                                color: const Color(0xFF2F5FC4))),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 5,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: it.count / max,
                      minHeight: 8,
                      backgroundColor: color.withValues(alpha: 0.15),
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 34,
                  child: Text('${it.count}×',
                      textAlign: TextAlign.right,
                      style: theme.textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
      ],
    );
    if (compact) return body;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: body,
    );
  }
}

// ── Dia marcado: cartão (celular) ───────────────────────────────────────────

class SelectedDayCard extends StatelessWidget {
  const SelectedDayCard({
    super.key,
    required this.checkIn,
    required this.onOpen,
  });

  final PatientCheckIn checkIn;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = checkIn.checkedInAt.toLocal();
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(at), alwaysUse24HourFormat: true);
    return Material(
      color: theme.colorScheme.surface,
      elevation: 8,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${shortDayLabel(at)} · $time',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final s in CheckInScale.values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _MiniScore(
                          scale: s, value: s.valueOf(checkIn)),
                    ),
                  ),
                const SizedBox(width: 4),
                FilledButton(
                  onPressed: onOpen,
                  style: FilledButton.styleFrom(
                    backgroundColor: _navy,
                    minimumSize: const Size(0, 52),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  child: const Text('Abrir o dia'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniScore extends StatelessWidget {
  const _MiniScore({required this.scale, required this.value});
  final CheckInScale scale;
  final int? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = scaleColor(scale);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(value == null ? '—' : '$value',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: ((value ?? 0) / 10).clamp(0.0, 1.0),
            minHeight: 3,
            backgroundColor: color.withValues(alpha: 0.18),
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(scale.short,
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ),
      ],
    );
  }
}

// ── Lista: dias sem check-in entre dois registros ───────────────────────────

class CheckInGapNote extends StatelessWidget {
  const CheckInGapNote({super.key, required this.days});
  final int days;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 52, bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: theme.colorScheme.outlineVariant,
            style: BorderStyle.solid,
          ),
        ),
        child: Text(
          days == 1 ? '1 dia sem check-in' : '$days dias sem check-in',
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

/// Botão "Anterior/Seguinte" do detalhe: data do vizinho e seta.
class CheckInNeighborButton extends StatelessWidget {
  const CheckInNeighborButton({
    super.key,
    required this.checkIn,
    required this.next,
    required this.onTap,
  });

  final PatientCheckIn? checkIn;
  final bool next;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = checkIn;
    final label = c == null ? (next ? 'Seguinte' : 'Anterior') : shortDayLabel(c.checkedInAt);
    final icon = Icon(next ? Icons.chevron_right : Icons.chevron_left, size: 20);
    return Semantics(
      button: true,
      enabled: c != null,
      label: '${next ? 'Check-in seguinte' : 'Check-in anterior'}'
          '${c == null ? ', não há' : ', $label'}',
      child: ExcludeSemantics(
        child: OutlinedButton(
          onPressed: c == null ? null : onTap,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!next) icon,
              Flexible(
                child: Text(label,
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ),
              if (next) icon,
            ],
          ),
        ),
      ),
    );
  }
}
