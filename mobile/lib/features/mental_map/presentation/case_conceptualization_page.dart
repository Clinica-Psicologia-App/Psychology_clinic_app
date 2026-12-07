import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/async_state_body.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/visibility_badge.dart';
import '../../initial_assessment/domain/initial_assessment.dart';
import '../../initial_assessment/domain/life_area.dart';
import '../../initial_assessment/domain/life_area_assessment.dart';
import '../../initial_assessment/domain/patient_basics.dart';
import '../../initial_assessment/providers/initial_assessment_providers.dart';
import '../../personality_assessment/domain/personality_assessment.dart';
import '../../personality_assessment/presentation/personality_assessment_routes.dart';
import '../../personality_assessment/providers/personality_assessment_providers.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';
import '../../profile/domain/profile_role.dart';
import '../../patient_problems/presentation/patient_problem_routes.dart';
import '../../profile/providers/document_logo_providers.dart';
import '../../questionnaires/presentation/questionnaire_routes.dart';
import '../../therapy_demands/presentation/therapy_demands_routes.dart';
import '../../therapy_goals/presentation/therapy_goal_routes.dart';
import 'case_conceptualization_pdf.dart';
import 'case_conceptualization_pdf_preview_page.dart';
import 'case_conceptualization_word.dart';
import 'mental_map_routes.dart';
import '../domain/case_conceptualization.dart';
import '../domain/mental_map_case_summary.dart';
import '../domain/mental_map_clinical_core.dart';
import '../domain/mental_map_data.dart';
import '../domain/mental_map_goal_summary.dart';
import '../domain/mental_map_score_highlight.dart';
import '../domain/schema_catalog.dart';
import '../domain/schema_mode_catalog.dart';
import '../providers/case_conceptualization_providers.dart';
import '../providers/mental_map_providers.dart';
import 'widgets/presentation_mode_shell.dart';
import '../../../shared/widgets/homologation_ui.dart';

/// Síntese "Conceitualização de caso" (módulo Síntese, lente do terapeuta).
///
/// Fase 1: visão só-leitura que consolida os dados que já existem (agregação
/// do Mapa mental) no layout do formulário padrão. As seções que dependem de
/// avaliação do terapeuta (necessidades 0–5, sequência de modos, relação
/// terapêutica) aparecem como "a preencher" até ganharem armazenamento próprio.
/// Largura mínima (px) para o visual de documento no desktop.
const double _kDocumentMinWidth = 900;

class _DocMode extends InheritedWidget {
  const _DocMode({required this.wide, required super.child});
  final bool wide;
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_DocMode>()?.wide ?? false;
  @override
  bool updateShouldNotify(_DocMode old) => old.wide != wide;
}

/// Linha de quadro: rótulo com fundo claro e resposta ao lado.
class _DocRow extends StatelessWidget {
  const _DocRow({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    const line = Color(0xFFB8C4DC);
    return Container(
      decoration: BoxDecoration(border: Border.all(color: line, width: 0.8)),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: 220,
            color: const Color(0xFFEAF0FA),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Text(label,
                style: t.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700, color: AppColors.navy)),
          ),
          const VerticalDivider(width: 0.8, thickness: 0.8, color: line),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Text(value, style: t.bodyMedium),
            ),
          ),
        ]),
      ),
    );
  }
}

class CaseConceptualizationPage extends ConsumerWidget {
  const CaseConceptualizationPage({
    super.key,
    required this.role,
    required this.patientId,
    this.onSharePdf,
    this.pdfPreviewBuilder,
  });

  final ProfileRole role;
  final String patientId;

  /// Injeta o compartilhamento do PDF (testes). Padrão: folha do sistema.
  final PdfShareFn? onSharePdf;

  /// Troca o visualizador de páginas da prévia (testes/renders).
  final Widget Function(BuildContext, Uint8List)? pdfPreviewBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctx = StaffMentalMapContext(role: role, patientId: patientId);
    final async = ref.watch(staffMentalMapProvider(ctx));

