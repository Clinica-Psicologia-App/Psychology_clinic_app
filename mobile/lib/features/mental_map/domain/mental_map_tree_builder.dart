import '../../personality_assessment/domain/personality_assessment.dart';
import '../../personality_assessment/domain/personality_domain_highlights.dart';
import '../../personality_assessment/domain/personality_instrument.dart';
import '../../profile/domain/profile_role.dart';
import '../../psychoeducation/domain/schema_library_card.dart';
import 'mental_case_map.dart' show MentalMapItemScore;
import 'mental_case_map_builder.dart' show mentalMapItemScore;
import 'mental_map_data.dart';
import 'mental_map_history_links.dart';
import 'mental_map_questionnaire_block.dart';
import 'mental_map_score_highlight.dart';
import 'mental_map_tree.dart';

const _schemaLimit = 5;
const _itemLimit = 3;
const _eventLimit = 5;

const _attachmentCode = 'ATTACHMENT_STYLES_V1';
const _parentalCode = 'PARENTAL_STYLES_V1';
const _copingCodes = ['YCI_FOUNDATION_V1', 'YRAI_FOUNDATION_V1'];

/// Monta a árvore do mapa. Só a psicóloga recebe a visão completa; paciente,
/// administrador ou papel desconhecido recebem a restrita: sem nota, nível,
/// item sensível (nem contagem), guia clínico ou dashboard. Textos da ficha,
/// hipóteses e conceitualização não entram em nenhuma das duas.
MentalMapTreeNode buildMentalMapTree(
  MentalMapData data, {
  required ProfileRole? role,
}) {
  final full = role == ProfileRole.psychologist;
  return MentalMapTreeNode(
    id: 'root',
    label: data.patientName,
    children: [
      _schemas(data, full),
      _modes(data, full),
      _problems(data, full),
      _goals(data),
      _attachment(data, full),
      _coping(data, full),
      _parental(data, full),
      _history(data, full),
      _personality(data, full),
    ],
  );
}

MentalMapTreeNode _schemas(MentalMapData data, bool full) {
  final block = _blockByMarker(data, 'YSQ');
  // Ativados (automático ≥ 4,0 ou manual), do maior ao menor, direto no
  // círculo. Sem nenhum ativado: os mais pontuados, com a frase que explica.
  final activated = block == null
      ? const <MentalMapScoreHighlight>[]
      : [
          for (final h in block.activatedSchemas)
            if (h.name.trim().isNotEmpty) h,
        ];
  final noneActivated = activated.isEmpty;
  final top = noneActivated
      ? (block == null
          ? const <MentalMapScoreHighlight>[]
          : _byScore(_named(block)).take(_schemaLimit).toList(growable: false))
      : activated;

  // Só o ativado automático mostra o nível ("Ativado"). No manual a linha já
  // diz quem ativou; sem ativados o título do nó já explica: só a nota.
  MentalMapItemScore? ratingOf(MentalMapScoreHighlight h) {
    final r = mentalMapItemScore(h);
    if (!h.isManualActivation && !noneActivated) return r;
    return MentalMapItemScore(
      name: r.name,
      score: r.score,
      maxPossibleScore: r.maxPossibleScore,
      severityColorKey: r.severityColorKey,
    );
  }

  MentalMapTreeNode leaf(MentalMapScoreHighlight h) => MentalMapTreeNode(
        id: 'schemas/${h.code}',
        label: h.name.trim(),
        rating: full ? ratingOf(h) : null,
        detail: h.isManualActivation ? 'Ativado pela psicóloga' : null,
        actions: [
          if (schemaLibraryCardNumber(h.code) != null)
            MentalMapTreeAction(
              MentalMapTreeActionType.schemaCard,
              schemaCode: h.code,
            ),
          ..._resultActions(block!.responseId, full),
        ],
      );

  return MentalMapTreeNode(
    id: 'schemas',
    label: 'Esquemas',
    updatedAt: block?.completedAt,
    detail: noneActivated && top.isNotEmpty
        ? 'Nenhum esquema ativado; estes são os mais pontuados'
        : null,
    children: [for (final h in top) leaf(h)],
  );
}

