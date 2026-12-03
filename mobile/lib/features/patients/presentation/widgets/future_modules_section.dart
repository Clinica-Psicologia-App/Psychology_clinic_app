import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/app_motion.dart';
import '../../../../shared/widgets/module_grid_card.dart';
import '../../../clinic_entitlements/domain/clinic_feature_entitlement.dart';
import '../../../clinic_entitlements/providers/clinic_entitlements_providers.dart';
import '../../../daily_monitors/presentation/daily_monitor_routes.dart';
import '../../../initial_assessment/presentation/initial_assessment_routes.dart';
import '../../../life_story/presentation/life_story_routes.dart';
import '../../../mental_map/presentation/mental_map_routes.dart';
import '../../../patient_infographic/presentation/patient_infographic_route_helpers.dart';
import '../../../patient_library/presentation/patient_library_routes.dart';
import '../../../patient_timeline/presentation/patient_timeline_routes.dart';
import '../../../psychoeducation/presentation/psychoeducation_routes.dart';
import '../../../patient_check_ins/presentation/patient_check_in_routes.dart';
import '../../../therapy_demands/presentation/therapy_demands_routes.dart';
import '../../../personality_assessment/presentation/personality_assessment_routes.dart';
import '../../../profile/domain/profile_role.dart';
import '../../../questionnaires/presentation/questionnaire_routes.dart';
import '../../../therapy_goals/presentation/therapy_goal_routes.dart';
import '../../../healthy_resources/presentation/healthy_resources_routes.dart';
import '../../../therapy_resources/presentation/therapy_resource_routes.dart';