    return AppCanopyScaffold(
      body: AppHeaderScroll(
        header: PatientContextHeader(
          patientId: patientId,
          pageTitle: 'Conceitualização',
          role: role,
          actions: [
            PatientHeaderActionBtn(
              label: 'PDF',
              icon: Icons.picture_as_pdf_outlined,
              onTap: () async {
                final data = ref.read(staffMentalMapProvider(ctx)).valueOrNull;
                if (data == null) {
                  showErrorBanner(
                    context,
                    'Aguarde os dados carregarem para exportar.',
                  );
                  return;
                }
                try {
                  final logo = await ref
                      .read(documentLogoRepositoryProvider)
                      .downloadOwn();
                  // Prévia primeiro: nada é baixado nem enviado até tocar
                  // em "Compartilhar" na tela de prévia.
                  final bytes = await CaseConceptualizationPdf.build(
                    logoBytes: logo,
                    data: data,
                    concept: ref
                        .read(caseConceptualizationProvider(patientId))
                        .valueOrNull,
                    assessment: ref
                        .read(
                          initialAssessmentProvider(
                            InitialAssessmentContext(
                              role: role,
                              patientId: patientId,
                            ),
                          ),
                        )
                        .valueOrNull,
                  );
                  if (!context.mounted) return;
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      fullscreenDialog: true,
                      builder: (_) => CaseConceptualizationPdfPreviewPage(
                        bytes: bytes,
                        fileName: CaseConceptualizationPdf.fileNameFor(
                          data.patientName,
                        ),
                        onShare: onSharePdf,
                        previewBuilder: pdfPreviewBuilder,
                      ),
                    ),
                  );
                } catch (e) {
                  if (context.mounted) showErrorBanner(context, e);
                }
              },
            ),
            PatientHeaderActionBtn(
              label: 'Word',
              inMenu: true,
              icon: Icons.description_outlined,
              onTap: () async {
                final data = ref.read(staffMentalMapProvider(ctx)).valueOrNull;
                if (data == null) {
                  showErrorBanner(
                    context,
                    'Aguarde os dados carregarem para exportar.',
                  );
                  return;
                }
                try {
                  final logo = await ref
                      .read(documentLogoRepositoryProvider)
                      .downloadOwn();
                  await CaseConceptualizationWord.shareOrOpen(
                    logoBytes: logo,
                    data: data,
                    concept: ref
                        .read(caseConceptualizationProvider(patientId))
                        .valueOrNull,
                    assessment: ref
                        .read(
                          initialAssessmentProvider(
                            InitialAssessmentContext(
                              role: role,
                              patientId: patientId,
                            ),
                          ),
                        )
                        .valueOrNull,
                  );
                } catch (e) {
                  if (context.mounted) showErrorBanner(context, e);
                }
              },
            ),
            PatientHeaderActionBtn(
              label: 'Editar',
              icon: Icons.edit_outlined,
              onTap: () async {
                await context.push(
                  MentalMapRoutes.staffCaseConceptualizationEdit(
                    role: role,
                    patientId: patientId,
                  ),
                );
                ref.invalidate(caseConceptualizationProvider(patientId));
              },
            ),
            PatientHeaderActionBtn(
              label: 'Apresentar',
              icon: Icons.present_to_all_outlined,
              inMenu: true,
              onTap: () {
                final data =
                    ref.read(staffMentalMapProvider(ctx)).valueOrNull;
                if (data == null) {
                  showErrorBanner(
                    context,
                    'Aguarde os dados carregarem para apresentar.',
                  );
                  return;
                }
                final concept =
                    ref.read(caseConceptualizationProvider(patientId))
                        .valueOrNull;
                final assessment = ref
                    .read(
                      initialAssessmentProvider(
                        InitialAssessmentContext(
                          role: role,
                          patientId: patientId,
                        ),
                      ),
                    )
                    .valueOrNull;
                final integrations = ref
                        .read(personalityIntegrationsProvider(patientId))
                        .valueOrNull ??
                    const [];
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    fullscreenDialog: true,
                    builder: (_) => PresentationModeShell(
                      builder: (ctx2, hide) => _Body(
                        role: role,
                        patientId: patientId,
                        data: data,
                        concept: concept,
                        assessment: assessment,
                        personalityIntegrations: integrations,
                        onFill: (_) {},
                        patientNameOverride: hide ? 'Paciente' : null,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        body: AsyncStateBody<MentalMapData>(
          asyncValue: async,
          onRetry: () => ref.invalidate(staffMentalMapProvider(ctx)),
          emptyMessage:
              'Ainda não há dados clínicos suficientes para montar a síntese.',
          emptyIcon: Icons.summarize_outlined,
          dataBuilder: (data) => _Body(
            role: role,
            patientId: patientId,
            data: data,
            onFill: (section) async {
              // Mesmos destinos dos botões "Abrir …" do editor: 2, 3 e 4 em
              // Demandas Terapêuticas; 6 em Problemas; 8.2 e 9 em Questionários;
              // 12 em Objetivos. Os demais, no editor, já rolado até o item.
              final external = switch (section) {
                '2' || '3' || '4' => TherapyDemandsRoutes.staff(
                  role: role,
                  patientId: patientId,
                ),
                '6' => PatientProblemRoutes.staffList(
                  role: role,
                  patientId: patientId,
                ),
                '8.2' || '9' => QuestionnaireRoutes.list(
                  role: role,
                  patientId: patientId,
                ),
                '12' => TherapyGoalRoutes.staffList(
                  role: role,
                  patientId: patientId,
                ),
                _ => null,
              };
              await context.push(
                external ??
                    MentalMapRoutes.staffCaseConceptualizationEdit(
                      role: role,
                      patientId: patientId,
                      focus: section,
                    ),
              );
              ref.invalidate(caseConceptualizationProvider(patientId));
              if (external != null) ref.invalidate(staffMentalMapProvider(ctx));
            },
            concept: ref
                .watch(caseConceptualizationProvider(patientId))
                .valueOrNull,
            assessment: ref
                .watch(
                  initialAssessmentProvider(
                    InitialAssessmentContext(role: role, patientId: patientId),
                  ),
                )
                .valueOrNull,
            personalityIntegrations:
                ref
                    .watch(personalityIntegrationsProvider(patientId))
                    .valueOrNull ??
                const [],
            logoBytes: ref.watch(documentLogoProvider).valueOrNull,
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.role,
    required this.patientId,
    required this.data,
    this.concept,
    this.assessment,
    this.personalityIntegrations = const [],
    required this.onFill,
    this.logoBytes,
    this.patientNameOverride,
  });

  /// Toque num item em branco: abre o lugar onde ele é preenchido.
  final void Function(String section) onFill;

  /// Logo de quem está vendo (null = logo padrão do EsquemaCore).
  final Uint8List? logoBytes;
  final ProfileRole role;
  final String patientId;
  final MentalMapData data;
  final CaseConceptualization? concept;
  final InitialAssessment? assessment;
  final List<PersonalityAssessment> personalityIntegrations;

  /// Quando não nulo, substitui qualquer exibição do nome real da paciente.
  final String? patientNameOverride;

  @override
  Widget build(BuildContext context) {
    final summary = data.caseSummary;
    final core = data.clinicalCore;

    // Desktop (≥ 900): mesmo conteúdo no visual de documento (folha centrada,
    // títulos numerados e quadros). Mobile: lista de cartões como sempre.
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= _kDocumentMinWidth;
      final list = ListView(
        padding: wide
            ? const EdgeInsets.fromLTRB(40, 32, 40, 40)
            : const EdgeInsets.fromLTRB(14, 14, 14, 32),
        children: _children(context, summary, core, wide),
      );
      if (!wide) return list;
      return _DocMode(
        wide: true,
        child: ColoredBox(
          color: const Color(0xFFEEF1F7),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 940),
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFD5DCEB)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1A0D1B3D),
                      blurRadius: 24,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: list,
              ),
            ),
          ),
        ),
      );
    });
  }

  List<Widget> _children(BuildContext context, MentalMapCaseSummary summary,
      MentalMapClinicalCore core, bool wide) {
    return [
        if (patientNameOverride != null) ...[
          const HomologationInfoBanner(
            message:
                'Textos escritos por você aparecem como estão; revise antes de apresentar.',
          ),
          const SizedBox(height: 12),
        ],
        wide ? _docTitle(context) : _hero(context),
        const SizedBox(height: 10),
        const Align(
          alignment: Alignment.centerLeft,
          child: VisibilityBadge(
            Visibilidade.soEquipe,
            key: Key('conceptualization_visibility_badge'),
          ),
        ),
        const SizedBox(height: 12),
        if (personalityIntegrations.isNotEmpty) ...[
          _PersonalityLink(
            role: role,
            patientId: patientId,
            items: personalityIntegrations,
          ),
          const SizedBox(height: 12),
        ],

        // 1. Informações básicas do cliente — oculto em modo apresentação com
        // 'Ocultar nome' ativo para não expor dados de identificação.
        if (patientNameOverride == null)
          _Section(
            number: '1',
            title: 'Informações básicas do cliente',
            framed: !wide,
            child: wide
                ? _basicsDoc(assessment?.basics)
                : _BasicInfoSection(basics: assessment?.basics),
          ),

        // 2. Motivo da terapia
        _Section(
          number: '2',
          title: 'Motivo da terapia',
          child: _motivo(context, summary, concept?.motivoInitial, concept?.motivoCurrent),
        ),

        // 3. Impressões gerais (campos do terapeuta).
        _Section(
          number: '3',
          title: 'Impressões gerais',
          child: (concept?.hasGeneralImpressions ?? false)
              ? _impressions(concept!.generalImpressions)
              : _Placeholder(
                  'Como o cliente se apresenta (inicial/atual) — a preencher.',
                  key: const Key('fill_3'),
                  onTap: () => onFill('3'),
                ),
        ),

        // 4. Perspectiva diagnóstica (campos do terapeuta).
        _Section(
          number: '4',
          title: 'Perspectiva diagnóstica',
          child: (concept?.hasDiagnosis ?? false)
              ? _diagnosisView(concept!.diagnosis)
              : _Placeholder(
                  'Sistema (CID-11/DSM-5) e diagnósticos — a preencher.',
                  key: const Key('fill_4'),
                  onTap: () => onFill('4'),
                ),
        ),

        // 5. Funcionamento — avaliação clínica do terapeuta (documento §5).
        _Section(
          number: '5',
          title: 'Nível de funcionamento',
          child: wide
              ? ((concept?.hasFunctioning ?? false)
                  ? _FunctioningDoc(
                      functioning: concept?.functioning,
                      lifeAreas: assessment?.lifeAreas ?? const [],
                    )
                  // #25: em branco, o quadro inteiro é tocável (como no mobile).
                  : InkWell(
                      key: const Key('fill_5'),
                      onTap: () => onFill('5'),
                      child: _FunctioningDoc(
                        functioning: concept?.functioning,
                        lifeAreas: assessment?.lifeAreas ?? const [],
                      ),
                    ))
              : (concept?.hasFunctioning ?? false)
                  ? _FunctioningView(functioning: concept!.functioning)
                  : _LifeAreaFallback(
                      lifeAreas: assessment?.lifeAreas ?? const [],
                      onFill: () => onFill('5')),
        ),

        // 6. Problemas de vida — narrativa do terapeuta (documento §6).
        _Section(
          number: '6',
          title: 'Principais problemas de vida',
          child: (concept?.hasLifeProblems ?? false)
              ? _LifeProblemsView(problems: concept!.lifeProblems)
              : data.activeProblems.isEmpty
                  ? _Placeholder('Nenhum problema registrado ainda.',
                      key: const Key('fill_6'), onTap: () => onFill('6'))
                  : Column(
                      children: [
                        for (final p in data.activeProblems)
                          _BulletRow(
                            text: p.title,
                            trailing: p.intensity == null
                                ? null
                                : '${p.intensity}/10',
                          ),
                      ],
                    ),
        ),

        // 7. Origens infantis e adolescentes dos problemas atuais.
        _Section(
          number: '7',
          title: 'Origens infantis e adolescentes',
          child: _OriginsSection(concept: concept, onFill: onFill),
        ),

        // 8.1. Todos os esquemas identificados nas 9 necessidades.
        _Section(
          number: '8.1',
          title: 'Todos os esquemas identificados',
          child: (concept?.hasAllSchemas ?? false)
              ? Text(concept!.allSchemas!, style: const TextStyle(height: 1.6))
              : _Placeholder('Lista completa de esquemas — a preencher.',
                  key: const Key('fill_8.1'), onTap: () => onFill('8.1')),
        ),

        // 8.2. Esquemas centrais — seleção curada do terapeuta (documento §8.2).
        _Section(
          number: '8.2',
          title: 'Esquemas desadaptativos centrais',
          child: (concept?.hasCentralSchemas ?? false)
              ? _CentralSchemasView(schemas: concept!.centralSchemas)
              : core.topSchemas.isEmpty
                  ? _Placeholder('Sem YSQ concluído.',
                      key: const Key('fill_8.2'), onTap: () => onFill('8.2'))
                  : _SchemasList(schemas: core.topSchemas),
        ),

        // 9. Modos — avaliação do terapeuta (documento §9.1–9.4).
        _Section(
          number: '9',
          title: 'Modos de esquema',
          child: (concept?.hasModeAssessment ?? false)
              ? _ModeAssessmentView(modes: concept!.modeAssessment)
              : core.topModes.isEmpty
                  ? _Placeholder('Sem YAMI concluído.',
                      key: const Key('fill_9'), onTap: () => onFill('9'))
                  : _ModesList(modes: core.topModes),
        ),

        // 10. Sequência de modos (campos do terapeuta).
        _Section(
          number: '10',
          title: 'Sequência de modos',
          child: (concept?.hasAnySequence ?? false)
              ? _SequencesList(concept: concept!)
              : _Placeholder('Gatilho → sequência de modos — a preencher.',
                  key: const Key('fill_10'), onTap: () => onFill('10')),
        ),

        // 11. Relação terapêutica (campos do terapeuta).
        _Section(
          number: '11',
          title: 'Relação terapêutica',
          child: (concept?.hasRelationship ?? false)
              ? _RelationshipView(rel: concept!.relationship)
              : _Placeholder(
                  'Colaboração e vínculo de reparentalização (1–5) — a preencher.',
                  key: const Key('fill_11'),
                  onTap: () => onFill('11'),
                ),
        ),

        // 12. Objetivos da terapia — plano detalhado do terapeuta (documento §12).
        _Section(
          number: '12',
          title: 'Objetivos da terapia',
          child: (concept?.hasTherapyObjectives ?? false)
              ? _TherapyObjectivesView(objectives: concept!.therapyObjectives)
              : data.activeGoals.isEmpty
                  ? _Placeholder('Nenhum objetivo ativo.',
                      key: const Key('fill_12'), onTap: () => onFill('12'))
                  : Column(
                      children: [
                        for (var i = 0; i < data.activeGoals.length; i++)
                          _GoalRow(index: i + 1, goal: data.activeGoals[i]),
                      ],
                    ),
        ),

        // 13. Comentários adicionais (campo do terapeuta).
        _Section(
          number: '13',
          title: 'Comentários adicionais',
          child: (concept?.hasComments ?? false)
              ? Text(
                  concept!.additionalComments!.trim(),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textPrimary,
                        height: 1.45,
                      ),
                )
              : _Placeholder('Sem comentários adicionais.',
                  key: const Key('fill_13'), onTap: () => onFill('13')),
        ),
    ];
  }

  /// 1 (desktop) — mesmos quadros do PDF/Word: rótulo | resposta.
  Widget _basicsDoc(PatientBasics? b) {
    String join(Iterable<String?> parts) => parts
        .where((e) => (e ?? '').trim().isNotEmpty)
        .map((e) => e!.trim())
        .join('  ·  ');
    String dash(String v) => v.isEmpty ? '—' : v;
    String two(int n) => n.toString().padLeft(2, '0');
    final bd = b?.birthDate;
    final kids = b?.hasChildren == null
        ? null
        : (b!.hasChildren! ? 'Tem filhos' : 'Sem filhos');
    final rows = <(String, String)>[
      ('Nome/ID do cliente', join([data.patientName, b?.preferredName])),
      (
        'Idade / data de nascimento',
        join([
          b?.age == null ? null : '${b!.age} anos',
          bd == null ? null : '${two(bd.day)}/${two(bd.month)}/${bd.year}',
        ])
      ),
      (
        'Relacionamento atual / orientação sexual / filhos',
        join([b?.displayRelationshipStatus, b?.displaySexualOrientation, kids])
      ),
      ('Ocupação e posição', join([b?.occupation])),
      ('Nível educacional mais alto', join([b?.displayEducationLevel])),
      (
        'País de nascimento / religião / grupo étnico',
        join([b?.countryBirth, b?.religiousOrientation, b?.ethnicGroup])
      ),
    ];
    return Column(
      children: [for (final r in rows) _DocRow(label: r.$1, value: dash(r.$2))],
    );
  }

  /// Título no estilo de documento (desktop): logo, título, linha navy e o
  /// quadro do formulário (psicóloga, data, nº de sessões, meses).
  Widget _docTitle(BuildContext context) {
    final theme = Theme.of(context);
    final fh = concept?.formHeader;
    String two(int n) => n.toString().padLeft(2, '0');
    final d = fh?.formDate;
    final date = d == null ? '—' : '${two(d.day)}/${two(d.month)}/${d.year}';
    String v(String? x) => (x ?? '').trim().isEmpty ? '—' : x!.trim();
    final logo = logoBytes != null
        ? Image.memory(logoBytes!,
            key: const Key('doc_logo_custom'),
            height: 48,
            fit: BoxFit.contain,
            alignment: Alignment.centerLeft,
            errorBuilder: (_, __, ___) => _defaultLogo())
        : _defaultLogo();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180), child: logo),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Conceituação de caso',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Terapia do Esquema · itens na ordem do Formulário de Conceituação de Caso (versão 3.8)',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(height: 2, color: AppColors.navy),
        const SizedBox(height: 12),
        _DocRow(label: 'Psicóloga', value: v(fh?.therapistName)),
        _DocRow(label: 'Data', value: date),
        _DocRow(label: 'Número de sessões', value: v(fh?.sessionsCount?.toString())),
        _DocRow(
            label: 'Meses desde a primeira sessão',
            value: v(fh?.monthsSinceFirst?.toString())),
      ],
    );
  }

  Widget _defaultLogo() => Image.asset(
        CaseConceptualizationPdf.defaultLogoAsset,
        key: const Key('doc_logo_default'),
        height: 64,
        fit: BoxFit.contain,
        alignment: Alignment.centerLeft,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );

  Widget _impressions(GeneralImpressions g) {
    return Builder(builder: (context) {
      final theme = Theme.of(context);
      Widget part(String label, String? value) {
        if ((value ?? '').trim().isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w700,
                    fontSize: 9,
                  )),
              const SizedBox(height: 2),
              Text(value!.trim(),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: AppColors.textPrimary, height: 1.45)),
            ],
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          part('Inicialmente', g.initial),
          part('Atualmente', g.current),
        ],
      );
    });
  }

  Widget _diagnosisView(Diagnosis d) {
    return Builder(builder: (context) {
      final theme = Theme.of(context);
      final items = d.items.where((e) => !e.isEmpty).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((d.system ?? '').trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.surfaceTintBlue,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  d.system!.trim(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.blue,
                  ),
                ),
              ),
            ),
          if (d.noDiagnosis)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Text(
                'Sem diagnóstico estabelecido no momento.',
                style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textPrimary,
                    fontStyle: FontStyle.italic,
                    height: 1.4),
              ),
            ),
          for (final e in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: RichText(
                text: TextSpan(
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: AppColors.textPrimary, height: 1.4),
                  children: [
                    TextSpan(
                      text: (e.name ?? '').trim(),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if ((e.code ?? '').trim().isNotEmpty)
                      TextSpan(
                        text: '  ·  ${e.code!.trim()}',
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    if (e.metaLine(d.system) != null)
                      TextSpan(
                        text: '\n${e.metaLine(d.system)}',
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    if ((e.notes ?? '').trim().isNotEmpty)
                      TextSpan(
                        text: '\n${e.notes!.trim()}',
                        style: const TextStyle(
                            color: AppColors.textMuted,
                            fontStyle: FontStyle.italic),
                      ),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }

  Widget _hero(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, Color(0xFF2E3F6E)],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TERAPIA DO ESQUEMA · SÍNTESE',
            style: theme.textTheme.labelSmall?.copyWith(
              color: const Color(0xFF9DB2E0),
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              fontSize: 9,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Conceitualização de caso',
            style: theme.textTheme.titleLarge?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            patientNameOverride ?? data.patientName,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: const Color(0xFFC9D6F0)),
          ),
        ],
      ),
    );
  }

  Widget _motivo(BuildContext context, MentalMapCaseSummary s,
      String? motivoInitial, String? motivoCurrent) {
    final hasPatientReason = (s.patientReason ?? '').trim().isNotEmpty;
    final parts = <({String label, String? value})>[
      (label: 'Contexto de vida atual', value: s.currentLifeContext),
      (label: 'Demandas terapêuticas', value: s.therapyDemands),
      (label: 'Resumo da queixa', value: s.intakeSummary),
      (label: 'a. Inicialmente', value: motivoInitial),
      (label: 'b. Atualmente', value: motivoCurrent),
    ].where((e) => (e.value ?? '').trim().isNotEmpty).toList();

    if (!hasPatientReason && parts.isEmpty) {
      return _Placeholder('Motivo/queixa ainda não registrado.',
          key: const Key('fill_2'), onTap: () => onFill('2'));
    }
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Voz do paciente — campo preenchido pelo próprio paciente no Conhecer.
        if (hasPatientReason) ...[
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: const Color(0xFFEBF4FF),
              border: Border.all(color: const Color(0xFFBDD9F5)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.person_outline,
                        size: 12, color: Color(0xFF185FA5)),
                    const SizedBox(width: 4),
                    Text(
                      'RELATADO PELO PACIENTE',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFF185FA5),
                        fontWeight: FontWeight.w700,
                        fontSize: 9,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  s.patientReason!.trim(),
                  style: theme.textTheme.bodySmall?.copyWith(
                      color: const Color(0xFF0D1B3D), height: 1.5),
                ),
              ],
            ),
          ),
        ],
        // Campos do terapeuta
        for (final p in parts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.label.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w700,
                    fontSize: 9,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  p.value!.trim(),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: AppColors.textPrimary, height: 1.45),
                ),
              ],
            ),
          ),
      ],
    );
  }

}

