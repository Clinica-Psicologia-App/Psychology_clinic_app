import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/clay_card.dart';
import '../../../shared/widgets/responsive_content.dart';
import '../../patients/presentation/patient_routes.dart';
import '../../profile/domain/profile_role.dart';
import '../../questionnaires/presentation/questionnaire_routes.dart';

/// "Biblioteca" da psicóloga: o acesso aos questionários, aos recursos
/// terapêuticos e aos resultados, que saíram do início. Cada entrada abre a
/// tela de sempre.
class PsychologistLibraryPage extends StatelessWidget {
  const PsychologistLibraryPage({super.key});

  static const location = '/psychologist/library';

  static const _role = ProfileRole.psychologist;

  // Destinos das três entradas, os mesmos da seção "Biblioteca" do início.
  static void openQuestionnaires(BuildContext context) =>
      context.push(QuestionnaireRoutes.psychologistCatalog);

  /// Como antes: escolhe o paciente e abre os recursos.
  static void openResources(BuildContext context) => context.push(
        PatientRoutes.list(_role),
        extra: PatientSelectionIntent.therapyResources,
      );

  /// O mesmo destino do antigo atalho "Resultados".
  static void openResults(BuildContext context) => context.push(
        PatientRoutes.list(_role),
        extra: PatientSelectionIntent.results,
      );

  @override
  Widget build(BuildContext context) {
    return AppCanopyScaffold(
      body: CustomScrollView(
        slivers: [
          const SliverAppHeader(
            header: AppHeader(
              level: AppHeaderLevel.section,
              role: _role,
              title: 'Biblioteca',
              content: AppHeaderSummary(text: 'Questionários e recursos'),
            ),
          ),
          SliverToBoxAdapter(
            child: ResponsiveContent(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Entry(
                      icon: Icons.assignment_outlined,
                      accent: AppColors.purple,
                      title: 'Questionários',
                      subtitle: 'Instrumentos e liberação',
                      onTap: () => openQuestionnaires(context),
                    ),
                    _Entry(
                      icon: Icons.library_books_outlined,
                      accent: AppColors.turquoise,
                      title: 'Recursos terapêuticos',
                      subtitle: 'Materiais e exercícios',
                      delay: const Duration(milliseconds: 55),
                      onTap: () => openResources(context),
                    ),
                    _Entry(
                      icon: Icons.insights_outlined,
                      accent: AppColors.blue,
                      title: 'Resultados dos questionários',
                      subtitle: 'Respostas e revisão',
                      delay: const Duration(milliseconds: 110),
                      onTap: () => openResults(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.delay = Duration.zero,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MotionReveal(
      delay: delay,
      child: ClayCard(
        margin: const EdgeInsets.only(bottom: AppSpacing.md),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.xlAll),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: Colors.white, size: 24),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
