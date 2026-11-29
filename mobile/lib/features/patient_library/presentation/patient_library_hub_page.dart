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
import '../../profile/domain/profile_role.dart';
import '../../therapy_resources/presentation/therapy_resource_routes.dart';
import 'patient_library_routes.dart';

/// "Biblioteca" do paciente: os recursos que o psicólogo liberou e os filmes
/// e séries indicados, cada um na tela de sempre. É para onde vão o cartão do
/// início e a "Biblioteca terapêutica" da trilha.
class PatientLibraryHubPage extends StatelessWidget {
  const PatientLibraryHubPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppCanopyScaffold(
      body: CustomScrollView(
        slivers: [
          const SliverAppHeader(
            header: AppHeader(
              level: AppHeaderLevel.section,
              role: ProfileRole.patient,
              title: 'Biblioteca',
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
                      icon: Icons.menu_book_outlined,
                      accent: const Color(0xFF1D9E75),
                      title: 'Meus recursos',
                      onTap: () =>
                          context.push(TherapyResourceRoutes.patientList),
                    ),
                    _Entry(
                      icon: Icons.movie_filter_outlined,
                      accent: AppColors.purple,
                      title: 'Filmes e séries',
                      delay: const Duration(milliseconds: 55),
                      onTap: () => context.push(PatientLibraryRoutes.patient),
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
    required this.onTap,
    this.delay = Duration.zero,
  });

  final IconData icon;
  final Color accent;
  final String title;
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
        child: Semantics(
          button: true,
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
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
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
      ),
    );
  }
}
