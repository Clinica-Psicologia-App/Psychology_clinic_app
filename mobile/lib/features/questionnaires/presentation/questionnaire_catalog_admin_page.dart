import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/desktop_admin/desktop_admin_kit.dart';
import '../../../shared/widgets/desktop_admin/desktop_admin_shell.dart';
import 'widgets/desktop_questionnaires_views.dart';
import '../../../shared/widgets/responsive_content.dart';
import '../domain/questionnaire_catalog_admin.dart';
import '../providers/questionnaire_catalog_admin_providers.dart';
import 'questionnaire_routes.dart';
import 'package:terapia_esquema/shared/widgets/clay_card.dart';
import '../../../shared/widgets/brand_loading.dart';

class QuestionnaireCatalogAdminPage extends ConsumerWidget {
  const QuestionnaireCatalogAdminPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(questionnaireCatalogAdminListProvider);

    // A partir de 768 px: tabela na aba Catálogo (a aba Permissões leva à
    // tela de acesso). Abaixo disso, a tela do celular, sem alteração.
    if (isDesktopAdminWidth(context)) {
      return DesktopAdminShell(
        nav: DesktopAdminNav.home,
        title: 'Questionários',
        subtitle: 'Catálogo, edição e permissões',
        actions: [
          DaButton(
            kind: DaButtonKind.primary,
            icon: Icons.add,
            label: 'Novo questionário',
            onPressed: () => context.push(QuestionnaireRoutes.adminCatalogNew),
          ),
          DaButton(
            kind: DaButtonKind.ghost,
            icon: Icons.refresh,
            tooltip: 'Atualizar',
            onPressed: () =>
                ref.invalidate(questionnaireCatalogAdminListProvider),
          ),
        ],
        tabs: DaTabs(
          items: const [
            (Icons.fact_check_outlined, 'Catálogo'),
            (Icons.assignment_ind_outlined, 'Permissões'),
          ],
          selected: 0,
          onChanged: (_) => context.go(QuestionnaireRoutes.adminAccess),
        ),
        body: catalog.when(
          loading: () => const BrandLoader(),
          error: (error, _) => _CatalogError(
            message: _message(error),
            onRetry: () =>
                ref.invalidate(questionnaireCatalogAdminListProvider),
          ),
          data: (items) => DesktopQuestionnaireCatalogView(
            items: items,
            onOpen: (item) => context
                .push(QuestionnaireRoutes.adminCatalogDetail(item.id)),
          ),
        ),
      );
    }

    return AppSectionScaffold(
      title: 'Catálogo de questionários',
      subtitle: 'Instrumentos, versões e governança clínica',
      actions: [
        AppHeaderAction(
          label: 'Atualizar',
          onPressed: () =>
              ref.invalidate(questionnaireCatalogAdminListProvider),
          icon: Icons.refresh,
          inMenu: true,
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(QuestionnaireRoutes.adminCatalogNew),
        icon: const Icon(Icons.add),
        label: const Text('Novo questionário'),
      ),
      body: ResponsiveContent(
        child: catalog.when(
          loading: () => const BrandLoader(),
          error: (error, _) => _CatalogError(
            message: _message(error),
            onRetry: () =>
                ref.invalidate(questionnaireCatalogAdminListProvider),
          ),
          data: (items) => RefreshIndicator(
            onRefresh: () async =>
                ref.refresh(questionnaireCatalogAdminListProvider.future),
            child: items.isEmpty
                ? ListView(children: const [
                    SizedBox(height: 160),
                    Center(child: Text('Nenhum questionário cadastrado.')),
                  ])
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpacing.xl, AppSpacing.lg, AppSpacing.xl, 96),
                    itemCount: items.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (_, index) =>
                        _QuestionnaireCard(item: items[index]),
                  ),
          ),
        ),
      ),
    );
  }
}

class _QuestionnaireCard extends StatelessWidget {
  const _QuestionnaireCard({required this.item});
  final QuestionnaireCatalogAdminItem item;

  @override
  Widget build(BuildContext context) {
    final color = switch (item.clinicalStatus) {
      'approved' => AppColors.success,
      'suspended' => AppColors.warning,
      _ => AppColors.blue,
    };
    final status = switch (item.clinicalStatus) {
      'approved' => 'Publicado',
      'suspended' => 'Arquivado',
      'validation' => 'Em validação',
      _ => 'Rascunho',
    };
    return ClayCard(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: color.withValues(alpha: 0.16)),
      ),
      child: InkWell(
        onTap: () =>
            context.push(QuestionnaireRoutes.adminCatalogDetail(item.id)),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [color, color.withValues(alpha: 0.72)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.26),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child:
                    const Icon(Icons.assignment_outlined, color: Colors.white),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name,
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: Theme.of(context).colorScheme.onSurface,
                                  fontWeight: FontWeight.w700,
                                )),
                    const SizedBox(height: AppSpacing.xxs),
                    Text('${item.code} • versão ${item.version ?? '-'}',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      _Tag(label: status, color: color),
                      _Tag(label: '${item.questionCount} perguntas'),
                      _Tag(label: '${item.responseCount} respostas'),
                    ]),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, this.color});
  final String label;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final effectiveColor =
        color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: effectiveColor.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(label,
          style: Theme.of(context)
              .textTheme
              .labelSmall
              ?.copyWith(color: effectiveColor, fontWeight: FontWeight.w700)),
    );
  }
}

class _CatalogError extends StatelessWidget {
  const _CatalogError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_outlined, size: 44),
            const SizedBox(height: AppSpacing.md),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
                onPressed: onRetry, child: const Text('Tentar novamente')),
          ]),
        ),
      );
}

String _message(Object error) {
  final text = error.toString();
  return text.replaceFirst(RegExp(r'^AppException\([^)]*\):\s*'), '');
}
