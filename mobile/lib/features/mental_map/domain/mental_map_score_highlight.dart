/// Destaque numérico de esquema/modo/domínio com severidade opcional.
class MentalMapScoreHighlight {
  const MentalMapScoreHighlight({
    required this.name,
    required this.code,
    required this.kind,
    this.score,
    this.scoreLabel,
    this.severityColorKey,
    this.maxPossibleScore,
    this.severityLabel,
    this.isManualActivation = false,
  });

  final String name;
  final String code;

  /// `schema`, `domain` ou `category`.
  final String kind;
  final double? score;
  final String? scoreLabel;

  /// Chave de cor de severidade do backend: `green`, `yellow`, `amber`,
  /// `orange` ou `red`. Nulo quando não disponível.
  final String? severityColorKey;

  /// Máximo possível do escore (somas ponderadas do snapshot); nulo quando
  /// desconhecido: sem máximo não há escala inventada.
  final double? maxPossibleScore;

  /// Rótulo da faixa de severidade vindo do snapshot (texto do banco); nulo
  /// quando não há: o app não inventa texto de nível.
  final String? severityLabel;

  /// Esquema ativado pela psicóloga (◎) com média abaixo do limiar; os
  /// ativados automaticamente (média ≥ limiar) ficam `false`.
  final bool isManualActivation;

  String get displayScore {
    if (scoreLabel != null && scoreLabel!.isNotEmpty) return scoreLabel!;
    if (score == null) return '-';
    return score!.toStringAsFixed(2);
  }
}
