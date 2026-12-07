import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_page_header.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../patients/providers/patients_providers.dart';
import '../../profile/domain/profile_role.dart';
import '../domain/genogram_relationship_type.dart';
import '../providers/genogram_providers.dart';
import 'genogram_routes.dart';
import '../../../shared/widgets/brand_loading.dart';
import '../../../shared/widgets/visibility_badge.dart';

class GenogramRelationshipDetailPage extends ConsumerStatefulWidget {
  const GenogramRelationshipDetailPage({
    super.key,
    required this.role,
    required this.relationshipId,
    this.patientId,
  });

  final ProfileRole role;
  final String relationshipId;
  final String? patientId;

  @override
  ConsumerState<GenogramRelationshipDetailPage> createState() =>
      _GenogramRelationshipDetailPageState();
}

class _GenogramRelationshipDetailPageState
    extends ConsumerState<GenogramRelationshipDetailPage> {
  bool _navigating = false;

  Future<void> _openEdit() async {
    if (_navigating || !mounted) return;
    setState(() => _navigating = true);
    try {
      final updated = await context.push<bool>(
        widget.role == ProfileRole.patient
            ? GenogramRoutes.patientRelationshipEdit(widget.relationshipId)
            : GenogramRoutes.relationshipEditFor(
                widget.patientId!,
                widget.relationshipId,
              ),
      );
      if (!mounted) return;
      if (updated == true) {
        ref.invalidate(
          genogramRelationshipDetailProvider(widget.relationshipId),
        );
        if (widget.role == ProfileRole.patient) {
          ref.read(myGenogramProvider.notifier).refresh();
        } else {
          ref.invalidate(
            staffGenogramProvider(
              StaffGenogramContext(
                role: widget.role,
                patientId: widget.patientId!,
              ),
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _navigating = false);
    }
  }

  /// Carregando ou erro: o cabeçalho continua, com o voltar.
  Widget _state(Widget body) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppHeader(
            level: AppHeaderLevel.patient,
            role: widget.role,
            title: 'Genograma',
          ),
          Expanded(child: body),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final relAsync =
        ref.watch(genogramRelationshipDetailProvider(widget.relationshipId));

    // Perfil da paciente (autoria = created_by). Lido com watch: se chegar
    // depois da relação, o selo aparece.
    final patientProfileId =
        widget.role == ProfileRole.patient || widget.patientId == null
            ? null
            : ref
                .watch(patientDetailProvider(widget.patientId!))
                .valueOrNull
                ?.profileId;

    final genogramAsync = widget.role == ProfileRole.patient
        ? ref.watch(myGenogramProvider)
        : ref.watch(
            staffGenogramProvider(
              StaffGenogramContext(
                role: widget.role,
                patientId: widget.patientId!,
              ),
            ),
          );

    return AppCanopyScaffold(
      body: relAsync.when(
        loading: () => _state(const BrandLoader()),
        error: (_, __) => _state(
          Center(
            child: FilledButton(
              onPressed: () => ref.invalidate(
                genogramRelationshipDetailProvider(widget.relationshipId),
              ),
              child: const Text('Tentar novamente'),
            ),
          ),
        ),
        data: (relationship) {
          if (relationship == null) {
            return Column(
              children: [
                _relationshipHeader(
                  role: widget.role,
                  typeName: 'Relação',
                  typeIcon: Icons.account_tree_outlined,
                ),
                const Expanded(
                  child: Center(child: Text('Relação não encontrada.')),
                ),
              ],
            );
          }

          return genogramAsync.when(
            loading: () => _state(const BrandLoader()),
            error: (_, __) => _state(
              const Center(child: Text('Erro ao carregar nomes.')),
            ),
            data: (data) {
              final aName = data.personNameById(relationship.personAId);
              final bName = data.personNameById(relationship.personBId);

              return MotionReveal(
                child: CustomScrollView(
                  slivers: [
                    SliverAppHeader(
                      header: _relationshipHeader(
                        role: widget.role,
                        typeName: relationship.relationshipType.label,
                        typeIcon: Icons.account_tree_outlined,
                        isSensitive: relationship.isSensitive,
                        personA: aName,
                        personB: bName,
                        editable: true,
                        onEdit: _navigating ? null : _openEdit,
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.xxxl,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          if (relationship.isSensitive)
                            const Padding(
                              padding: EdgeInsets.only(bottom: AppSpacing.md),
                              child: AppInfoCard(
                                title: 'Conteúdo sensível',
                                body:
                                    'As informações foram ocultadas na visualização principal.',
                                icon: Icons.lock_outline,
                                tone: AppInfoCardTone.error,
                              ),
                            ),
                          if (patientProfileId != null &&
                              relationship.createdBy == patientProfileId)
                            const Padding(
                              padding: EdgeInsets.only(bottom: AppSpacing.md),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: VisibilityBadge(
                                  Visibilidade.escritoPelaPaciente,
                                ),
                              ),
                            ),
                          AppInfoCard(
                            title: 'Pessoas envolvidas',
                            icon: Icons.group_outlined,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _InfoLine(label: 'Pessoa A', value: aName),
                                _InfoLine(label: 'Pessoa B', value: bName),
                              ],
                            ),
                          ),
                          if (relationship.notes != null &&
                              relationship.notes!.trim().isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.xl),
                            AppInfoCard(
                              title: 'Observações',
                              body: relationship.notes!.trim(),
                              icon: Icons.notes_outlined,
                            ),
                          ],
                          const SizedBox(height: AppSpacing.xl),
                          FilledButton.icon(
                            onPressed: _navigating ? null : _openEdit,
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Editar relação'),
                          ),
                        ]),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// ── Cabeçalho ─────────────────────────────────────────────────────────────────

AppHeader _relationshipHeader({
  required ProfileRole role,
  required String typeName,
  required IconData typeIcon,
  bool isSensitive = false,
  String? personA,
  String? personB,
  bool editable = false,
  VoidCallback? onEdit,
}) =>
    AppHeader(
      level: AppHeaderLevel.patient,
      role: role,
      title: 'Genograma',
      subtitle: typeName,
      actions: [
        if (editable)
          AppHeaderAction(
            label: 'Editar',
            icon: Icons.edit_outlined,
            onPressed: onEdit,
          ),
      ],
      content: AppHeaderPerson(
        avatar: AppHeaderIcon(isSensitive ? Icons.lock_outline : typeIcon),
        name: typeName,
        chips: [
          const AppHeaderChip('Relação do genograma'),
          if (personA != null) AppHeaderChip(personA),
          if (personB != null) AppHeaderChip(personB),
          if (isSensitive) const AppHeaderChip('Sensível'),
        ],
      ),
    );

// ── Info line ─────────────────────────────────────────────────────────────────

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
