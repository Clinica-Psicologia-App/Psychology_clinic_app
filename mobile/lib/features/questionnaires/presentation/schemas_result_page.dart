import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/async_state_body.dart';
import '../../../shared/widgets/visibility_badge.dart';
import '../../clinical_dashboard/domain/clinical_dashboard_builder.dart';
import '../../clinical_dashboard/domain/clinical_dashboard_data.dart';
import '../../clinical_dashboard/domain/consolidated_schema_row.dart';
import '../../clinical_dashboard/presentation/widgets/clinical_dashboard_widgets.dart';
import '../../clinical_dashboard/providers/clinical_dashboard_providers.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';
import '../../patients/providers/patients_providers.dart';
import '../../profile/domain/profile_role.dart';
import '../../results/presentation/result_routes.dart';
import '../domain/questionnaire.dart';
import '../providers/questionnaires_providers.dart';
import 'package:go_router/go_router.dart';
import 'widgets/schemas_widgets.dart';

/// Resultado dos esquemas: "Todos juntos" ou um questionário. O critério de
/// ativação aparece sempre, e cada esquema diz se é Automático ou Manual.
class SchemasResultPage extends ConsumerStatefulWidget {
  const SchemasResultPage({
    super.key,
    required this.role,
    required this.patientId,
    this.initialQuestionnaireCode,
    this.pageTitle = 'Resultado dos esquemas',
    this.footer,
  });

  final ProfileRole role;
  final String patientId;

  /// Título no cabeçalho (a tela de Resultados dos questionários reaproveita
  /// este layout em telas largas).
  final String pageTitle;

  /// Conteúdo extra ao fim da lista (nulo = nada, como sempre).
  final Widget? footer;

  /// Abre já no questionário (código); nulo = Todos juntos.
  final String? initialQuestionnaireCode;

  @override
  ConsumerState<SchemasResultPage> createState() => _SchemasResultPageState();
}

class _SchemasResultPageState extends ConsumerState<SchemasResultPage> {
  String? _code;
  bool _showAll = false;

  @override
  void initState() {
    super.initState();
    _code = widget.initialQuestionnaireCode?.trim().toUpperCase();
  }

  bool _matches(ConsolidatedSchemaRow r, String code) {
    final rc = (r.instrumentCode ?? '').trim().toUpperCase();
    return rc == code;
  }

  @override
  Widget build(BuildContext context) {
    final dashCtx = StaffClinicalDashboardContext(
        role: widget.role, patientId: widget.patientId);
    final dashAsync = ref.watch(staffClinicalDashboardProvider(dashCtx));
    final qs = ref
            .watch(questionnairesListProvider(QuestionnaireListContext(
                role: widget.role, patientId: widget.patientId)))
            .valueOrNull ??
        const <Questionnaire>[];

    return AppCanopyScaffold(
      body: AppHeaderScroll(
        header: PatientContextHeader(
          patientId: widget.patientId,
          pageTitle: widget.pageTitle,
          role: widget.role,
        ),
        body: AsyncStateBody<ClinicalDashboardData>(
          asyncValue: dashAsync,
          onRetry: () =>
              ref.invalidate(staffClinicalDashboardProvider(dashCtx)),
          dataBuilder: (data) => _body(context, data, qs, dashCtx),
        ),
      ),
    );
  }

  String _chipName(Questionnaire q) => q.name.split(' · ').first.trim();

