import 'patient_check_in.dart';

/// As cinco escalas do check-in (0 a 10).
enum CheckInScale {
  mood('Humor', 'Hum'),
  anxiety('Ansiedade', 'Ans'),
  energy('Energia', 'Ene'),
  sleep('Sono', 'Son'),
  stress('Estresse', 'Est');

  const CheckInScale(this.label, this.short);

  final String label;
  final String short;

  int? valueOf(PatientCheckIn c) => switch (this) {
        mood => c.moodScore,
        anxiety => c.anxietyScore,
        energy => c.energyScore,
        sleep => c.sleepScore,
        stress => c.stressScore,
      };
}

/// Janela da evolução: 7 dias, 30 dias ou tudo desde o primeiro check-in.
enum EvolutionRange {
  week(7, '7 dias'),
  month(30, '30 dias'),
  all(null, 'Tudo');

  const EvolutionRange(this.days, this.label);

  final int? days;
  final String label;
}

/// Uma escala ao longo do período: o ponto de cada dia (média dos check-ins
/// do dia; nulo = sem check-in), a média dos pontos e a diferença para o
/// período anterior.
class ScaleStats {
  const ScaleStats({
    required this.scale,
    required this.values,
    required this.average,
    required this.previousAverage,
  });

  final CheckInScale scale;
  final List<double?> values;
  final double? average;
  final double? previousAverage;

  /// Período atual menos o anterior; nulo quando falta um dos dois.
  double? get delta => (average == null || previousAverage == null)
      ? null
      : average! - previousAverage!;
}

/// Item contado (emoção ou modo) com quantas vezes apareceu.
class CountedItem {
  const CountedItem(this.label, this.count, {this.nickname});

  final String label;
  final int count;
  final String? nickname;
}

class CheckInEvolution {
  const CheckInEvolution({
    required this.range,
    required this.days,
    required this.byDay,
    required this.checkInCount,
    required this.daysWithout,
    required this.stats,
    required this.emotions,
    required this.modes,
    required this.hasPrevious,
  });

  final EvolutionRange range;

  /// Cada dia da janela, do mais antigo ao de hoje (meia-noite local).
  final List<DateTime> days;

  /// O check-in mais recente de cada dia (nulo = dia sem check-in): é o que
  /// o toque no dia e o cartão "Abrir o dia" mostram. O ponto do gráfico é a
  /// média do dia (ver [ScaleStats.values]).
  final List<PatientCheckIn?> byDay;
  final int checkInCount;
  final int daysWithout;
  final Map<CheckInScale, ScaleStats> stats;
  final List<CountedItem> emotions;
  final List<CountedItem> modes;

  /// Existe período anterior comparável (7 e 30 dias; "Tudo" não tem).
  final bool hasPrevious;
}

DateTime dayOf(DateTime d) {
  final l = d.toLocal();
  return DateTime(l.year, l.month, l.day);
}

double? _mean(Iterable<num> values) {
  num sum = 0;
  var n = 0;
  for (final v in values) {
    sum += v;
    n++;
  }
  return n == 0 ? null : sum / n;
}

/// Ponto de cada dia de [from] a [to] (inclusive): a média dos check-ins do
/// dia nessa escala; nulo nos dias sem check-in (ou sem a escala).
List<double?> dailyPoints(
  Iterable<PatientCheckIn> items,
  CheckInScale scale,
  DateTime from,
  DateTime to,
) {
  final n = dayOf(to).difference(dayOf(from)).inDays + 1;
  final sums = List<int>.filled(n < 0 ? 0 : n, 0);
  final counts = List<int>.filled(n < 0 ? 0 : n, 0);
  for (final c in items) {
    final v = scale.valueOf(c);
    if (v == null) continue;
    final i = dayOf(c.checkedInAt).difference(dayOf(from)).inDays;
    if (i < 0 || i >= sums.length) continue;
    sums[i] += v;
    counts[i]++;
  }
  return [
    for (var i = 0; i < sums.length; i++)
      counts[i] == 0 ? null : sums[i] / counts[i],
  ];
}

/// Média da escala de [from] a [to]: média dos pontos diários (a mesma base
/// do gráfico), então um dia com dois check-ins pesa como um dia só.
double? scaleAverage(
  Iterable<PatientCheckIn> items,
  CheckInScale scale,
  DateTime from,
  DateTime to,
) {
  final points = dailyPoints(items, scale, from, to);
  return _mean(points.whereType<double>());
}

