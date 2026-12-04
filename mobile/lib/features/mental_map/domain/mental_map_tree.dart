/// Árvore do mapa mental: dado puro, sem Flutter e sem rotas.
library;

import 'mental_case_map.dart' show MentalMapItemScore;

/// O que uma ponta da árvore oferece. A tela decide a rota de cada um.
enum MentalMapTreeActionType {
  schemaCard('Ver card'),
  questionnaireResult('Ver resultado'),
  questionnaireResultsList('Resultados dos questionários'),
  clinicalDashboard('Abrir dashboard clínico'),
  transformLibrary('Ver Biblioteca Transformar'),
  therapyProblems('Abrir demandas terapêuticas'),
  therapyGoals('Abrir objetivos'),
  timeline('Abrir linha do tempo'),
  genogram('Abrir genograma'),
  personalityGuide('Ver no guia clínico'),
  personalityAssessments('Abrir avaliação de personalidade'),
  personalitySharedProfile('Ver perfil de personalidade');

  const MentalMapTreeActionType(this.label);

  final String label;
}

class MentalMapTreeAction {
  const MentalMapTreeAction(
    this.type, {
    this.schemaCode,
    this.responseId,
    this.assessmentId,
    this.domainIndex,
    this.facetIndex,
  });

  final MentalMapTreeActionType type;

  /// [MentalMapTreeActionType.schemaCard].
  final String? schemaCode;

  /// [MentalMapTreeActionType.questionnaireResult].
  final String? responseId;

  /// [MentalMapTreeActionType.personalityGuide].
  final String? assessmentId;
  final int? domainIndex;
  final int? facetIndex;
}

class MentalMapTreeNode {
  const MentalMapTreeNode({
    required this.id,
    required this.label,
    this.children = const [],
    this.actions = const [],
    this.rating,
    this.detail,
    this.note,
    this.updatedAt,
    this.isSensitive = false,
  });

  /// Único na árvore (ex.: `schemas/domain/limits`).
  final String id;
  final String label;
  final List<MentalMapTreeNode> children;
  final List<MentalMapTreeAction> actions;

  /// Nota e nível. Sempre nulo na visão restrita.
  final MentalMapItemScore? rating;

  /// Linha pequena sem juízo clínico (data do acontecimento, prazo).
  final String? detail;

  /// Observação clínica do nó. Sempre nula na visão restrita.
  final String? note;

  /// Data da aplicação que originou o ramo.
  final DateTime? updatedAt;

  /// Item marcado como sensível. Nunca existe na visão restrita.
  final bool isSensitive;

  /// Sem ramos e sem ação: não abre.
  bool get isPending => children.isEmpty && actions.isEmpty;
}
