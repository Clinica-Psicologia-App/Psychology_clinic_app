import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/check_in_diary_stats.dart';
import '../../domain/check_in_evolution.dart';
import '../../domain/patient_check_in.dart';
import 'check_in_evolution_widgets.dart' show scaleColor;
import 'mood_face.dart';

const _weekdayAbbr = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];

// ─────────────────────────────────────────────────────────────────────────────
// Capa — o que o paciente já escreveu, e como o humor vem andando
// ─────────────────────────────────────────────────────────────────────────────

class CheckInDiaryCover extends StatelessWidget {
  const CheckInDiaryCover({
    super.key,
    required this.stats,
    this.days,
    this.points,
  });

  final CheckInDiaryStats stats;

  /// Os últimos 14 dias e o humor de cada um (média do dia; nulo = sem
  /// check-in). Quando vêm, o fio vira o gráfico de 14 dias com os dias em
  /// branco marcados.
  final List<DateTime>? days;
  final List<double?>? points;

  @override
  Widget build(BuildContext context) {
    final pages = stats.total == 1
        ? '1 página escrita'
        : '${stats.total} páginas escritas';

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0E5C63), Color(0xFF12857E), Color(0xFF15A79A)],
          stops: [0, 0.55, 1],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0E5C63).withValues(alpha: 0.3),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'MEU DIÁRIO',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              ),
              const Spacer(),
              if (stats.streakDays >= 2) _StreakChip(days: stats.streakDays),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            pages,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              height: 1.1,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Cada linha aqui é sua. Nada se perde entre uma sessão e outra.',
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: Colors.white.withValues(alpha: 0.75),
            ),
          ),
          if (points != null && days != null && points!.any((p) => p != null)) ...[
            const SizedBox(height: 16),
            _MoodChart14(days: days!, points: points!),
          ] else if (points == null && stats.hasSeries) ...[
            const SizedBox(height: 16),
            _MoodThread(stats: stats),
          ],
        ],
      ),
    );
  }
}