/// Um módulo da ficha. [onTap] nulo = bloqueado (plano) ou em espera.
class PatientModuleSpec {
  const PatientModuleSpec({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accentColor;
  final VoidCallback? onTap;
}

/// Um dos cinco grupos de módulos da ficha.
class PatientModuleGroup {
  const PatientModuleGroup({
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.modules,
  });

  final String title;
  final String subtitle;
  final Color accentColor;
  final List<PatientModuleSpec> modules;
}

/// Seção de módulos clínicos do paciente (visão do psicólogo).
/// Organizada em 5 grandes eixos: Conhecer, Avaliar, Compreender, Intervir e Acompanhar.
class FutureModulesSection extends ConsumerStatefulWidget {
  const FutureModulesSection({
    super.key,
    required this.role,
    required this.patientId,
    this.layout,
  });

  final ProfileRole role;
  final String patientId;

  /// Outra apresentação dos mesmos grupos (ficha de desktop). Nulo = a grade
  /// do celular.
  final Widget Function(List<PatientModuleGroup> groups)? layout;

  @override
  ConsumerState<FutureModulesSection> createState() =>
      _FutureModulesSectionState();
}

class _FutureModulesSectionState extends ConsumerState<FutureModulesSection> {
  bool _navigating = false;

  // Só trava o toque duplo: nada na grade depende disso, então sem setState.
  Future<void> _push(String route, {Object? extra}) async {
    if (_navigating || !mounted) return;
    _navigating = true;
    try {
      await context.push(route, extra: extra);
    } finally {
      _navigating = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.role;
    final patientId = widget.patientId;
    final entitlementsAsync = ref.watch(currentClinicEntitlementsProvider);
    final entitlements =
        entitlementsAsync.valueOrNull ?? ClinicFeatureEntitlements.empty;
    final isLoading = entitlementsAsync.isLoading;

    VoidCallback? gatedTap(String featureKey, VoidCallback action) {
      if (isLoading) return null;
      return entitlements.isEnabled(featureKey) ? action : null;
    }

    String gatedSubtitle({
      required String featureKey,
      required String subtitle,
    }) {
      if (isLoading) return 'Validando permissões...';
      if (!entitlements.isEnabled(featureKey)) {
        return 'Bloqueado pelo plano da clínica.';
      }
      return subtitle;
    }

    final groups = <PatientModuleGroup>[
      // ── 1. Conhecer meu paciente ──────────────────────────────────────────
      PatientModuleGroup(
        title: 'Conhecer meu paciente',
        subtitle: 'História, vínculos e contexto de vida.',
        accentColor: AppColors.cyan,
        modules: [
          PatientModuleSpec(
            icon: Icons.assignment_ind_outlined,
            title: 'Dados Iniciais',
            subtitle: 'Motivo, funcionamento e impressões.',
            accentColor: AppColors.cyan,
            onTap: () => _push(
              InitialAssessmentRoutes.staff(role: role, patientId: patientId),
            ),
          ),
          PatientModuleSpec(
            icon: Icons.donut_large_outlined,
            title: 'Contexto de Vida',
            subtitle: 'Mapa da Vida e funcionamento atual.',
            accentColor: AppColors.cyan,
            onTap: () => _push(
              InitialAssessmentRoutes.staffContext(
                role: role,
                patientId: patientId,
              ),
            ),
          ),
          PatientModuleSpec(
            icon: Icons.record_voice_over_outlined,
            title: 'Demandas Terapêuticas',
            subtitle: 'Motivos, impressões e perspectiva diagnóstica.',
            accentColor: AppColors.cyan,
            onTap: () => _push(
              TherapyDemandsRoutes.staff(role: role, patientId: patientId),
            ),
          ),
          PatientModuleSpec(
            icon: Icons.timeline_outlined,
            title: 'Linha do Tempo',
            subtitle: 'Eventos da história terapêutica.',
            accentColor: AppColors.moduleTimeline,
            onTap: () => _push(
              PatientTimelineRoutes.staffList(
                role: role,
                patientId: patientId,
              ),
            ),
          ),
          PatientModuleSpec(
            icon: Icons.family_restroom_outlined,
            title: 'Genograma',
            subtitle: 'Pessoas e relações familiares.',
            accentColor: AppColors.cyan,
            // Abre direto no diagrama; lista e painel ficam no topo dele.
            onTap: () => _push(
              LifeStoryRoutes.genogramDiagram,
              extra: patientId,
            ),
          ),
          PatientModuleSpec(
            icon: Icons.spa_outlined,
            title: 'Recursos Saudáveis',
            subtitle: 'Capacidades e apoios presentes no paciente.',
            accentColor: AppColors.cyan,
            onTap: () => _push(
              HealthyResourcesRoutes.staffList(
                role: role,
                patientId: patientId,
              ),
            ),
          ),
        ],
      ),

      // ── 2. Avaliar ────────────────────────────────────────────────────────
      PatientModuleGroup(
        title: 'Avaliar',
        subtitle: 'Instrumentos psicológicos e resultados.',
        accentColor: AppColors.blue,
        modules: [
          PatientModuleSpec(
            icon: Icons.schema_outlined,
            title: 'Esquemas',
            subtitle: gatedSubtitle(
              featureKey: 'questionnaires',
              subtitle: 'YPI, YSQ e instrumentos de esquema.',
            ),
            accentColor: AppColors.moduleQuestionnaires,
            onTap: gatedTap(
              'questionnaires',
              () => _push(
                QuestionnaireRoutes.list(role: role, patientId: patientId),
              ),
            ),
          ),
          PatientModuleSpec(
            icon: Icons.psychology_alt_outlined,
            title: 'Personalidade',
            subtitle: 'Registro de resultados (NEO PI-R), perfil e facetas.',
            accentColor: AppColors.blue,
            onTap: () => _push(
              PersonalityAssessmentRoutes.staffList(
                role: role,
                patientId: patientId,
              ),
            ),
          ),
          PatientModuleSpec(
            icon: Icons.handshake_outlined,
            title: 'Apego',
            subtitle: gatedSubtitle(
              featureKey: 'questionnaires',
              subtitle: 'Estilos e padrões de vinculação.',
            ),
            accentColor: AppColors.moduleQuestionnaires,
            onTap: gatedTap(
              'questionnaires',
              () => _push(
                QuestionnaireRoutes.list(role: role, patientId: patientId),
                extra: 'attachment',
              ),
            ),
          ),
        ],
      ),

      // ── 3. Compreender ────────────────────────────────────────────────────
      PatientModuleGroup(
        title: 'Compreender',
        subtitle: 'Formulação e visão integrada do caso.',
        accentColor: AppColors.purple,
        modules: [
          PatientModuleSpec(
            icon: Icons.summarize_outlined,
            title: 'Conceitualização de Caso',
            subtitle: 'Formulação clínica integrada.',
            accentColor: AppColors.purple,
            onTap: () => _push(
              MentalMapRoutes.staffCaseConceptualization(
                role: role,
                patientId: patientId,
              ),
            ),
          ),
          PatientModuleSpec(
            icon: Icons.hub_outlined,
            title: 'Mapa Mental',
            subtitle: 'Visão integrada dos dados clínicos.',
            accentColor: AppColors.moduleMentalMap,
            onTap: () => _push(
              MentalMapRoutes.staffList(role: role, patientId: patientId),
            ),
          ),
          PatientModuleSpec(
            icon: Icons.auto_graph_outlined,
            title: 'Infográficos',
            subtitle: gatedSubtitle(
              featureKey: 'reports',
              subtitle: 'Retrato visual do caso, pronto para exportar.',
            ),
            accentColor: AppColors.purple,
            onTap: gatedTap(
              'reports',
              () => _push(
                PatientInfographicRoutes.staffList(
                  role: role,
                  patientId: patientId,
                ),
              ),
            ),
          ),
        ],
      ),

      // ── 4. Intervir ───────────────────────────────────────────────────────
      PatientModuleGroup(
        title: 'Intervir',
        subtitle: 'Planejamento e recursos de intervenção.',
        accentColor: AppColors.purple,
        modules: [
          PatientModuleSpec(
            icon: Icons.flag_outlined,
            title: 'Plano Terapêutico',
            subtitle: 'Metas e objetivos da terapia.',
            accentColor: AppColors.purple,
            onTap: () => _push(
              TherapyGoalRoutes.staffList(role: role, patientId: patientId),
            ),
          ),
          PatientModuleSpec(
            icon: Icons.menu_book_outlined,
            title: 'Recursos Terapêuticos',
            subtitle: gatedSubtitle(
              featureKey: 'resources',
              subtitle: 'Materiais e progresso do paciente.',
            ),
            accentColor: AppColors.moduleResources,
            onTap: gatedTap(
              'resources',
              () => _push(
                TherapyResourceRoutes.staffList(
                  role: role,
                  patientId: patientId,
                ),
              ),
            ),
          ),
          PatientModuleSpec(
            icon: Icons.movie_filter_outlined,
            title: 'Biblioteca de filmes',
            subtitle: gatedSubtitle(
              featureKey: 'resources',
              subtitle: 'Filmes e séries por esquema — indicar ao paciente.',
            ),
            accentColor: AppColors.purple,
            onTap: gatedTap(
              'resources',
              () => _push(
                PatientLibraryRoutes.staffCatalog(
                  role: role,
                  patientId: patientId,
                ),
              ),
            ),
          ),
          PatientModuleSpec(
            icon: Icons.auto_stories_outlined,
            title: 'Psicoeducação',
            subtitle: gatedSubtitle(
              featureKey: 'resources',
              subtitle: 'Módulos que o paciente vê na jornada.',
            ),
            accentColor: AppColors.moduleMentalMap,
            onTap: gatedTap(
              'resources',
              () => _push(PsychoeducationRoutes.psychologist),
            ),
          ),
        ],
      ),

      // ── 5. Acompanhar ─────────────────────────────────────────────────────
      PatientModuleGroup(
        title: 'Acompanhar',
        subtitle: 'Monitoramento contínuo entre sessões.',
        accentColor: AppColors.moduleCheckIn,
        modules: [
          PatientModuleSpec(
            icon: Icons.fact_check_outlined,
            title: 'Check-in',
            subtitle: 'Humor, modos e esquemas em linha do tempo.',
            accentColor: AppColors.moduleCheckIn,
            onTap: () => _push(
              PatientCheckInRoutes.staffList(role: role, patientId: patientId),
            ),
          ),
          PatientModuleSpec(
            icon: Icons.monitor_heart_outlined,
            title: 'Diário',
            subtitle: 'Acompanhamentos do paciente.',
            accentColor: AppColors.turquoise,
            onTap: () => _push(
              DailyMonitorRoutes.staffHistory(role: role, patientId: patientId),
            ),
          ),
          PatientModuleSpec(
            icon: Icons.task_outlined,
            title: 'Exercícios e Tarefas',
            subtitle: 'Respostas da Biblioteca Praticar.',
            accentColor: AppColors.moduleCheckIn,
            onTap: gatedTap('resources', () => _push(
              PsychoeducationRoutes.patientExercises(patientId),
            )),
          ),
        ],
      ),
    ];

    final layout = widget.layout;
    if (layout != null) return layout(groups);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (groupIndex, group) in groups.indexed) ...[
          Padding(
            padding: EdgeInsets.only(
              top: groupIndex == 0 ? 0 : AppSpacing.md,
              bottom: AppSpacing.sm,
            ),
            child: _GroupHeader(group: group),
          ),
          ..._buildGroupRows(group),
        ],
      ],
    );
  }

  List<Widget> _buildGroupRows(PatientModuleGroup group) {
    final rows = <Widget>[];
    final modules = group.modules;
    for (var i = 0; i < modules.length; i += 2) {
      final left = modules[i];
      final right = i + 1 < modules.length ? modules[i + 1] : null;
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: MotionReveal(
            delay: staggerDelay(
              i ~/ 2,
              interval: const Duration(milliseconds: 45),
              maxStaggered: 4,
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _buildCard(left)),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: right != null
                        ? _buildCard(right)
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return rows;
  }

  Widget _buildCard(PatientModuleSpec spec) {
    return ModuleGridCard(
      icon: spec.icon,
      title: spec.title,
      subtitle: spec.subtitle,
      accentColor: spec.accentColor,
      onTap: spec.onTap,
      enabled: spec.onTap != null,
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.group});

  final PatientModuleGroup group;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 5,
          height: 36,
          decoration: BoxDecoration(
            color: group.accentColor,
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                group.title,
                style: textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                group.subtitle,
                style: textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
