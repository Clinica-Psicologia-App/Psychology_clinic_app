import 'package:flutter/material.dart';

import '../../../core/config/env_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../clinical_dashboard/domain/clinical_dashboard_data.dart';
import '../../clinical_dashboard/domain/consolidated_schema_row.dart';
import '../domain/questionnaire.dart';
import '../domain/questionnaire_patient_status.dart';
import 'widgets/schemas_widgets.dart';

/// Lista de questionários da paciente: "Para responder" e "Já respondidos",
/// e, quando a psicóloga libera, o aviso do resultado.
class PatientQuestionnairesBody extends StatelessWidget {
  const PatientQuestionnairesBody({
    super.key,
    required this.items,
    required this.statusMap,
    required this.resultsReleased,
    required this.onOpenQuestionnaire,
    required this.onOpenResult,
    this.header,
  });

  final List<Questionnaire> items;
  final Map<String, QuestionnairePatientStatus> statusMap;
  final bool resultsReleased;
  final void Function(Questionnaire) onOpenQuestionnaire;
  final VoidCallback onOpenResult;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final todo = [
      for (final q in items)
        if (statusMap[q.id] != QuestionnairePatientStatus.completed) q
    ];
    final done = [
      for (final q in items)
        if (statusMap[q.id] == QuestionnairePatientStatus.completed) q
    ];

    final toAnswer = SchemaSectionCard(
      icon: Icons.edit_note_rounded,
      title: 'Para responder',
      subtitle: 'Sem pressa: você pode parar e continuar depois.',
      children: [
        if (todo.isEmpty)
          Text('Nada para responder agora.',
              key: const Key('patient_nothing_to_answer'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        for (final q in todo)
          _Item(
            questionnaire: q,
            chip: statusMap[q.id] == QuestionnairePatientStatus.draft
                ? 'Em andamento'
                : null,
            button: statusMap[q.id] == QuestionnairePatientStatus.draft
                ? 'Continuar de onde parei'
                : 'Começar',
            onTap: () => onOpenQuestionnaire(q),
          ),
      ],
    );

    final answered = done.isEmpty
        ? null
        : SchemaSectionCard(
            icon: Icons.check_circle_outline_rounded,
            title: 'Já respondidos',
            children: [
              for (final q in done)
                _Item(
                  questionnaire: q,
                  chip: 'Concluído',
                  onTap: () => onOpenQuestionnaire(q),
                ),
            ],
          );

    final result = !resultsReleased
        ? null
        : SchemaSectionCard(
            icon: Icons.favorite_border_rounded,
            title: 'Seu resultado está disponível',
            children: [
              Text(
                'Sua psicóloga liberou o resultado dos questionários para você ver.',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(height: 1.4),
              ),
              const SizedBox(height: 10),
              FilledButton(
                key: const Key('patient_open_result'),
                onPressed: onOpenResult,
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48)),
                child: const Text('Ver meu resultado'),
              ),
            ],
          );

    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 900;
      const pad = EdgeInsets.fromLTRB(
          AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xxxl);
      const gap = SizedBox(height: 12);
      Widget reveal(int i, Widget c) =>
          MotionReveal(delay: staggerDelay(i), child: c);
      if (wide) {
        return ListView(padding: pad, children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (header != null) ...[header!, gap],
                  if (result != null)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(children: [
                            reveal(0, toAnswer),
                            if (answered != null) ...[gap, reveal(1, answered)],
                          ]),
                        ),
                        const SizedBox(width: 16),
                        Expanded(child: reveal(2, result)),
                      ],
                    )
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: reveal(1, toAnswer)),
                        const SizedBox(width: 16),
                        Expanded(
                          child: answered != null
                              ? reveal(2, answered)
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ]);
      }
      return ListView(padding: pad, children: [
        if (header != null) ...[header!, gap],
        if (result != null) ...[reveal(0, result), gap],
        reveal(1, toAnswer),
        if (answered != null) ...[gap, reveal(2, answered)],
      ]);
    });
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.questionnaire,
    required this.onTap,
    this.chip,
    this.button,
  });

  final Questionnaire questionnaire;
  final String? chip;
  final String? button;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canApply = questionnaire.canStart(
        allowUnvalidated: EnvConfig.allowsUnvalidatedInstruments);
    final done = chip == 'Concluído';
    final chipColor =
        done ? AppColors.onSuccessContainer : const Color(0xFF9A5B00);
    final chipBg = done ? AppColors.successContainer : const Color(0xFFFDF0CC);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(questionnaire.name,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w800, height: 1.3)),
              ),
              if (chip != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                      color: chipBg, borderRadius: BorderRadius.circular(99)),
                  child: Text(chip!,
                      style: theme.textTheme.labelMedium?.copyWith(
                          color: chipColor, fontWeight: FontWeight.w800)),
                ),
              ],
            ],
          ),
          if ((questionnaire.description ?? '').trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(questionnaire.description!,
                  style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant, height: 1.35)),
            ),
          if (button != null) ...[
            const SizedBox(height: 8),
            FilledButton(
              key: Key('patient_start_${questionnaire.code}'),
              onPressed: canApply ? onTap : null,
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48)),
              child: Text(button!),
            ),
          ] else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: Key('patient_open_${questionnaire.code}'),
                onPressed: canApply ? onTap : null,
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                child: const Text('Abrir'),
              ),
            ),
        ],
      ),
    );
  }
}