class _StreakChip extends StatelessWidget {
  const _StreakChip({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.local_fire_department_rounded,
            size: 13,
            color: Color(0xFFFFC107),
          ),
          const SizedBox(width: 4),
          Text(
            '$days dias seguidos',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _MoodThread extends StatelessWidget {
  const _MoodThread({required this.stats});

  final CheckInDiaryStats stats;

  String? get _trendLabel => switch (stats.trend) {
        MoodTrend.rising => 'em alta nos últimos dias',
        MoodTrend.steady => 'estável nos últimos dias',
        MoodTrend.falling => 'mais baixo nos últimos dias',
        null => null,
      };

  @override
  Widget build(BuildContext context) {
    final trend = _trendLabel;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'SEU HUMOR',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              ),
              const Spacer(),
              if (trend != null)
                Text(
                  trend,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF7FFFD4),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 42,
            child: CustomPaint(
              painter: _MoodThreadPainter(stats.moodSeries),
              size: Size.infinite,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Seu humor — últimos 14 dias": um ponto por dia, faixas nos dias sem
/// check-in e o último dia com o valor em destaque.
class _MoodChart14 extends StatelessWidget {
  const _MoodChart14({required this.days, required this.points});

  final List<DateTime> days;
  final List<double?> points;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style;
    final last = points.lastIndexWhere((p) => p != null);
    final lastValue = last < 0 ? null : points[last]!;
    return Semantics(
      label: 'Seu humor nos últimos 14 dias'
          '${lastValue == null ? '' : ', último registro ${oneDecimal(lastValue)}'}',
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'SEU HUMOR',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: Colors.white.withValues(alpha: 0.6),
                  ),
                ),
                const Spacer(),
                const Text(
                  'últimos 14 dias',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF7FFFD4),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 92,
              width: double.infinity,
              child: CustomPaint(
                painter: _Mood14Painter(
                  days: days,
                  points: points,
                  labelStyle: base.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                  badgeStyle: base.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0E5C63),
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

class _Mood14Painter extends CustomPainter {
  _Mood14Painter({
    required this.days,
    required this.points,
    required this.labelStyle,
    required this.badgeStyle,
  });

  final List<DateTime> days;
  final List<double?> points;
  final TextStyle labelStyle;
  final TextStyle badgeStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final n = points.length;
    if (n == 0) return;
    const top = 20.0;
    const bottom = 18.0;
    final h = size.height - top - bottom;
    final step = size.width / n;
    double x(int i) => (i + 0.5) * step;
    double y(double v) => top + (1 - v / 10) * h;

    // Dias sem check-in.
    final band = Paint()..color = Colors.white.withValues(alpha: 0.10);
    for (var i = 0; i < n; i++) {
      if (points[i] == null) {
        canvas.drawRect(
          Rect.fromLTWH(i * step + 1, 2, step - 2, size.height - bottom - 2),
          band,
        );
      }
    }
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..strokeWidth = 1;
    for (final v in const [0.0, 5.0, 10.0]) {
      canvas.drawLine(Offset(0, y(v)), Offset(size.width, y(v)), grid);
    }

    final line = Paint()
      ..color = const Color(0xFF7FFFD4)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < n - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      if (a != null && b != null) {
        canvas.drawLine(Offset(x(i), y(a)), Offset(x(i + 1), y(b)), line);
      }
    }
    final dot = Paint()..color = const Color(0xFF7FFFD4);
    final last = points.lastIndexWhere((p) => p != null);
    for (var i = 0; i < n; i++) {
      final v = points[i];
      if (v != null && i != last) canvas.drawCircle(Offset(x(i), y(v)), 3.4, dot);
    }
    if (last >= 0) {
      final v = points[last]!;
      canvas.drawCircle(Offset(x(last), y(v)), 8, Paint()..color = const Color(0xFF7FFFD4));
      canvas.drawCircle(
        Offset(x(last), y(v)),
        8,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      final text = v == v.roundToDouble() ? '${v.round()}' : oneDecimal(v);
      final tp = TextPainter(
        text: TextSpan(text: text, style: badgeStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final bw = tp.width + 12;
      final bx = (x(last) - bw / 2).clamp(0.0, size.width - bw);
      final by = (y(v) - 12 - 20).clamp(0.0, size.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(bx, by, bw, 20), const Radius.circular(7)),
        Paint()..color = Colors.white,
      );
      tp.paint(canvas, Offset(bx + 6, by + (20 - tp.height) / 2));
    }

    // Número do dia, de dois em dois.
    for (var i = 0; i < n; i += 2) {
      final tp = TextPainter(
        text: TextSpan(text: '${days[i].day}', style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x(i) - tp.width / 2, size.height - tp.height - 1));
    }
  }

  @override
  bool shouldRepaint(_Mood14Painter old) =>
      old.points != points || old.days != days || old.labelStyle != labelStyle;
}

class _MoodThreadPainter extends CustomPainter {
  _MoodThreadPainter(this.values);

  final List<int> values;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final dx = size.width / (values.length - 1);
    // Normaliza pelo intervalo observado: numa escala fixa de 0 a 10 a linha
    // fica quase reta e não conta nada. O que interessa é a forma da variação.
    final lo = values.reduce(math.min).toDouble();
    final hi = values.reduce(math.max).toDouble();
    final span = (hi - lo) < 1 ? 1.0 : hi - lo;

    Offset at(int i) => Offset(
          i * dx,
          size.height - 5 - ((values[i] - lo) / span) * (size.height - 12),
        );

    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      final p0 = at(i - 1);
      final p1 = at(i);
      final midX = (p0.dx + p1.dx) / 2;
      path.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x557FFFD4), Color(0x007FFFD4)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF7FFFD4)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );

    final last = at(values.length - 1);
    canvas.drawCircle(last, 4.5, Paint()..color = Colors.white);
    canvas.drawCircle(last, 2.6, Paint()..color = const Color(0xFF12857E));
  }

  @override
  bool shouldRepaint(_MoodThreadPainter old) => old.values != values;
}

// ─────────────────────────────────────────────────────────────────────────────
// Página em branco — convite de hoje
// ─────────────────────────────────────────────────────────────────────────────

class CheckInBlankPage extends StatelessWidget {
  const CheckInBlankPage({super.key, required this.onWrite});

  final VoidCallback onWrite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onWrite,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppColors.turquoise.withValues(alpha: 0.45),
              width: 1.4,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.turquoise.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.edit_note_rounded,
                  color: AppColors.turquoise,
                  size: 24,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'A página de hoje está em branco',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const _RuledLines(),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: AppColors.turquoise,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Escrever',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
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

class _RuledLines extends StatelessWidget {
  const _RuledLines();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final factor in [1.0, 0.72])
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: FractionallySizedBox(
              widthFactor: factor,
              child: Container(
                height: 1.5,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Divisor de mês — os capítulos do caderno
// ─────────────────────────────────────────────────────────────────────────────

class CheckInMonthDivider extends StatelessWidget {
  const CheckInMonthDivider({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
      child: Row(
        children: [
          Text(
            label.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    theme.colorScheme.outline,
                    theme.colorScheme.outline.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Página do diário
// ─────────────────────────────────────────────────────────────────────────────

class CheckInDiaryEntry extends StatelessWidget {
  const CheckInDiaryEntry({
    super.key,
    required this.checkIn,
    required this.onTap,
    this.isToday = false,
    this.isLast = false,
    this.showScores = true,
  });

  final PatientCheckIn checkIn;
  final VoidCallback onTap;

  /// Os 5 indicadores (Hum, Ans, Ene, Son, Est) na linha do registro. A visão
  /// do psicólogo os deixa para o detalhe, mantendo a lista compacta.
  final bool showScores;

  /// Página de hoje: ganha borda turquesa e o selo "hoje".
  final bool isToday;

  /// Última página do caderno — o fio para de descer.
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = checkIn.checkedInAt.toLocal();
    final mood = checkIn.moodScore;
    final tone =
        mood == null ? theme.colorScheme.outline : scaleColor(CheckInScale.mood);
    final notes = checkIn.notes?.trim() ?? '';

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Data + fio que costura as páginas.
          SizedBox(
            width: 44,
            child: Column(
              children: [
                Text(
                  at.day.toString().padLeft(2, '0'),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1,
                  ),
                ),
                Text(
                  _weekdayAbbr[at.weekday - 1],
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: theme.colorScheme.outline.withValues(alpha: 0.8),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Material(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isToday
                            ? AppColors.turquoise.withValues(alpha: 0.5)
                            : theme.colorScheme.outline,
                        width: isToday ? 1.4 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (mood != null)
                              Container(
                                width: 32,
                                height: 32,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: tone.withValues(alpha: 0.13),
                                  shape: BoxShape.circle,
                                ),
                                child: MoodFace(score: mood, size: 20),
                              ),
                            if (mood != null) const SizedBox(width: 9),
                            Text(
                              _hhmm(at),
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            if (isToday) ...[
                              const SizedBox(width: 6),
                              const _TodayTag(),
                            ],
                          ],
                        ),
                        if (showScores) ...[
                          const SizedBox(height: 8),
                          // As cinco notas numa linha própria; quebram se a
                          // tela for estreita ou a letra grande.
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            runSpacing: 4,
                            children: [
                              CheckInMiniScore(scale: CheckInScale.mood, value: checkIn.moodScore),
                              CheckInMiniScore(scale: CheckInScale.anxiety, value: checkIn.anxietyScore),
                              CheckInMiniScore(scale: CheckInScale.energy, value: checkIn.energyScore),
                              CheckInMiniScore(scale: CheckInScale.sleep, value: checkIn.sleepScore),
                              CheckInMiniScore(scale: CheckInScale.stress, value: checkIn.stressScore),
                            ],
                          ),
                        ],
                        if (notes.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          // Filete de citação: como é borda, acompanha sozinho
                          // a altura do texto, sem medir nada.
                          Container(
                            padding: const EdgeInsets.only(left: 10),
                            decoration: BoxDecoration(
                              border: Border(
                                left: BorderSide(
                                  color: tone.withValues(alpha: 0.4),
                                  width: 3,
                                ),
                              ),
                            ),
                            child: Text(
                              notes,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontSize: 13,
                                height: 1.45,
                                fontStyle: FontStyle.italic,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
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

  static String _hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';
}

class _TodayTag extends StatelessWidget {
  const _TodayTag();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.turquoise.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Text(
        'hoje',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: AppColors.turquoise,
        ),
      ),
    );
  }
}

/// Nota de margem: o número pequeno, colorido pela valência da dimensão.
class CheckInMiniScore extends StatelessWidget {
  const CheckInMiniScore({super.key, required this.scale, required this.value});

  final CheckInScale scale;
  final int? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final v = value;
    if (v == null) return const SizedBox.shrink();
    // A cor é da escala (a mesma dos gráficos), não do valor.
    final color = scaleColor(scale);

    return Padding(
      padding: const EdgeInsets.only(left: 5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 26,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              '$v',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 2),
          SizedBox(
            width: 26,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: (v / 10).clamp(0.0, 1.0),
                minHeight: 3,
                backgroundColor: color.withValues(alpha: 0.18),
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            scale.short,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 8,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
