import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_page_header.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/clinical_module_card.dart';
import '../../../shared/widgets/desktop_admin/desktop_admin_home.dart';
import '../../../shared/widgets/desktop_admin/desktop_admin_kit.dart';
import '../../../shared/widgets/responsive_content.dart';
import '../../auth/providers/auth_providers.dart';
import '../../clinics/presentation/clinic_routes.dart';
import '../../clinics/providers/clinics_providers.dart';
import '../../profile/domain/profile_role.dart';
import '../../profile/domain/user_profile.dart';
import '../../profile/presentation/widgets/user_avatar.dart';
import '../../user_management/providers/user_management_providers.dart';
import '../../patient_library/presentation/admin_library_routes.dart';
import '../../psychoeducation/presentation/psychoeducation_routes.dart';
import '../../clinic_entitlements/presentation/admin_plans_page.dart';
import '../../profile/presentation/profile_routes.dart';
import '../../questionnaires/presentation/questionnaire_routes.dart';
import '../../user_management/presentation/user_management_routes.dart';

class PlatformAdminHomePage extends ConsumerWidget {
  const PlatformAdminHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(authControllerProvider).valueOrNull;
    final clinicsCount = ref.watch(clinicsProvider).valueOrNull?.length;
    final usersList = ref.watch(clinicUsersProvider).valueOrNull;
    final usersCount = usersList?.length;
    final patientsCount = usersList
        ?.where((u) => u.role == ProfileRole.psychologist)
        .fold<int>(0, (sum, u) => sum + u.assignedPatientsCount);

    // A partir de 768 px: painel de trabalho em linguagem de desktop (mesmos
    // textos e destinos). Abaixo disso, a tela do celular, sem alteração.
    if (isDesktopAdminWidth(context)) {
      final h = DateTime.now().hour;
      return DesktopAdminHome(
        name: profile?.fullName ?? 'Administrador',
        greeting: h < 12 ? 'BOM DIA' : (h < 18 ? 'BOA TARDE' : 'BOA NOITE'),
        clinicsCount: clinicsCount,
        usersCount: usersCount,
        patientsCount: patientsCount,
        attendance: [
          DesktopAdminShortcut(
            icon: Icons.people_outline,
            color: const Color(0xFF00A39B),
            title: 'Pacientes',
            subtitle: 'Visualizar, inativar e reativar pacientes.',
            onTap: () => context.push('/platform/patient-overview'),
          ),
          DesktopAdminShortcut(
            icon: Icons.groups_outlined,
            color: AppColors.blue,
            title: 'Usuários',
            subtitle: 'Psicólogos e administradores, separados por abas.',
            onTap: () => context.push(UserManagementRoutes.platformList),
          ),
        ],
        structure: [
          DesktopAdminShortcut(
            icon: Icons.apartment_outlined,
            color: AppColors.blue,
            title: 'Clínicas',
            subtitle: 'Ver clínicas, individuais, status e volumes.',
            onTap: () => context.push(ClinicRoutes.platformList),
          ),
          DesktopAdminShortcut(
            icon: Icons.library_books_outlined,
            color: AppColors.purple,
            title: 'Catálogo de questionários',
            subtitle: 'Criar, revisar, publicar e arquivar.',
            onTap: () => context.push(QuestionnaireRoutes.adminCatalog),
          ),
          DesktopAdminShortcut(
            icon: Icons.fact_check_outlined,
            color: AppColors.cyan,
            title: 'Acesso a questionários',
            subtitle: 'Liberar instrumentos por psicólogo.',
            onTap: () => context.push(QuestionnaireRoutes.adminAccess),
          ),
          DesktopAdminShortcut(
            icon: Icons.movie_filter_outlined,
            color: AppColors.turquoise,
            title: 'Catálogo da Biblioteca',
            subtitle: 'Curar filmes e séries e liberar aos psicólogos.',
            onTap: () => context.push(AdminLibraryRoutes.catalog),
          ),
          DesktopAdminShortcut(
            icon: Icons.auto_stories_outlined,
            color: AppColors.purple,
            title: 'Psicoeducação',
            subtitle: 'Curar os módulos da Biblioteca e liberar.',
            onTap: () => context.push(PsychoeducationRoutes.adminCatalog),
          ),
          DesktopAdminShortcut(
            icon: Icons.tune_outlined,
            color: AppColors.blue,
            title: 'Planos e permissões',
            subtitle: 'Liberar módulos por clínica, fora do plano.',
            onTap: () => context.push(AdminPlansPage.route),
          ),
        ],
      );
    }