class _Section extends StatelessWidget {
  const _Section({
    required this.number,
    required this.title,
    required this.child,
    this.framed = true,
  });

  /// No desktop, quando o conteúdo já é um quadro próprio, não duplica a moldura.
  final bool framed;

  final String number;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_DocMode.of(context)) {
      return Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(number,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: number.length > 1 ? 11 : 13,
                        fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800, color: AppColors.navy)),
              ),
            ]),
            const SizedBox(height: 4),
            Container(height: 1.5, color: AppColors.navy.withValues(alpha: 0.18)),
            const SizedBox(height: 10),
            if (framed)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  border:
                      Border.all(color: const Color(0xFFB8C4DC), width: 0.8),
                ),
                child: child,
              )
            else
              child,
          ],
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(13),
        border:
            Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    number,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            thickness: 0.5,
            color: theme.colorScheme.outline.withValues(alpha: 0.4),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Cross-referência: avaliações de personalidade que o terapeuta marcou como
/// relevantes para a conceitualização (só-leitura; abre o módulo).
class _PersonalityLink extends StatelessWidget {
  const _PersonalityLink({
    required this.role,
    required this.patientId,
    required this.items,
  });

  final ProfileRole role;
  final String patientId;
  final List<PersonalityAssessment> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceTintBlue,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.blue.withValues(alpha: 0.25)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.psychology_alt_outlined,
                  size: 18, color: AppColors.blue),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Avaliação de personalidade',
                    style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800, color: AppColors.blue)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final a in items)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => context.push(
                PersonalityAssessmentRoutes.staffDetail(
                  role: role,
                  patientId: patientId,
                  assessmentId: a.id,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${a.instrumentDef.name}'
                            '${a.integration.status == null ? '' : ' · ${a.integration.status!.label}'}',
                            style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary),
                          ),
                        ),
                        const Icon(Icons.chevron_right,
                            size: 18, color: AppColors.textMuted),
                      ],
                    ),
                    if (a.integration.links.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: [
                          for (final l in a.integration.links)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(l.label,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.blue)),
                            ),
                        ],
                      ),
                    ],
                    if ((a.integration.note ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(a.integration.note!.trim(),
                          style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.textSecondary, height: 1.4)),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder(this.text, {super.key, this.onTap});

  final String text;

  /// Quando existe um campo para preencher este item, o toque leva até ele.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.edit_note_outlined, size: 15, color: AppColors.textMuted),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.textMuted,
              fontStyle: FontStyle.italic,
              height: 1.4,
              decoration: onTap == null ? null : TextDecoration.underline,
            ),
          ),
        ),
        if (onTap != null)
          const Icon(Icons.chevron_right, size: 16, color: AppColors.textMuted),
      ],
    );
    if (onTap == null) return row;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: row),
    );
  }
}