MentalMapTreeNode _modes(MentalMapData data, bool full) {
  final block = _blockByMarker(data, 'YAMI');
  final top = block == null
      ? const <MentalMapScoreHighlight>[]
      : _named(block).take(_itemLimit).toList(growable: false);

  return MentalMapTreeNode(
    id: 'modes',
    label: 'Modos',
    updatedAt: block?.completedAt,
    children: [
      for (final (i, h) in top.indexed)
        MentalMapTreeNode(
          id: 'modes/$i',
          label: h.name.trim(),
          rating: full ? mentalMapItemScore(h) : null,
          actions: [
            if (full)
              const MentalMapTreeAction(
                  MentalMapTreeActionType.transformLibrary),
            ..._resultActions(block!.responseId, full),
          ],
        ),
    ],
  );
}

MentalMapTreeNode _problems(MentalMapData data, bool full) {
  final problems = [
    for (final p in data.activeProblems)
      if (p.title.trim().isNotEmpty) p,
  ].take(_itemLimit);

  return MentalMapTreeNode(
    id: 'problems',
    label: 'Demandas',
    children: [
      for (final (i, p) in problems.indexed)
        MentalMapTreeNode(
          id: 'problems/$i',
          label: p.title.trim(),
          rating: full && p.intensity != null
              ? MentalMapItemScore(
                  name: p.title.trim(),
                  score: p.intensity!.toDouble(),
                  maxPossibleScore: 10,
                )
              : null,
          actions: const [
            MentalMapTreeAction(MentalMapTreeActionType.therapyProblems),
          ],
        ),
    ],
  );
}

MentalMapTreeNode _goals(MentalMapData data) {
  final goals = [
    for (final g in data.activeGoals)
      if (g.title.trim().isNotEmpty) g,
  ].take(_itemLimit);

  return MentalMapTreeNode(
    id: 'goals',
    label: 'Objetivos',
    children: [
      for (final (i, g) in goals.indexed)
        MentalMapTreeNode(
          id: 'goals/$i',
          label: g.title.trim(),
          detail:
              g.targetDateLabel == null ? null : 'Meta: ${g.targetDateLabel}',
          actions: const [
            MentalMapTreeAction(MentalMapTreeActionType.therapyGoals),
          ],
        ),
    ],
  );
}

MentalMapTreeNode _attachment(MentalMapData data, bool full) =>
    _questionnaireCircle(
      data,
      full,
      id: 'attachment',
      label: 'Apego',
      codes: const [_attachmentCode],
    );

MentalMapTreeNode _coping(MentalMapData data, bool full) =>
    _questionnaireCircle(
      data,
      full,
      id: 'coping',
      label: 'Enfrentamento',
      codes: _copingCodes,
    );

/// Até 3 itens dos questionários [codes]; cada um abre o seu resultado.
MentalMapTreeNode _questionnaireCircle(
  MentalMapData data,
  bool full, {
  required String id,
  required String label,
  required List<String> codes,
}) {
  final items = <(MentalMapScoreHighlight, String)>[];
  final names = <String>{};
  DateTime? latest;
  for (final code in codes) {
    final block = _blockByCode(data, code);
    if (block == null) continue;
    final date = block.completedAt;
    if (date != null && (latest == null || date.isAfter(latest))) {
      latest = date;
    }
    for (final h in _named(block)) {
      if (items.length < _itemLimit && names.add(h.name.trim())) {
        items.add((h, block.responseId));
      }
    }
  }

  return MentalMapTreeNode(
    id: id,
    label: label,
    updatedAt: latest,
    children: [
      for (final (i, (h, responseId)) in items.indexed)
        MentalMapTreeNode(
          id: '$id/$i',
          label: h.name.trim(),
          rating: full ? mentalMapItemScore(h) : null,
          actions: _resultActions(responseId, full),
        ),
    ],
  );
}