    return AppCanopyScaffold(
      body: AppHeaderScroll(
        header: _adminHeader(
          profile: profile,
          clinicsCount: clinicsCount,
          usersCount: usersCount,
          patientsCount: patientsCount,
          onProfileTap: () => context.push(ProfileRoutes.me),
        ),
        body: ListView(
        padding: EdgeInsets.zero,
        children: [
          ResponsiveContent(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                0,
                AppSpacing.lg,
                0,
                AppSpacing.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AppSectionHeader(
                    title: 'Atendimento',
                    subtitle:
                        'Fluxos ligados diretamente ao cuidado dos pacientes.',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  ResponsiveGrid(
                    mediumColumns: 2,
                    expandedColumns: 2,
                    children: [
                      MotionReveal(
                        delay: staggerDelay(0),
                        child: ClinicalModuleCard(
                          icon: Icons.people_outline,
                          title: 'Pacientes',
                          subtitle:
                              'Visualizar, inativar e reativar pacientes.',
                          accentColor: AppColors.turquoise,
                          // Admin não lê pacientes individuais (migration
                          // 20260720120011): a RLS devolve zero linhas por
                          // decisão de privacidade clínica. A tela dele é a
                          // visão agregada por psicólogo.
                          onTap: () =>
                              context.push('/platform/patient-overview'),
                        ),
                      ),
                      MotionReveal(
                        delay: staggerDelay(1),
                        child: ClinicalModuleCard(
                          icon: Icons.groups_outlined,
                          title: 'Usuários',
                          subtitle:
                              'Psicólogos e administradores, separados por abas.',
                          accentColor: AppColors.blue,
                          onTap: () =>
                              context.push(UserManagementRoutes.platformList),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  const AppSectionHeader(
                    title: 'Estrutura da plataforma',
                    subtitle:
                        'Configurações globais, acessos administrativos e instrumentos.',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  ResponsiveGrid(
                    mediumColumns: 2,
                    expandedColumns: 3,
                    children: [
                      MotionReveal(
                        delay: staggerDelay(2),
                        child: ClinicalModuleCard(
                          icon: Icons.apartment_outlined,
                          title: 'Clínicas',
                          subtitle:
                              'Ver clínicas, individuais, status e volumes.',
                          accentColor: AppColors.blue,
                          onTap: () => context.push(ClinicRoutes.platformList),
                        ),
                      ),
                      MotionReveal(
                        delay: staggerDelay(4),
                        child: ClinicalModuleCard(
                          icon: Icons.library_books_outlined,
                          title: 'Catálogo de questionários',
                          subtitle: 'Criar, revisar, publicar e arquivar.',
                          accentColor: AppColors.purple,
                          onTap: () =>
                              context.push(QuestionnaireRoutes.adminCatalog),
                        ),
                      ),
                      MotionReveal(
                        delay: staggerDelay(5),
                        child: ClinicalModuleCard(
                          icon: Icons.fact_check_outlined,
                          title: 'Acesso a questionários',
                          subtitle: 'Liberar instrumentos por psicólogo.',
                          accentColor: AppColors.cyan,
                          onTap: () =>
                              context.push(QuestionnaireRoutes.adminAccess),
                        ),
                      ),
                      MotionReveal(
                        delay: staggerDelay(6),
                        child: ClinicalModuleCard(
                          icon: Icons.movie_filter_outlined,
                          title: 'Catálogo da Biblioteca',
                          subtitle:
                              'Curar filmes e séries e liberar aos psicólogos.',
                          accentColor: AppColors.turquoise,
                          onTap: () => context.push(AdminLibraryRoutes.catalog),
                        ),
                      ),
                      MotionReveal(
                        delay: staggerDelay(7),
                        child: ClinicalModuleCard(
                          icon: Icons.auto_stories_outlined,
                          title: 'Psicoeducação',
                          subtitle: 'Curar os módulos da Biblioteca e liberar.',
                          accentColor: AppColors.purple,
                          onTap: () =>
                              context.push(PsychoeducationRoutes.adminCatalog),
                        ),
                      ),
                      MotionReveal(
                        delay: staggerDelay(8),
                        child: ClinicalModuleCard(
                          icon: Icons.tune_outlined,
                          title: 'Planos e permissões',
                          subtitle:
                              'Liberar módulos por clínica, fora do plano.',
                          accentColor: AppColors.blue,
                          onTap: () => context.push(AdminPlansPage.route),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}


AppHeader _adminHeader({
  required UserProfile? profile,
  required int? clinicsCount,
  required int? usersCount,
  required int? patientsCount,
  required VoidCallback onProfileTap,
}) {
  String n(int? value) => value?.toString() ?? '\u2014';
  return AppHeader(
    level: AppHeaderLevel.home,
    role: ProfileRole.platformAdmin,
    pillLabel: 'Plataforma',
    content: profile == null
        ? null
        : AppHeaderGreeting(
            avatar: UserAvatar(
              profile: profile,
              size: AppHeaderGreeting.avatarSize,
            ),
            name: profile.fullName.trim().split(RegExp(r'\s+')).first,
            summary: 'Administrador da plataforma\n'
                '${n(clinicsCount)} cl\u00ednicas \u00b7 '
                '${n(usersCount)} usu\u00e1rios \u00b7 '
                '${n(patientsCount)} pacientes',
            onAvatarTap: onProfileTap,
          ),
  );
}