class _BulletRow extends StatelessWidget {
  const _BulletRow({required this.text, this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 5, right: 7),
            child: SizedBox(
              width: 5,
              height: 5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.textMuted,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.textPrimary, height: 1.4),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            Text(
              trailing!,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GoalRow extends StatelessWidget {
  const _GoalRow({required this.index, required this.goal});

  final int index;
  final MentalMapGoalSummary goal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prazoColor = goal.isOverdue ? AppColors.error : AppColors.textMuted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 18,
            height: 18,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.surfaceTintBlue,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$index',
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                color: AppColors.blue,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  goal.title,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
                if ((goal.description ?? '').isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    goal.description!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 5),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: (goal.progress / 100).clamp(0.0, 1.0),
                          minHeight: 5,
                          backgroundColor:
                              AppColors.blue.withValues(alpha: 0.15),
                          color: AppColors.blue,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${goal.progress}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.blue,
                      ),
                    ),
                  ],
                ),
                if (goal.linkedLabels.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [
                      for (final l in goal.linkedLabels)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceTintBlue,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            l,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppColors.blue,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if ((goal.targetDateLabel ?? '').isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        goal.isOverdue
                            ? Icons.event_busy_outlined
                            : Icons.event_outlined,
                        size: 12,
                        color: prazoColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        goal.isOverdue
                            ? 'Prazo vencido · ${goal.targetDateLabel}'
                            : 'Prazo: ${goal.targetDateLabel}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: prazoColor,
                          fontWeight:
                              goal.isOverdue ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Color _catColor(String key) => switch (key) {
      'blue' => AppColors.blue,
      'warning' => AppColors.warning,
      'error' => AppColors.error,
      'success' => AppColors.success,
      'purple' => AppColors.purple,
      'cyan' => AppColors.cyan,
      _ => AppColors.cyan,
    };

/// 8 — esquemas priorizados do YSQ, com domínio e descrição (catálogo de ST).
class _SchemasList extends StatelessWidget {
  const _SchemasList({required this.schemas});

  final List<MentalMapScoreHighlight> schemas;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        for (var i = 0; i < schemas.length; i++)
          Builder(builder: (context) {
            final h = schemas[i];
            final info = schemaInfoForCode(h.code);
            final color =
                info == null ? AppColors.cyan : _catColor(info.domain.colorKey);
            return Padding(
              padding: EdgeInsets.only(bottom: i == schemas.length - 1 ? 0 : 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 4,
                    height: 34,
                    margin: const EdgeInsets.only(top: 2, right: 10),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                info?.name ?? h.name,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            if (h.scoreLabel != null &&
                                h.scoreLabel!.trim().isNotEmpty &&
                                h.scoreLabel != '-') ...[
                              const SizedBox(width: 8),
                              Text(
                                h.scoreLabel!,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: color,
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (info != null) ...[
                          const SizedBox(height: 1),
                          Text(
                            info.domain.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                              color: color,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            info.description,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.textSecondary,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}

/// 7 — origens: 7.1 história inicial, 7.2 necessidades, 7.3 temperamento,
/// 7.4 fatores culturais (títulos fiéis ao formulário padrão).
class _OriginsSection extends StatelessWidget {
  const _OriginsSection({required this.concept, required this.onFill});

  final CaseConceptualization? concept;
  final void Function(String section) onFill;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final o = concept?.origins;

    Widget subLabel(String number, String title) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$number ',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  )),
              Expanded(
                child: Text(title.toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9,
                      letterSpacing: 0.3,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textMuted,
                    )),
              ),
            ],
          ),
        );

    Widget text(String? v) => Text(
          v!.trim(),
          style: theme.textTheme.bodySmall
              ?.copyWith(color: AppColors.textPrimary, height: 1.45),
        );

    Widget placeholder(String t, String section) => _Placeholder(t,
        key: Key('fill_$section'), onTap: () => onFill(section));

    Widget block(String number, String title, Widget content) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [subLabel(number, title), content],
          ),
        );

    final hasEarly = (o?.earlyHistory ?? '').trim().isNotEmpty;
    final hasTemp = (o?.temperament ?? '').trim().isNotEmpty;
    final hasCultural = (o?.cultural ?? '').trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        block(
          '7.1',
          'Descrição geral da história inicial',
          hasEarly
              ? text(o!.earlyHistory)
              : placeholder('Resumo da infância/adolescência — a preencher.', '7.1'),
        ),
        block(
          '7.2',
          'Avaliação das necessidades essenciais não atendidas',
          (concept?.hasAnyNeed ?? false)
              ? _NeedsList(concept: concept!)
              : placeholder(
                  'Necessidades essenciais (0–5), origem e esquemas — a preencher.',
                  '7.2'),
        ),
        block(
          '7.3',
          'Possíveis fatores temperamentais/biológicos',
          hasTemp
              ? text(o!.temperament)
              : placeholder(
                  'Facetas do temperamento e fatores biológicos — a preencher.',
                  '7.3'),
        ),
        Padding(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              subLabel('7.4', 'Possíveis fatores culturais, étnicos e religiosos'),
              hasCultural
                  ? text(o!.cultural)
                  : placeholder(
                      'Normas culturais, étnicas e religiosas relevantes — a preencher.',
                      '7.4'),
            ],
          ),
        ),
      ],
    );
  }
}

