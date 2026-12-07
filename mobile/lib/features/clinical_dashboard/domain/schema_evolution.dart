import '../../results/domain/schema_activation.dart';
import 'clinical_dashboard_score_row.dart';

/// Uma aplicação do instrumento (data + média de cada esquema).
class SchemaEvolutionApplication {
  const SchemaEvolutionApplication({
    required this.responseId,
    required this.date,
    required this.scores,
  });

  final String responseId;
  final DateTime? date;
  final List<ClinicalDashboardScoreRow> scores;
}

/// Média de um esquema em uma aplicação.
class SchemaEvolutionPoint {
  const SchemaEvolutionPoint({
    required this.applicationIndex,
    required this.average,
  });

  /// Posição da aplicação na linha do tempo (0 = a mais antiga).
  final int applicationIndex;
  final double average;

  bool get activated => average >= kSchemaActivationThreshold;
}

/// Evolução de um esquema ao longo das aplicações.
class SchemaEvolutionSeries {
  const SchemaEvolutionSeries({
    required this.code,
    required this.name,
    required this.points,
  });

  final String code;
  final String name;
  final List<SchemaEvolutionPoint> points;

  SchemaEvolutionPoint get first => points.first;
  SchemaEvolutionPoint get last => points.last;

  /// Diferença entre a última e a primeira aplicação em que o esquema aparece.
  double get delta => last.average - first.average;

  bool get activatedNow => last.activated;
}

/// Resultado: as aplicações em ordem cronológica e uma série por esquema.
class SchemaEvolution {
  const SchemaEvolution({
    required this.applications,
    required this.series,
    this.unreadDates = const [],
    this.latestUnreadDate,
  });

  final List<SchemaEvolutionApplication> applications;
  final List<SchemaEvolutionSeries> series;

  /// Datas (mais antigas primeiro) das aplicações que NÃO puderam ser lidas
  /// (falha, sem resultado ou sem pontuação) e por isso ficam fora do gráfico.
  final List<DateTime?> unreadDates;

  /// Data da aplicação ilegível que é MAIS RECENTE que todas as lidas. Quando
  /// existe, o gráfico não mostra a situação atual da paciente: mostra a
  /// última aplicação lida, e a tela precisa dizer isso.
  final DateTime? latestUnreadDate;

  /// Quantas aplicações ilegíveis não têm data (não dá para saber se eram a
  /// mais recente).
  int get undatedUnreadCount => unreadDates.where((d) => d == null).length;

  /// Regra única: se QUALQUER aplicação ilegível pode ser a mais recente (a
  /// data é posterior à última lida, ou não há data), o gráfico não mostra
  /// "agora": mostra a última lida.
  bool get currentMayBeMissing =>
      latestUnreadDate != null || undatedUnreadCount > 0;

  /// Aplicações ilegíveis COM data, mais antigas que a última lida (ficam
  /// fora, com nota). As sem data têm aviso próprio.
  List<DateTime?> get skippedEarlierDates =>
      unreadDates.where((d) => d != null && d != latestUnreadDate).toList();

  /// Comparar exige ao menos duas aplicações.
  bool get canCompare => applications.length >= 2;
}

/// Monta a evolução por esquema a partir das aplicações já carregadas.
///
/// Usa a MÉDIA por item (1–6), a mesma métrica do limiar de ativação.
/// Aplicações sem data vão para o começo (não se sabe quando foram feitas).
/// Séries ordenadas pela média mais recente, do maior para o menor.
SchemaEvolution buildSchemaEvolution(
  List<SchemaEvolutionApplication> applications, {
  List<DateTime?> unreadDates = const [],
}) {
  final sorted = [...applications]..sort((a, b) {
      final da = a.date;
      final db = b.date;
      if (da == null && db == null) return 0;
      if (da == null) return -1;
      if (db == null) return 1;
      return da.compareTo(db);
    });

  final names = <String, String>{};
  final points = <String, List<SchemaEvolutionPoint>>{};
  for (var i = 0; i < sorted.length; i++) {
    for (final row in sorted[i].scores) {
      final avg = row.averageScore;
      if (avg == null) continue;
      names.putIfAbsent(row.code, () => row.name);
      (points[row.code] ??= []).add(
        SchemaEvolutionPoint(applicationIndex: i, average: avg),
      );
    }
  }

  final series = [
    for (final e in points.entries)
      SchemaEvolutionSeries(code: e.key, name: names[e.key]!, points: e.value),
  ]..sort((a, b) {
      final c = b.last.average.compareTo(a.last.average);
      return c != 0 ? c : a.name.compareTo(b.name);
    });

  final unread = [...unreadDates]..sort((a, b) {
      if (a == null && b == null) return 0;
      if (a == null) return -1;
      if (b == null) return 1;
      return a.compareTo(b);
    });
  DateTime? latestUnread;
  final newestRead = sorted.isEmpty ? null : sorted.last.date;
  for (final d in unread) {
    if (d == null) continue;
    if (newestRead == null || d.isAfter(newestRead)) latestUnread = d;
  }

  return SchemaEvolution(
    applications: sorted,
    series: series,
    unreadDates: unread,
    latestUnreadDate: latestUnread,
  );
}