  Widget _body(BuildContext context, ClinicalDashboardData data,
      List<Questionnaire> qs, StaffClinicalDashboardContext dashCtx) {
    final theme = Theme.of(context);
    final footer = widget.footer;
    void refresh() => ref.invalidate(staffClinicalDashboardProvider(dashCtx));
    final resultsReleased = ref
            .watch(patientDetailProvider(widget.patientId))
            .valueOrNull
            ?.resultsReleasedAt !=
        null;
    // Quem vê o resultado: a paciente só depois da liberação.
    final badge = Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: VisibilityBadge(
          key: const Key('schemas_visibility_badge'),
          resultsReleased ? Visibilidade.pacienteVe : Visibilidade.soEquipe,
        ),
      ),
    );

    // Questionários que já têm resposta com resultado.
    final withResult = <Questionnaire>[
      for (final q in qs)
        if (!q.isAttachmentStyles &&
            data.history.any((h) =>
                h.hasResults &&
                h.questionnaireCode.trim().toUpperCase() ==
                    q.code.trim().toUpperCase()))
          q,
    ];

    final rows = _code == null
        ? data.consolidatedSchemas
        : data.consolidatedSchemas.where((r) => _matches(r, _code!)).toList();
    final activated = rows.where((r) => r.isActivated).toList()
      ..sort((a, b) => b.score.compareTo(a.score));
    final domains = buildConsolidatedDomainGroups(rows);
    final modes = buildConsolidatedModeGroup(rows);
    final scaleMax = rows.isNotEmpty
        ? (rows.first.scaleMax ?? kSchemasDefaultScaleMax)
        : kSchemasDefaultScaleMax;

    Widget chip(String label, bool on, VoidCallback tap, Key key) => Padding(
          padding: const EdgeInsets.only(right: 8, bottom: 8),
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(99),
            onTap: tap,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: on ? theme.colorScheme.primary : null,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                    color: on
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outline),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Center(
                    widthFactor: 1,
                    child: Text(label,
                        style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: on
                                ? theme.colorScheme.onPrimary
                                : theme.colorScheme.onSurface)),
                  ),
                ),
              ),
            ),
          ),
        );

    final chips = Wrap(children: [
      chip('Todos juntos', _code == null, () => setState(() => _code = null),
          const Key('schemas_chip_all')),
      for (final q in withResult)
        chip(
          _chipName(q),
          _code == q.code.trim().toUpperCase(),
          () => setState(() => _code = q.code.trim().toUpperCase()),
          Key('schemas_chip_${q.code}'),
        ),
    ]);

    // Questionário sem perfil de esquemas (ex.: parental): painel de sempre.
    Widget? other;
    if (_code != null && rows.isEmpty) {
      final entry = data.history.where((h) =>
          h.hasResults && h.questionnaireCode.trim().toUpperCase() == _code);
      other = SchemaSectionCard(
        icon: Icons.assignment_turned_in_outlined,
        title: 'Resultado deste questionário',
        subtitle: 'Este questionário não entra no perfil de esquemas.',
        children: [
          if (data.hasParentalResult &&
              (_code ?? '').contains('PARENT') == true)
            ParentalStylesDashboardSection(dashboard: data.parental!)
          else if (entry.isNotEmpty)
            OutlinedButton.icon(
              key: const Key('schemas_open_detail'),
              onPressed: () => context.push(ResultRoutes.detail(
                  role: widget.role,
                  patientId: widget.patientId,
                  responseId: entry.first.responseId)),
              icon: const Icon(Icons.assignment_turned_in_outlined, size: 18),
              label: const Text('Ver a resposta e o resultado'),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48)),
            ),
        ],
      );
    }

    final legend = SchemaActivationLegend(scaleMax: scaleMax);

    final activatedCard = SchemaSectionCard(
      icon: Icons.schema_outlined,
      title: 'Esquemas ativados',
      subtitle: 'Do mais alto para o mais baixo.',
      children: [
        if (activated.isEmpty)
          Text('Nenhum esquema ativado aqui.',
              style: theme.textTheme.bodyMedium)
        else
          for (final s in activated)
            SchemaResultTile(schema: s, onActivationChanged: refresh),
      ],
    );

    final allCard = SchemaSectionCard(
      icon: Icons.account_tree_outlined,
      title: 'Todos os esquemas, por domínio',
      subtitle: 'Agrupados por domínio, em ordem clínica.',
      trailing: Text('${rows.length}',
          style: theme.textTheme.labelLarge
              ?.copyWith(fontWeight: FontWeight.w800)),
      children: [
        for (final d in domains)
          SchemaDomainBlock(domain: d, onActivationChanged: refresh),
        if (!modes.isEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 4),
            child: Text(
              'Modos esquemáticos · ${modes.activatedCount} de ${modes.rows.length} ativados',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          for (final m in modes.rows)
            SchemaResultTile(schema: m, onActivationChanged: refresh),
        ],
      ],
    );

    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 900;
      const pad = EdgeInsets.fromLTRB(
          AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xxxl);
      const gap = SizedBox(height: 12);
      Widget reveal(int i, Widget c) =>
          MotionReveal(delay: staggerDelay(i), child: c);

      if (other != null) {
        return ListView(padding: pad, children: [
          badge,
          chips,
          gap,
          other,
          if (footer != null) ...[gap, footer],
        ]);
      }
      if (rows.isEmpty) {
        return ListView(padding: pad, children: [
          badge,
          chips,
          gap,
          const SchemaSectionCard(
            icon: Icons.schema_outlined,
            title: 'Ainda sem resultado',
            subtitle: 'Quando a paciente responder, os esquemas aparecem aqui.',
            children: [],
          ),
          if (footer != null) ...[gap, footer],
        ]);
      }
      if (wide) {
        return ListView(padding: pad, children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  badge,
                  chips,
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(children: [
                          reveal(0, legend),
                          gap,
                          reveal(1, activatedCard),
                        ]),
                      ),
                      const SizedBox(width: 16),
                      Expanded(child: reveal(2, allCard)),
                    ],
                  ),
                  if (footer != null) ...[gap, footer],
                ],
              ),
            ),
          ),
        ]);
      }
      return ListView(padding: pad, children: [
        badge,
        chips,
        reveal(0, legend),
        gap,
        reveal(1, activatedCard),
        gap,
        if (_showAll)
          reveal(2, allCard)
        else
          OutlinedButton.icon(
            key: const Key('schemas_show_all'),
            onPressed: () => setState(() => _showAll = true),
            icon: const Icon(Icons.expand_more_rounded),
            label: Text('Ver todos (${rows.length})'),
            style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48)),
          ),
        if (footer != null) ...[gap, footer],
      ]);
    });
  }
}