/// Figura parental > estilo. Sem o resumo por figura, os destaques direto.
MentalMapTreeNode _parental(MentalMapData data, bool full) {
  final block = _blockByCode(data, _parentalCode);
  final figures = block == null
      ? const <MentalMapParentalFigureHighlight>[]
      : data.historyLinks.parentalFigures
          .where((f) => f.figureLabel.trim().isNotEmpty)
          .take(_itemLimit)
          .toList(growable: false);
  if (figures.isEmpty) {
    return _questionnaireCircle(
      data,
      full,
      id: 'parental',
      label: 'Estilos parentais',
      codes: const [_parentalCode],
    );
  }

  final actions = _resultActions(block!.responseId, full);
  return MentalMapTreeNode(
    id: 'parental',
    label: 'Estilos parentais',
    updatedAt: block.completedAt,
    children: [
      for (final (i, f) in figures.indexed)
        // '-' é o marcador de figura sem estilo.
        f.dominantStyle.trim().isEmpty || f.dominantStyle.trim() == '-'
            ? MentalMapTreeNode(
                id: 'parental/$i',
                label: f.figureLabel.trim(),
                actions: actions,
              )
            : MentalMapTreeNode(
                id: 'parental/$i',
                label: f.figureLabel.trim(),
                children: [
                  MentalMapTreeNode(
                    id: 'parental/$i/style',
                    label: f.dominantStyle.trim(),
                    actions: actions,
                  ),
                ],
              ),
    ],
  );
}

MentalMapTreeNode _history(MentalMapData data, bool full) {
  final events = [
    for (final e in data.recentTimelineEvents)
      if ((full || !e.isSensitive) && e.title.trim().isNotEmpty) e,
  ].take(_eventLimit);

  final genogram = data.genogram;
  final people =
      genogram.peopleCount - (full ? 0 : genogram.sensitivePeopleCount);
  // Com pessoa sensível não dá para saber, só pelas contagens, quais relações a
  // envolvem: na visão restrita o número de relações não sai.
  final relationships = full
      ? genogram.relationshipCount
      : genogram.sensitivePeopleCount > 0
          ? 0
          : genogram.relationshipCount - genogram.sensitiveRelationshipCount;
  const openGenogram = [MentalMapTreeAction(MentalMapTreeActionType.genogram)];

  return MentalMapTreeNode(
    id: 'history',
    label: 'História / Vínculos',
    children: [
      for (final (i, e) in events.indexed)
        MentalMapTreeNode(
          id: 'history/event/$i',
          label: e.title.trim(),
          detail: e.dateLabel,
          isSensitive: e.isSensitive,
          actions: const [
            MentalMapTreeAction(MentalMapTreeActionType.timeline),
          ],
        ),
      if (people > 0)
        MentalMapTreeNode(
          id: 'history/people',
          label: '$people pessoa(s) no genograma',
          isSensitive: full && genogram.sensitivePeopleCount > 0,
          actions: openGenogram,
        ),
      if (relationships > 0)
        MentalMapTreeNode(
          id: 'history/relationships',
          label: '$relationships relação(ões)',
          isSensitive: full && genogram.sensitiveRelationshipCount > 0,
          actions: openGenogram,
        ),
    ],
  );
}

/// Psicóloga: domínio > facetas altas e baixas. Visão restrita: só perfil
/// compartilhado, cada domínio como ponta, sem facetas, escore ou faixa.
MentalMapTreeNode _personality(MentalMapData data, bool full) {
  final assessments = [
    for (final a in data.personalityAssessments)
      if (full || a.sharedWithPatient) a,
  ];
  final assessment = assessments.isEmpty
      ? null
      : assessments.firstWhere(
          (a) => a.results.domains.isNotEmpty,
          orElse: () => assessments.first,
        );

  return MentalMapTreeNode(
    id: 'personality',
    label: 'Personalidade',
    updatedAt: assessment?.createdAt,
    children: assessment == null
        ? const []
        : [
            for (final (index, domain)
                in instrumentForCode(assessment.instrument).domains.indexed)
              if (assessment.results.domains[domain.code] case final result?)
                _personalityDomain(assessment.id, index, domain, result, full),
          ],
  );
}

