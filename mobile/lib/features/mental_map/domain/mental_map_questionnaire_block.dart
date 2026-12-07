import 'mental_map_score_highlight.dart';

class MentalMapQuestionnaireBlock {
  const MentalMapQuestionnaireBlock({
    required this.responseId,
    required this.questionnaireCode,
    required this.questionnaireName,
    this.completedAt,
    this.requiresTherapistReview = false,
    required this.highlights,
    this.activatedSchemas = const [],
  });

  final String responseId;
  final String questionnaireCode;
  final String questionnaireName;
  final DateTime? completedAt;
  final bool requiresTherapistReview;
  final List<MentalMapScoreHighlight> highlights;

  /// TODOS os esquemas ativados (automático ou manual), do maior ao menor.
  /// Vazio quando nenhum está ativado ou quando o bloco não tem pontuação.
  final List<MentalMapScoreHighlight> activatedSchemas;

  bool get isEmpty => highlights.isEmpty;
}
