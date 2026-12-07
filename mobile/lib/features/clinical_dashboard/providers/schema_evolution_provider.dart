import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../results/providers/results_providers.dart';
import '../domain/clinical_dashboard_builder.dart';
import '../domain/clinical_dashboard_history_entry.dart';
import '../domain/schema_evolution.dart';

/// Pedido: as aplicações (já concluídas) de um instrumento de um paciente.
class SchemaEvolutionQuery {
  SchemaEvolutionQuery({
    required this.patientId,
    required List<ClinicalDashboardHistoryEntry> entries,
  }) : entries = List.unmodifiable(entries);

  final String patientId;
  final List<ClinicalDashboardHistoryEntry> entries;

  @override
  bool operator ==(Object other) =>
      other is SchemaEvolutionQuery &&
      other.patientId == patientId &&
      _sameIds(other.entries);

  bool _sameIds(List<ClinicalDashboardHistoryEntry> o) {
    if (o.length != entries.length) return false;
    for (var i = 0; i < o.length; i++) {
      if (o[i].responseId != entries[i].responseId) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(patientId, Object.hashAll(entries.map((e) => e.responseId)));
}

/// Carrega o detalhe de cada aplicação (resultados já existentes; só leitura)
/// e monta a evolução por esquema. Falha em uma aplicação não derruba as
/// outras: ela fica fora do gráfico e é devolvida em `unreadDates` para a
/// tela avisar (nunca é descartada em silêncio).
final schemaEvolutionProvider =
    FutureProvider.autoDispose.family<SchemaEvolution, SchemaEvolutionQuery>(
  (ref, query) async {
    final repo = ref.watch(resultsRepositoryProvider);
    final unread = <DateTime?>[];
    final applications = await Future.wait(
      query.entries.map((entry) async {
        SchemaEvolutionApplication? app;
        if (entry.hasResults) {
          try {
            final detail = await repo.getResponseDetail(entry.responseId);
            if (detail != null) {
              final scores = extractTopSchemaRows(detail, limit: 9999);
              if (scores.isNotEmpty) {
                app = SchemaEvolutionApplication(
                  responseId: entry.responseId,
                  date: entry.completedAt ?? detail.completedAt,
                  scores: scores,
                );
              }
            }
          } catch (_) {
            // cai no registro de "não lida" abaixo
          }
        }
        // Nunca descarta em silêncio: aplicação ilegível vira aviso na tela.
        if (app == null) unread.add(entry.completedAt);
        return app;
      }),
    );
    return buildSchemaEvolution(
      applications.whereType<SchemaEvolutionApplication>().toList(),
      unreadDates: unread,
    );
  },
);