/// 7.2 — necessidades avaliadas (nota 0–5/X + origem + esquemas).
class _NeedsList extends StatelessWidget {
  const _NeedsList({required this.concept});

  final CaseConceptualization concept;

  Color _ratingColor(String? r) {
    final v = int.tryParse(r ?? '');
    if (v == null) return AppColors.textMuted; // 'X' ou vazio
    if (v <= 1) return AppColors.error;
    if (v <= 3) return AppColors.warning;
    return AppColors.success;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labels = {for (final n in kCoreNeeds) n.key: n.label};
    final filled = concept.unmetNeeds.where((u) => !u.isEmpty).toList();

    return Column(
      children: [
        for (var i = 0; i < filled.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == filled.length - 1 ? 0 : 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 26,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  decoration: BoxDecoration(
                    color: _ratingColor(filled[i].rating).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    (filled[i].rating == null || filled[i].rating!.isEmpty)
                        ? '–'
                        : filled[i].rating!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _ratingColor(filled[i].rating),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        labels[filled[i].needKey] ?? filled[i].needKey,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if ((filled[i].origin ?? '').trim().isNotEmpty)
                        Text(
                          'Origem: ${filled[i].origin!.trim()}',
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: AppColors.textSecondary, height: 1.4),
                        ),
                      if ((filled[i].schemas ?? '').trim().isNotEmpty)
                        Text(
                          'Esquemas: ${filled[i].schemas!.trim()}',
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: AppColors.purple, height: 1.4),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 10 — sequências de modos preenchidas.
class _SequencesList extends StatelessWidget {
  const _SequencesList({required this.concept});

  final CaseConceptualization concept;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seqs = concept.modeSequences.where((s) => !s.isEmpty).toList();

    Widget line(String label, String? value) {
      if ((value ?? '').trim().isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 3),
        child: RichText(
          text: TextSpan(
            style: theme.textTheme.labelSmall
                ?.copyWith(color: AppColors.textSecondary, height: 1.4),
            children: [
              TextSpan(
                text: '$label ',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(text: value!.trim()),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        for (var i = 0; i < seqs.length; i++)
          Container(
            margin: EdgeInsets.only(bottom: i == seqs.length - 1 ? 0 : 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surfaceTint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (seqs[i].trigger ?? '').trim().isEmpty
                      ? 'Sequência ${i + 1}'
                      : 'Gatilho: ${seqs[i].trigger!.trim()}',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(fontWeight: FontWeight.w800, color: AppColors.navy),
                ),
                line('Modos:', seqs[i].activatedModes),
                line('Enfrentamento:', seqs[i].copingMode),
                line('Sequência:', seqs[i].sequence),
                line('Efeito:', seqs[i].effect),
                line('Perpetua:', seqs[i].perpetuation),
              ],
            ),
          ),
      ],
    );
  }
}

/// 11 — relação terapêutica (colaboração + vínculo + reações).
class _RelationshipView extends StatelessWidget {
  const _RelationshipView({required this.rel});

  final TherapeuticRelationship rel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    Widget meter(String label, int? value) {
      final v = (value ?? 0).clamp(0, 5);
      final color = v >= 4
          ? AppColors.success
          : v >= 3
              ? AppColors.warning
              : AppColors.error;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            SizedBox(
              width: 96,
              child: Text(label,
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: AppColors.textSecondary)),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: value == null ? 0 : v / 5,
                  minHeight: 5,
                  backgroundColor: color.withValues(alpha: 0.15),
                  color: color,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              value == null ? '—' : '$v/5',
              style: theme.textTheme.labelSmall
                  ?.copyWith(fontWeight: FontWeight.w800, color: color),
            ),
          ],
        ),
      );
    }

    Widget note(String label, String? value) {
      if ((value ?? '').trim().isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: RichText(
          text: TextSpan(
            style: theme.textTheme.labelSmall
                ?.copyWith(color: AppColors.textSecondary, height: 1.4),
            children: [
              TextSpan(
                  text: '$label ',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              TextSpan(text: value!.trim()),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rel.collaborationRating != null)
          meter('Colaboração', rel.collaborationRating),
        if (rel.bondRating != null) meter('Vínculo', rel.bondRating),
        note('11.1 Reações pessoais do terapeuta ao cliente:',
            rel.therapistReactions),
        note('11.2.2 Colaboração:', rel.collaborationNotes),
        note('11.2.3 Como melhorar a colaboração:', rel.collaborationImprove),
        note('11.3.2 Vínculo:', rel.bondNotes),
        note('11.3.3 Como fortalecer o vínculo:', rel.bondStrengthen),
        note('11.4 Outros fatores:', rel.otherFactors),
      ],
    );
  }
}

/// 9 — modos priorizados do YAMI, com categoria e função (catálogo de ST).
class _ModesList extends StatelessWidget {
  const _ModesList({required this.modes});

  final List<MentalMapScoreHighlight> modes;

  static Color _color(String key) => switch (key) {
        'blue' => AppColors.blue,
        'warning' => AppColors.warning,
        'error' => AppColors.error,
        'success' => AppColors.success,
        _ => AppColors.cyan,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        for (var i = 0; i < modes.length; i++)
          Builder(builder: (context) {
            final h = modes[i];
            final info = schemaModeInfoForCode(h.code);
            final color =
                info == null ? AppColors.cyan : _color(info.category.colorKey);
            return Padding(
              padding: EdgeInsets.only(bottom: i == modes.length - 1 ? 0 : 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 4,
                    height: 34,
                    margin: const EdgeInsets.only(top: 2, right: 10),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                info?.name ?? h.name,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            if (h.scoreLabel != null &&
                                h.scoreLabel!.trim().isNotEmpty &&
                                h.scoreLabel != '-') ...[
                              const SizedBox(width: 8),
                              Text(
                                h.scoreLabel!,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: color,
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (info != null) ...[
                          const SizedBox(height: 1),
                          Text(
                            info.category.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                              color: color,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            info.description,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.textSecondary,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}

// ── Seção 5: fallback — dados do Bloco 3 (Contexto de Vida) ─────────────────

/// Exibido no §5 enquanto o terapeuta ainda não avaliou o funcionamento.
/// Mostra as notas de satisfação/sofrimento do paciente agrupadas pelos
/// 6 grupos clínicos, servindo de referência para a avaliação 1–6.
class _LifeAreaFallback extends StatelessWidget {
  const _LifeAreaFallback({required this.lifeAreas, this.onFill});

  final List<LifeAreaAssessment> lifeAreas;
  final VoidCallback? onFill;

  Color _scoreColor(int? score) {
    if (score == null) return AppColors.textMuted;
    if (score <= 3) return AppColors.error;
    if (score <= 5) return AppColors.warning;
    if (score <= 7) return AppColors.info;
    return AppColors.success;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rated = lifeAreas.where((a) => a.hasRating).toList();

    if (rated.isEmpty) {
      return _Placeholder(
        'Avaliação clínica do terapeuta (escala 1–6) — a preencher.\n'
        'O paciente ainda não preencheu o Contexto de Vida.',
        key: const Key('fill_5'),
        onTap: onFill,
      );
    }

    // Agrupa as áreas pelos 6 grupos clínicos.
    final byGroup = <FunctioningGroup, List<LifeAreaAssessment>>{};
    for (final a in rated) {
      byGroup.putIfAbsent(a.area.group, () => []).add(a);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.info.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.info.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline,
                  size: 14, color: AppColors.info.withValues(alpha: 0.8)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Dados do paciente (Contexto de Vida). '
                  'Avaliação clínica 1–6 ainda não preenchida.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.info.withValues(alpha: 0.85),
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final entry in byGroup.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.key.label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                for (final area in entry.value)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3, left: 4),
                    child: Row(
                      children: [
                        Container(
                          width: 26,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          decoration: BoxDecoration(
                            color: _scoreColor(area.score)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            area.score != null ? '${area.score}' : '—',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: _scoreColor(area.score),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                area.area.label,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              if ((area.guidedAnswer ?? '').trim().isNotEmpty)
                                Text(
                                  area.guidedAnswer!.trim(),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.textMuted,
                                    fontStyle: FontStyle.italic,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (area.suffering != null) ...[
                          const SizedBox(width: 6),
                          Tooltip(
                            message: 'Sofrimento: ${area.suffering}/10',
                            child: Icon(
                              Icons.mood_bad_outlined,
                              size: 14,
                              color: _scoreColor(10 - area.suffering!)
                                  .withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

// ── Seção 5: Funcionamento (avaliação clínica do terapeuta) ──────────────────

class _FunctioningView extends StatelessWidget {
  const _FunctioningView({required this.functioning});

  final FunctioningAssessment functioning;

  Color _ratingColor(int? v) {
    if (v == null) return AppColors.textMuted;
    if (v <= 2) return AppColors.error;
    if (v <= 4) return AppColors.warning;
    return AppColors.success;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = [
      for (final area in kFunctioningAreas)
        (area, functioning.entries[area.key]),
    ].where((e) => e.$2 != null && (e.$2!.rating != null || e.$2!.notApplicable)).toList();

    if (entries.isEmpty) {
      return const _Placeholder('Nível de funcionamento ainda não avaliado.');
    }

    return Column(
      children: [
        for (var i = 0; i < entries.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == entries.length - 1 ? 0 : 10),
            child: Builder(builder: (ctx) {
              final area = entries[i].$1;
              final entry = entries[i].$2!;
              final color = _ratingColor(entry.rating);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 28,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      entry.notApplicable ? 'N/A' : '${entry.rating}',
                      style: TextStyle(
                        fontSize: entry.notApplicable ? 9 : 13,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          area.label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if ((entry.explanation ?? '').trim().isNotEmpty)
                          Text(
                            entry.explanation!.trim(),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.textSecondary,
                              height: 1.4,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            }),
          ),
      ],
    );
  }
}

/// 5 (desktop) — avaliação CLÍNICA 1–6 ou N/A em quadro; as notas 0–10 do
/// Contexto de Vida da paciente entram só como linha secundária identificada.
class _FunctioningDoc extends StatelessWidget {
  const _FunctioningDoc({required this.functioning, required this.lifeAreas});

  final FunctioningAssessment? functioning;
  final List<LifeAreaAssessment> lifeAreas;

  Widget _chip(String t, bool sel, {double w = 24}) => Container(
        width: w,
        height: 24,
        margin: const EdgeInsets.only(right: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: sel ? AppColors.navy : null,
          border: Border.all(
              color: sel ? AppColors.navy : const Color(0xFFB8C4DC), width: 0.8),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(t,
            style: TextStyle(
                fontSize: 11,
                fontWeight: sel ? FontWeight.w800 : FontWeight.w500,
                color: sel ? Colors.white : AppColors.textMuted)),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const line = Color(0xFFB8C4DC);
    final rated = [
      for (final a in lifeAreas)
        if (a.score != null) a,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Nota: 1 = não funcional · 6 = excelente · N/A = não se aplica',
            style: theme.textTheme.labelSmall
                ?.copyWith(color: AppColors.textMuted)),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(border: Border.all(color: line, width: 0.8)),
          child: Column(
            children: [
              for (var i = 0; i < kFunctioningAreas.length; i++)
                () {
                  final area = kFunctioningAreas[i];
                  final e = functioning?.entryFor(area.key) ??
                      const FunctioningEntry();
                  return Container(
                    key: Key('func_row_${area.key}'),
                    decoration: BoxDecoration(
                      border: i == 0
                          ? null
                          : const Border(top: BorderSide(color: line, width: 0.8)),
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            width: 250,
                            color: const Color(0xFFEAF0FA),
                            padding: const EdgeInsets.all(10),
                            child: Text('${area.code} ${area.label}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.navy)),
                          ),
                          const VerticalDivider(width: 0.8, color: line),
                          Padding(
                            padding: const EdgeInsets.all(10),
                            child: Row(children: [
                              for (var v = 1; v <= 6; v++)
                                _chip('$v', !e.notApplicable && e.rating == v),
                              _chip('N/A', e.notApplicable, w: 38),
                            ]),
                          ),
                          const VerticalDivider(width: 0.8, color: line),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Text(
                                (e.explanation ?? '').trim().isEmpty
                                    ? '—'
                                    : e.explanation!.trim(),
                                style: theme.textTheme.bodySmall
                                    ?.copyWith(color: AppColors.textPrimary),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }(),
            ],
          ),
        ),
        if (rated.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
              'Dado da paciente (Contexto de Vida, escala 0–10) — não é a avaliação clínica',
              style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.textMuted, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final a in rated)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F5FA),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('${a.area.label}: ${a.score}/10',
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: AppColors.textSecondary)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

// ── Seção 6: Problemas de vida (narrativa do terapeuta) ──────────────────────

class _LifeProblemsView extends StatelessWidget {
  const _LifeProblemsView({required this.problems});

  final TherapistLifeProblems problems;

  @override
  Widget build(BuildContext context) {
    final items = [
      problems.problem1,
      problems.problem2,
      problems.problem3,
      problems.problem4,
    ].where((p) => (p ?? '').trim().isNotEmpty).toList();

    return Column(
      children: [
        for (final p in items) _BulletRow(text: p!.trim()),
      ],
    );
  }
}

// ── Seção 8: Esquemas curados pelo terapeuta ──────────────────────────────────

class _CentralSchemasView extends StatelessWidget {
  const _CentralSchemasView({required this.schemas});

  final List<CentralSchemaEntry> schemas;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filled = schemas.where((s) => !s.isEmpty).toList();

    return Column(
      children: [
        for (var i = 0; i < filled.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == filled.length - 1 ? 0 : 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 4,
                  height: 34,
                  margin: const EdgeInsets.only(top: 2, right: 10),
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        filled[i].name?.trim() ?? '',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if ((filled[i].description ?? '').trim().isNotEmpty)
                        Text(
                          filled[i].description!.trim(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ── Seção 9: Modos de esquema (avaliação completa do terapeuta) ───────────────

class _ModeAssessmentView extends StatelessWidget {
  const _ModeAssessmentView({required this.modes});

  final SchemaModeAssessment modes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    Widget subTitle(String text) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(
            text.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 9,
              letterSpacing: 0.4,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
        );

    Widget textLine(String label, String? value) {
      if ((value ?? '').trim().isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: RichText(
          text: TextSpan(
            style: theme.textTheme.labelSmall
                ?.copyWith(color: AppColors.textSecondary, height: 1.4),
            children: [
              TextSpan(
                  text: '$label ',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              TextSpan(text: value!.trim()),
            ],
          ),
        ),
      );
    }

    Widget exampleBlock(String label, ModeExample e) {
      final hasContent = (e.trigger ?? '').trim().isNotEmpty ||
          (e.experience ?? '').trim().isNotEmpty ||
          (e.coping ?? '').trim().isNotEmpty;
      if (!hasContent) return const SizedBox.shrink();
      return Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.surfaceTint,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700, color: AppColors.navy)),
            textLine('Gatilho:', e.trigger),
            textLine('Experiência:', e.experience),
            textLine('Enfrentamento:', e.coping),
          ],
        ),
      );
    }

    final m = modes;
    final hm = m.healthyModes;
    final vc = m.vulnerableChild;
    final oc = m.otherChild;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 9.1 Modos saudáveis
        subTitle('9.1 Modos saudáveis'),
        textLine('Naturalidade e espontaneidade:', hm.happyChildSpontaneity),
        textLine('Brincar e divertir-se:', hm.happyChildPlay),
        textLine('Criatividade:', hm.happyChildCreativity),
        textLine('1. Meta-consciência:', hm.adultMetaAwareness),
        textLine('2. Conexão emocional:', hm.adultEmotionalConnection),
        textLine('3. Orientação para a realidade:', hm.adultRealityOrientation),
        textLine('4. Identidade coerente:', hm.adultIdentity),
        textLine('5. Autoafirmação:', hm.adultSelfAssertion),
        textLine('6. Agência:', hm.adultAgency),
        textLine('7. Cuidar além de si:', hm.adultCareForOthers),
        textLine('8. Esperança e significado:', hm.adultHope),

        // 9.2 Modos infantis — Criança Vulnerável
        subTitle('9.2 Criança Vulnerável'),
        textLine('Nome/subtipos:', vc.description),
        textLine('Esquemas:', vc.schemas),
        for (var i = 0; i < vc.examples.length; i++)
          exampleBlock('Exemplo ${i + 1}', vc.examples[i]),

        // 9.2 Outros modos infantis
        if ((oc.description ?? '').trim().isNotEmpty ||
            oc.examples.any((e) =>
                (e.trigger ?? '').isNotEmpty || (e.experience ?? '').isNotEmpty ||
                (e.coping ?? '').isNotEmpty)) ...[
          subTitle('9.2 Outros modos infantis'),
          textLine('Descrição:', oc.description),
          textLine('Esquemas:', oc.schemas),
          for (var i = 0; i < oc.examples.length; i++)
            exampleBlock('Exemplo ${i + 1}', oc.examples[i]),
        ],

        // 9.3 Modos parentais
        if (m.parentalModes.isNotEmpty) ...[
          subTitle('9.3 Modos parentais disfuncionais'),
          for (final p in m.parentalModes.where((e) => !e.isEmpty))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name?.trim() ?? '',
                    style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary),
                  ),
                  if ((p.messages ?? '').trim().isNotEmpty)
                    Text(
                      p.messages!.trim(),
                      style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.textSecondary, height: 1.4),
                    ),
                ],
              ),
            ),
        ],

        // 9.4 Modos de enfrentamento
        if (m.copingModes.isNotEmpty) ...[
          subTitle('9.4 Modos de enfrentamento desadaptativos'),
          for (final c in m.copingModes.where((e) => !e.isEmpty))
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.surfaceTint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      if ((c.name ?? '').trim().isNotEmpty) c.name!.trim(),
                      if ((c.category ?? '').trim().isNotEmpty)
                        '(${c.category!.trim()})',
                    ].join(' '),
                    style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w800, color: AppColors.navy),
                  ),
                  textLine('Esquemas:', c.schemas),
                  textLine('Exemplo:', c.example),
                  textLine('Experiência:', c.experience),
                  textLine('Necessidades:', c.addresses),
                  textLine('Valor percebido:', c.perceivedValue),
                  textLine('Consequências:', c.consequences),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

// ── Seção 12: Objetivos detalhados do terapeuta ──────────────────────────────

class _TherapyObjectivesView extends StatelessWidget {
  const _TherapyObjectivesView({required this.objectives});

  final List<TherapyObjectiveEntry> objectives;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filled = objectives.where((o) => !o.isEmpty).toList();

    Widget line(String label, String? value) {
      if ((value ?? '').trim().isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 3),
        child: RichText(
          text: TextSpan(
            style: theme.textTheme.labelSmall
                ?.copyWith(color: AppColors.textSecondary, height: 1.4),
            children: [
              TextSpan(
                  text: '$label ',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              TextSpan(text: value!.trim()),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        for (var i = 0; i < filled.length; i++)
          Container(
            margin: EdgeInsets.only(bottom: i == filled.length - 1 ? 0 : 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surfaceTint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 18,
                      height: 18,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: AppColors.surfaceTintBlue,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: AppColors.blue,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        filled[i].goal?.trim() ?? '',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
                line('Esquemas/modos:', filled[i].schemasModes),
                line('Comportamentos saudáveis:', filled[i].healthyBehaviors),
                line('Intervenções:', filled[i].interventions),
                line('Progresso:', filled[i].progress),
              ],
            ),
          ),
      ],
    );
  }
}

// ── Seção 1: Informações básicas ──────────────────────────────────────────────

class _BasicInfoSection extends StatelessWidget {
  const _BasicInfoSection({this.basics});

  final PatientBasics? basics;

  @override
  Widget build(BuildContext context) {
    final b = basics;
    if (b == null) {
      return const _Placeholder('Dados do paciente ainda não disponíveis.');
    }

    String? ageStr;
    if (b.age != null) {
      ageStr = '${b.age} anos';
    } else if (b.birthDate != null) {
      final bd = b.birthDate!;
      ageStr =
          '${bd.day.toString().padLeft(2, '0')}/${bd.month.toString().padLeft(2, '0')}/${bd.year}';
    }

    final rows = <(String, String?)>[
      ('Nome preferido', b.preferredName),
      ('Idade', ageStr),
      ('Profissão/Ocupação', b.occupation),
      ('Com quem mora', b.livesWith),
      if (b.hasChildren != null) ('Tem filhos', b.hasChildren! ? 'Sim' : 'Não'),
      if (b.hasChildren == true) ('Sobre os filhos', b.childrenNotes),
      ('Nível educacional', b.displayEducationLevel),
      ('Estado civil', b.displayRelationshipStatus),
      ('Orientação sexual', b.displaySexualOrientation),
      ('País de nascimento', b.countryBirth),
      ('Grupo étnico', b.ethnicGroup),
      ('Religião/Espiritualidade', b.religiousOrientation),
    ].where((r) => (r.$2 ?? '').trim().isNotEmpty).toList();

    if (rows.isEmpty) {
      return const _Placeholder(
          'Preencha os dados básicos em Conhecer → Dados Iniciais.');
    }

    return Column(
      children: [
        for (final r in rows) _BulletRow(text: '${r.$1}: ${r.$2}'),
      ],
    );
  }
}