/// Calcula a evolução. [items] em qualquer ordem; [today] só para teste.
CheckInEvolution buildEvolution(
  List<PatientCheckIn> items,
  EvolutionRange range, {
  DateTime? today,
}) {
  final end = dayOf(today ?? DateTime.now());
  final first = items.isEmpty
      ? end
      : items.map((c) => dayOf(c.checkedInAt)).reduce(
            (a, b) => a.isBefore(b) ? a : b,
          );
  final n = range.days ?? (end.difference(first).inDays + 1);
  final start = DateTime(end.year, end.month, end.day - (n - 1));

  final days = [
    for (var i = 0; i < n; i++) DateTime(start.year, start.month, start.day + i),
  ];
  final inWindow = items
      .where((c) {
        final d = dayOf(c.checkedInAt);
        return !d.isBefore(start) && !d.isAfter(end);
      })
      .toList()
    ..sort((a, b) => a.checkedInAt.compareTo(b.checkedInAt));

  final byDay = List<PatientCheckIn?>.filled(n, null);
  for (final c in inWindow) {
    final i = dayOf(c.checkedInAt).difference(start).inDays;
    byDay[i] = c; // ordenado: o último do dia vence
  }

  final hasPrevious = range.days != null;
  final prevEnd = DateTime(start.year, start.month, start.day - 1);
  final prevStart = DateTime(start.year, start.month, start.day - n);

  final stats = {
    for (final s in CheckInScale.values)
      s: ScaleStats(
        scale: s,
        values: dailyPoints(inWindow, s, start, end),
        average: _mean(dailyPoints(inWindow, s, start, end).whereType<double>()),
        previousAverage:
            hasPrevious ? scaleAverage(items, s, prevStart, prevEnd) : null,
      ),
  };

  // Emoções.
  final emotionCount = <String, int>{};
  for (final c in inWindow) {
    for (final e in c.moodEmotions) {
      emotionCount[e] = (emotionCount[e] ?? 0) + 1;
    }
  }
  // Modos (pelo nome que a paciente vê; o apelido mais recente acompanha).
  final modeCount = <String, int>{};
  final nick = <String, String>{};
  for (final c in inWindow) {
    for (final m in c.effectiveModes) {
      modeCount[m.patientLabel] = (modeCount[m.patientLabel] ?? 0) + 1;
      final nn = m.nickname?.trim();
      if (nn != null && nn.isNotEmpty) nick[m.patientLabel] = nn;
    }
  }

  List<CountedItem> top(Map<String, int> m, {Map<String, String>? nicks}) {
    final list = m.entries.toList()
      ..sort((a, b) {
        final c = b.value.compareTo(a.value);
        return c != 0 ? c : a.key.compareTo(b.key);
      });
    return [
      for (final e in list.take(5))
        CountedItem(e.key, e.value, nickname: nicks?[e.key]),
    ];
  }

  return CheckInEvolution(
    range: range,
    days: days,
    byDay: byDay,
    checkInCount: inWindow.length,
    daysWithout: byDay.where((c) => c == null).length,
    stats: stats,
    emotions: top(emotionCount),
    modes: top(modeCount, nicks: nick),
    hasPrevious: hasPrevious,
  );
}

/// Dias inteiros sem check-in entre dois registros (0 se consecutivos ou no
/// mesmo dia). [newer] é o mais recente.
int daysWithoutBetween(DateTime newer, DateTime older) {
  final gap = dayOf(newer).difference(dayOf(older)).inDays - 1;
  return gap < 0 ? 0 : gap;
}

/// Anterior e seguinte de [id] em [items] (qualquer ordem).
({PatientCheckIn? previous, PatientCheckIn? next}) neighborsOf(
  List<PatientCheckIn> items,
  String id,
) {
  final sorted = [...items]
    ..sort((a, b) => a.checkedInAt.compareTo(b.checkedInAt));
  final i = sorted.indexWhere((c) => c.id == id);
  if (i < 0) return (previous: null, next: null);
  return (
    previous: i > 0 ? sorted[i - 1] : null,
    next: i < sorted.length - 1 ? sorted[i + 1] : null,
  );
}

const _weekdays = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
const _months = [
  'jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez',
];

/// "sáb, 5 dez".
String shortDayLabel(DateTime d) {
  final l = d.toLocal();
  return '${_weekdays[l.weekday - 1]}, ${l.day} ${_months[l.month - 1]}';
}

/// "5 dez".
String dayMonthLabel(DateTime d) {
  final l = d.toLocal();
  return '${l.day} ${_months[l.month - 1]}';
}

/// Vírgula decimal, uma casa: 6,3.
String oneDecimal(double v) => v.toStringAsFixed(1).replaceAll('.', ',');