/// Resultado da paciente: o que aparece com mais força, com a nota na escala
/// (só números e barra) e uma explicação simples.
class PatientSchemasResultBody extends StatefulWidget {
  const PatientSchemasResultBody({super.key, required this.data, this.footer});

  final ClinicalDashboardData data;

  /// Ex.: "Respostas por questionário".
  final Widget? footer;

  @override
  State<PatientSchemasResultBody> createState() =>
      _PatientSchemasResultBodyState();
}

class _PatientSchemasResultBodyState extends State<PatientSchemasResultBody> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = widget.data;
    final rows = [...data.consolidatedSchemas]
      ..sort((a, b) => b.score.compareTo(a.score));
    final activated = rows.where((r) => r.isActivated).toList();
    final scaleMax = rows.isEmpty
        ? kSchemasDefaultScaleMax
        : (rows.first.scaleMax ?? kSchemasDefaultScaleMax);

    Widget line(ConsolidatedSchemaRow r) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                  child: Text(r.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight:
                              r.isActivated ? FontWeight.w700 : FontWeight.w400,
                          height: 1.3)),
                ),
                const SizedBox(width: 8),
                Text(
                    '${schemaScoreText(r.score)} de ${scaleMax.toStringAsFixed(0)}',
                    style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: r.isActivated
                            ? AppColors.purple
                            : theme.colorScheme.onSurfaceVariant)),
              ]),
              const SizedBox(height: 6),
              SchemaScoreBar(
                  score: r.score,
                  activated: r.isActivated,
                  scaleMax: scaleMax,
                  showThreshold: false),
            ],
          ),
        );

    final how = SchemaSectionCard(
      icon: Icons.favorite_border_rounded,
      title: 'Como ler este resultado',
      children: [
        Row(children: [
          Text('1', style: theme.textTheme.labelMedium),
          const SizedBox(width: 8),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: LinearGradient(colors: [
                  AppColors.purple.withValues(alpha: 0.15),
                  AppColors.purple,
                ]),
              ),
              child: const SizedBox(height: 8),
            ),
          ),
          const SizedBox(width: 8),
          Text(scaleMax.toStringAsFixed(0), style: theme.textTheme.labelMedium),
        ]),
        const SizedBox(height: 4),
        Text('A escala vai de 1 a ${scaleMax.toStringAsFixed(0)}.',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );

    final strong = SchemaSectionCard(
      icon: Icons.bar_chart_rounded,
      title: 'O que aparece com mais força agora',
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.purple.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text('${activated.length} de ${rows.length}',
            style: theme.textTheme.labelMedium?.copyWith(
                color: AppColors.purple, fontWeight: FontWeight.w800)),
      ),
      children: [
        if (activated.isEmpty)
          Text('Nada se destacou neste resultado.',
              style: theme.textTheme.bodyMedium),
        for (final r in activated) line(r),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          key: const Key('patient_show_all'),
          onPressed: () => setState(() => _all = !_all),
          icon: Icon(
              _all ? Icons.expand_less_rounded : Icons.expand_more_rounded),
          label: Text(_all ? 'Mostrar menos' : 'Ver todos (${rows.length})'),
          style:
              OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        ),
        if (_all) ...[
          const Divider(height: 24),
          for (final r in rows.where((r) => !r.isActivated)) line(r),
        ],
      ],
    );

    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 900;
      const pad = EdgeInsets.fromLTRB(
          AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xxl);
      const gap = SizedBox(height: 12);
      if (wide) {
        return ListView(padding: pad, children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: how),
                      const SizedBox(width: 16),
                      Expanded(child: strong),
                    ],
                  ),
                  if (widget.footer != null) ...[gap, widget.footer!],
                ],
              ),
            ),
          ),
        ]);
      }
      return ListView(padding: pad, children: [
        how,
        gap,
        strong,
        if (widget.footer != null) ...[gap, widget.footer!],
      ]);
    });
  }
}
