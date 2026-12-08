import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/check_in_evolution.dart';
import '../../domain/patient_check_in.dart';
import 'check_in_diary_widgets.dart';
import 'check_in_evolution_widgets.dart' show scaleColor;
import 'mood_face.dart';

const _weekdayAbbr = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];

/// Segunda-feira da semana de [day].
DateTime weekStartOf(DateTime day) {
  final d = dayOf(day);
  return DateTime(d.year, d.month, d.day - (d.weekday - 1));
}

/// "30 nov – 6 dez".
String weekRangeLabel(DateTime start) {
  final end = DateTime(start.year, start.month, start.day + 6);
  return '${dayMonthLabel(start)} – ${dayMonthLabel(end)}';
}

String weekTitle(int offset) => switch (offset) {
      0 => 'Esta semana',
      -1 => 'Semana passada',
      _ => '${-offset} semanas atrás',
    };

// ── Cabeçalho da semana ─────────────────────────────────────────────────────

class CheckInWeekHeader extends StatelessWidget {
  const CheckInWeekHeader({
    super.key,
    required this.offset,
    required this.start,
    required this.onPrevious,
    required this.onNext,
  });

  final int offset;
  final DateTime start;
  final VoidCallback onPrevious;

  /// Nulo na semana atual (não há semana depois).
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(weekTitle(offset),
              style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant)),
        ),
        Flexible(
          child: Text(weekRangeLabel(start),
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ),
        const SizedBox(width: 6),
        _ArrowButton(
          icon: Icons.chevron_left,
          label: 'Semana anterior',
          onTap: onPrevious,
        ),
        _ArrowButton(
          icon: Icons.chevron_right,
          label: 'Próxima semana',
          onTap: onNext,
        ),
      ],
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton(
      {required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      child: ExcludeSemantics(
        child: IconButton(
          onPressed: onTap,
          icon: Icon(icon),
          style: IconButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor:
                onTap == null ? Colors.transparent : theme.colorScheme.surface,
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
      ),
    );
  }
}

// ── Sete cartões da semana ──────────────────────────────────────────────────

class CheckInWeekStrip extends StatelessWidget {
  const CheckInWeekStrip({
    super.key,
    required this.start,
    required this.byDay,
    required this.today,
    required this.selected,
    required this.onSelect,
  });

  final DateTime start;

  /// Check-in de cada um dos 7 dias (nulo = sem check-in).
  final List<PatientCheckIn?> byDay;
  final DateTime today;
  final DateTime? selected;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < 7; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _DayCell(
              day: DateTime(start.year, start.month, start.day + i),
              weekday: _weekdayAbbr[i],
              checkIn: byDay[i],
              future: DateTime(start.year, start.month, start.day + i)
                  .isAfter(today),
              selected: selected ==
                  DateTime(start.year, start.month, start.day + i),
              onTap: () => onSelect(
                  DateTime(start.year, start.month, start.day + i)),
            ),
          ),
        ],
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.weekday,
    required this.checkIn,
    required this.future,
    required this.selected,
    required this.onTap,
  });

  final DateTime day;
  final String weekday;
  final PatientCheckIn? checkIn;
  final bool future;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mood = checkIn?.moodScore;
    final has = checkIn != null;
    final muted = theme.colorScheme.onSurfaceVariant;
    final label = '$weekday, ${day.day}'
        '${has ? ', humor ${mood ?? 'sem nota'}' : future ? '' : ', sem check-in'}';
    return Semantics(
      button: !future,
      selected: selected,
      enabled: !future,
      label: label,
      child: ExcludeSemantics(
        child: Material(
          color: has
              ? theme.colorScheme.surface
              : theme.colorScheme.surface.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: future ? null : onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 104),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: selected
                    ? AppColors.turquoise.withValues(alpha: 0.12)
                    : null,
                border: Border.all(
                  color: selected
                      ? AppColors.turquoise
                      : theme.colorScheme.outlineVariant
                          .withValues(alpha: has ? 0.5 : 0.8),
                  width: selected ? 2 : 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(weekday,
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: muted, fontSize: 11)),
                  ),
                  Text('${day.day}',
                      style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: future ? muted : null)),
                  const SizedBox(height: 4),
                  if (mood != null) ...[
                    MoodFace(score: mood, size: 24),
                    const SizedBox(height: 2),
                    Text('$mood',
                        style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: scaleColor(CheckInScale.mood))),
                  ] else
                    Text('—', style: TextStyle(color: muted)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Página do dia ───────────────────────────────────────────────────────────

class CheckInDayPage extends StatelessWidget {
  const CheckInDayPage({
    super.key,
    required this.day,
    required this.checkIn,
    required this.isToday,
    required this.canEditToday,
    required this.onOpen,
    required this.onEditToday,
    required this.onWriteToday,
  });

  final DateTime day;
  final PatientCheckIn? checkIn;
  final bool isToday;

  /// Vem da página (relógio injetável): a página do dia ainda é editável.
  final bool canEditToday;
  final VoidCallback onOpen;
  final VoidCallback onEditToday;
  final VoidCallback onWriteToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = checkIn;
    if (c == null) {
      if (isToday) return CheckInBlankPage(onWrite: onWriteToday);
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Text('${shortDayLabel(day)} · sem check-in',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      );
    }
    final at = c.checkedInAt.toLocal();
    final time = '${at.hour.toString().padLeft(2, '0')}:'
        '${at.minute.toString().padLeft(2, '0')}';
    final notes = c.notes?.trim() ?? '';
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (c.moodScore != null) ...[
                    MoodFace(score: c.moodScore!, size: 22),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(shortDayLabel(at),
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 8),
                  Text(time,
                      style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                runSpacing: 4,
                children: [
                  for (final s in CheckInScale.values)
                    CheckInMiniScore(scale: s, value: s.valueOf(c)),
                ],
              ),
              if (c.moodEmotions.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in c.moodEmotions)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.turquoise.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color:
                                  AppColors.turquoise.withValues(alpha: 0.4)),
                        ),
                        child: Text(e,
                            style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF0E5C63))),
                      ),
                  ],
                ),
              ],
              for (final m in c.effectiveModes)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(
                        text: m.patientLabel,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (m.nickname != null && m.nickname!.trim().isNotEmpty)
                      TextSpan(
                          text: '  "${m.nickname}"',
                          style: const TextStyle(
                              fontStyle: FontStyle.italic,
                              color: Color(0xFF4B5BC4))),
                  ])),
                ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.only(left: 10),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                          color: AppColors.turquoise.withValues(alpha: 0.5),
                          width: 3),
                    ),
                  ),
                  child: Text(notes,
                      style: theme.textTheme.bodyMedium?.copyWith(
                          fontStyle: FontStyle.italic,
                          color: theme.colorScheme.onSurfaceVariant)),
                ),
              ],
              if (isToday && canEditToday) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: onEditToday,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar a página de hoje'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    minimumSize: const Size(0, 48),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