MentalMapTreeNode _personalityDomain(
  String assessmentId,
  int domainIndex,
  PersonalityDomain domain,
  DomainResult result,
  bool full,
) {
  final id = 'personality/${domain.code}';
  if (!full) {
    return MentalMapTreeNode(
      id: id,
      label: domain.label,
      actions: const [
        MentalMapTreeAction(MentalMapTreeActionType.personalitySharedProfile),
      ],
    );
  }

  final highlights = PersonalityDomainHighlights.from(domain, result);
  final facets = [...highlights.highs, ...highlights.lows];

  MentalMapItemScore? rating(String name, ScoreEntry entry) => entry.isEmpty
      ? null
      : MentalMapItemScore(
          name: name,
          score: entry.score?.toDouble(),
          levelLabel: entry.level?.label,
        );

  return MentalMapTreeNode(
    id: id,
    label: domain.label,
    rating: rating(domain.label, result.overall),
    note: facets.isEmpty
        ? 'Nenhuma faceta ficou alta ou baixa neste domínio.'
        : null,
    actions: facets.isNotEmpty
        ? const []
        : const [
            MentalMapTreeAction(MentalMapTreeActionType.personalityAssessments),
          ],
    children: [
      for (final item in facets)
        MentalMapTreeNode(
          id: '$id/${item.facet.code}',
          label: item.facet.label,
          rating: rating(item.facet.label, item.entry),
          actions: [
            MentalMapTreeAction(
              MentalMapTreeActionType.personalityGuide,
              assessmentId: assessmentId,
              domainIndex: domainIndex,
              facetIndex: item.indexInDomain,
            ),
          ],
        ),
    ],
  );
}

List<MentalMapTreeAction> _resultActions(String responseId, bool full) => full
    ? [
        MentalMapTreeAction(
          MentalMapTreeActionType.questionnaireResult,
          responseId: responseId,
        ),
        const MentalMapTreeAction(MentalMapTreeActionType.clinicalDashboard),
      ]
    : const [
        MentalMapTreeAction(MentalMapTreeActionType.questionnaireResultsList),
      ];

MentalMapQuestionnaireBlock? _blockByMarker(MentalMapData data, String marker) {
  for (final block in data.questionnaires) {
    if (block.questionnaireCode.toUpperCase().contains(marker)) return block;
  }
  return null;
}

MentalMapQuestionnaireBlock? _blockByCode(MentalMapData data, String code) {
  for (final block in data.questionnaires) {
    if (block.questionnaireCode.trim().toUpperCase() == code) return block;
  }
  return null;
}

/// Os esquemas/modos do bloco (ou todos os destaques, se não houver nenhum),
/// só os que têm nome.
List<MentalMapScoreHighlight> _named(MentalMapQuestionnaireBlock block) {
  final schemas = block.highlights.where((h) => h.kind == 'schema').toList();
  return [
    for (final h in schemas.isNotEmpty ? schemas : block.highlights)
      if (h.name.trim().isNotEmpty) h,
  ];
}

/// Maior nota primeiro; sem nota por último; empate mantém a ordem recebida.
List<MentalMapScoreHighlight> _byScore(List<MentalMapScoreHighlight> items) {
  final indexed = items.indexed.toList()
    ..sort((a, b) {
      final byScore = (b.$2.score ?? double.negativeInfinity)
          .compareTo(a.$2.score ?? double.negativeInfinity);
      return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
    });
  return [for (final (_, item) in indexed) item];
}