/// Aplicações anteriores (as concluídas), a mesma lista da antiga aba Histórico.
class SchemasHistoryPage extends ConsumerWidget {
  const SchemasHistoryPage({
    super.key,
    required this.role,
    required this.patientId,
  });

  final ProfileRole role;
  final String patientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctx = StaffClinicalDashboardContext(role: role, patientId: patientId);
    final async = ref.watch(staffClinicalDashboardProvider(ctx));
    final loc = MaterialLocalizations.of(context);
    return AppCanopyScaffold(
      body: AppHeaderScroll(
        header: PatientContextHeader(
          patientId: patientId,
          pageTitle: 'Aplicações anteriores',
          role: role,
        ),
        body: AsyncStateBody<ClinicalDashboardData>(
          asyncValue: async,
          onRetry: () => ref.invalidate(staffClinicalDashboardProvider(ctx)),
          dataBuilder: (data) => ListView(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xxxl),
            children: [
              ClinicalDashboardHistoryCard(
                historyTiles: data.history.map((entry) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      entry.hasResults
                          ? Icons.check_circle_outline
                          : Icons.hourglass_empty,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    title: Text(entry.questionnaireName),
                    subtitle: Text([
                      if (entry.completedAt != null)
                        loc.formatFullDate(entry.completedAt!.toLocal()),
                      entry.hasResults ? 'Com resultados' : 'Sem resultados',
                    ].join(' · ')),
                    trailing: IconButton(
                      icon: const Icon(Icons.chevron_right),
                      tooltip: 'Ver resposta',
                      onPressed: () => context.push(ResultRoutes.detail(
                        role: role,
                        patientId: patientId,
                        responseId: entry.responseId,
                      )),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
