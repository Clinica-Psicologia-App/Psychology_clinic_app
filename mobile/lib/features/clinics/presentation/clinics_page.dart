import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/error_mapper.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_animations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_page_header.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/desktop_admin/desktop_admin_kit.dart';
import '../../../shared/widgets/desktop_admin/desktop_admin_shell.dart';
import '../../../shared/widgets/responsive_content.dart';
import '../domain/clinic_summary.dart';
import '../providers/clinics_providers.dart';
import 'widgets/desktop_clinics_view.dart';
import 'package:terapia_esquema/shared/widgets/clay_card.dart';
import '../../../shared/widgets/brand_loading.dart';

class ClinicsPage extends ConsumerWidget {
  const ClinicsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(clinicsProvider);

    final clinics = state.valueOrNull ?? const <ClinicSummary>[];
    final loaded = state.hasValue;
    final personal = clinics.where((c) => c.isPersonal).length;
    final institutional = clinics.length - personal;

    // A partir de 768 px: tabela em painel com a casca de desktop. Abaixo
    // disso, a tela do celular, sem alteração.
    if (isDesktopAdminWidth(context)) {
      return DesktopAdminShell(
        nav: DesktopAdminNav.clinics,
        title: 'Clínicas',
        subtitle: 'Clínicas e profissionais individuais',
        actions: [
          DaButton(
            kind: DaButtonKind.primary,
            icon: Icons.add_business_outlined,
            label: 'Nova clínica',
            onPressed: () => _showCreateClinicSheet(context, ref),
          ),
          DaButton(
            kind: DaButtonKind.ghost,
            icon: Icons.refresh,
            tooltip: 'Atualizar',
            onPressed: () => ref.read(clinicsProvider.notifier).refresh(),
          ),
        ],
        body: state.when(
          loading: () => const Center(child: BrandLoader()),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                e is AppException
                    ? userMessageFor(e)
                    : 'Erro ao carregar clínicas.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          data: (clinics) => DesktopClinicsView(
            clinics: clinics,
            onToggleActive: (clinic) => _toggleActive(context, ref, clinic),
            onDelete: (clinic) => _deleteClinic(context, ref, clinic),
          ),
        ),
      );
    }

    return AppSectionScaffold(
      title: 'Clínicas',
      subtitle: 'Clínicas e profissionais individuais',
      stats: [
        AppSectionStat(
          value: loaded ? '${clinics.length}' : '—',
          label: 'Cadastros',
        ),
        AppSectionStat(
          value: loaded ? '$institutional' : '—',
          label: 'Clínicas',
          accent: const Color(0xFF00D4C9),
        ),
        AppSectionStat(
          value: loaded ? '$personal' : '—',
          label: 'Individuais',
        ),
      ],
      primaryActionLabel: 'Nova clínica',
      primaryActionIcon: Icons.add_business_outlined,
      onPrimaryAction: () => _showCreateClinicSheet(context, ref),
      actions: [
        AppHeaderAction(
          label: 'Atualizar',
          onPressed: () => ref.read(clinicsProvider.notifier).refresh(),
          icon: Icons.refresh,
          inMenu: true,
        ),
      ],
      body: state.when(
        loading: () => const Center(child: BrandLoader()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text(
              e is AppException
                  ? userMessageFor(e)
                  : 'Erro ao carregar clínicas.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (clinics) => _ClinicsList(
          clinics: clinics,
          onToggleActive: (clinic) => _toggleActive(context, ref, clinic),
          onDelete: (clinic) => _deleteClinic(context, ref, clinic),
        ),
      ),
    );
  }

  /// Executa a gravação e diz se a conta ainda é a mesma. Se ela já saiu, nada
  /// é gravado (iria na sessão de quem entrou). Se saiu no meio, o notificador
  /// já foi descartado: nem o resultado nem o erro interessam.
  Future<bool> _write(
    BuildContext context,
    Future<void> Function() write,
  ) async {
    final container = ProviderScope.containerOf(context, listen: false);
    if (isAccountOver(container)) return false;
    try {
      await write();
    } catch (_) {
      if (!isAccountOver(container)) rethrow;
    }
    return !isAccountOver(container);
  }

  Future<void> _showCreateClinicSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final result = isDesktopAdminWidth(context)
        ? await showDesktopSlideOver<_CreateClinicResult>(
            context,
            title: 'Nova clínica',
            child: const _CreateClinicSheet(embedded: true),
          )
        : await showModalBottomSheet<_CreateClinicResult>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            backgroundColor: Colors.transparent,
            barrierColor: AppColors.navy.withValues(alpha: 0.36),
            builder: (_) => UncontrolledProviderScope(
              container: ProviderScope.containerOf(context),
              child: const _CreateClinicSheet(),
            ),
          );

    if (result == null || !context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Criando clínica...')),
    );

    final current = await _write(
      context,
      () => ref.read(clinicsProvider.notifier).createClinic(
            name: result.name,
            clinicType: result.clinicType,
            document: result.document,
            email: result.email,
            phone: result.phone,
          ),
    );

    if (!current || !context.mounted) return;
    final error = ref.read(clinicsProvider).error;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error == null
              ? 'Clínica criada com sucesso.'
              : userMessageFor(mapToAppException(error)),
        ),
      ),
    );
  }

  Future<void> _toggleActive(
    BuildContext context,
    WidgetRef ref,
    ClinicSummary clinic,
  ) async {
    final nextActive = !clinic.isActive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title:
            Text('${nextActive ? 'Ativar' : 'Inativar'} ${clinic.typeLabel}'),
        content: Text(
          'Deseja ${nextActive ? 'ativar' : 'inativar'} ${clinic.name}? '
          'Isso impacta a operação dos usuários vinculados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(nextActive ? 'Ativar' : 'Inativar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    final current = await _write(
      context,
      () => ref.read(clinicsProvider.notifier).setActive(
            clinicId: clinic.id,
            isActive: nextActive,
          ),
    );

    if (!current || !context.mounted) return;
    final error = ref.read(clinicsProvider).error;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error == null
              ? '${clinic.typeLabel} ${nextActive ? 'ativada' : 'inativada'} com sucesso.'
              : userMessageFor(mapToAppException(error)),
        ),
      ),
    );
  }

  Future<void> _deleteClinic(
    BuildContext context,
    WidgetRef ref,
    ClinicSummary clinic,
  ) async {
    if (clinic.userCount > 0 || clinic.patientCount > 0) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Não é possível excluir'),
          content: Text(
            'A ${clinic.typeLabel.toLowerCase()} ${clinic.name} possui '
            '${clinic.userCount} usuário(s) e ${clinic.patientCount} '
            'paciente(s) vinculados. Para produção, o caminho seguro é '
            'inativar a clínica ou remover os vínculos antes da exclusão.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Entendi'),
            ),
          ],
        ),
      );
      return;
    }

    final confirmationName = await showDialog<String>(
      context: context,
      builder: (context) => _DeleteClinicDialog(clinic: clinic),
    );

    if (confirmationName == null || !context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Excluindo clínica...')),
    );

    final current = await _write(
      context,
      () => ref.read(clinicsProvider.notifier).deleteClinic(
            clinicId: clinic.id,
            confirmationName: confirmationName,
          ),
    );

    if (!current || !context.mounted) return;
    final error = ref.read(clinicsProvider).error;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error == null
              ? '${clinic.typeLabel} excluída com sucesso.'
              : userMessageFor(mapToAppException(error)),
        ),
      ),
    );
  }
}

class _ClinicsList extends StatelessWidget {
  const _ClinicsList({
    required this.clinics,
    required this.onToggleActive,
    required this.onDelete,
  });

  final List<ClinicSummary> clinics;
  final ValueChanged<ClinicSummary> onToggleActive;
  final ValueChanged<ClinicSummary> onDelete;

  @override
  Widget build(BuildContext context) {
    return ResponsiveContent(
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        children: [
          const AppSectionHeader(
            title: 'Cadastros institucionais',
            subtitle:
                'Use esta lista para ativar, inativar ou excluir cadastros sem vínculos clínicos.',
          ),
          const SizedBox(height: AppSpacing.sm),
          if (clinics.isEmpty)
            const _EmptyClinicsCard()
          else
            MotionStaggered(
              children: [
                for (final clinic in clinics)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: _ClinicCard(
                      clinic: clinic,
                      onToggleActive: () => onToggleActive(clinic),
                      onDelete: () => onDelete(clinic),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ClinicCard extends StatelessWidget {
  const _ClinicCard({
    required this.clinic,
    required this.onToggleActive,
    required this.onDelete,
  });

  final ClinicSummary clinic;
  final VoidCallback onToggleActive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = clinic.isPersonal ? AppColors.purple : AppColors.blue;
    final statusColor =
        clinic.isActive ? AppColors.success : AppColors.disabled;

    return MotionSurface(
      borderRadius: AppRadius.lgAll,
      child: ClayCard(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: AppRadius.mdAll,
                ),
                child: Icon(
                  clinic.isPersonal
                      ? Icons.person_pin_circle_outlined
                      : Icons.apartment_outlined,
                  color: accent,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      clinic.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            clinic.typeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                          ),
                          child: Text(
                            '·',
                            style: TextStyle(color: theme.colorScheme.outline),
                          ),
                        ),
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            clinic.isActive ? 'Ativa' : 'Inativa',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: statusColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${clinic.userCount} usuário${clinic.userCount == 1 ? '' : 's'} · '
                      '${clinic.patientCount} paciente${clinic.patientCount == 1 ? '' : 's'}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: clinic.isActive,
                onChanged: (_) => onToggleActive(),
              ),
              PopupMenuButton<_ClinicAction>(
                tooltip: 'Ações',
                onSelected: (action) {
                  switch (action) {
                    case _ClinicAction.delete:
                      onDelete();
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: _ClinicAction.delete,
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline, color: AppColors.error),
                        SizedBox(width: AppSpacing.sm),
                        Text('Excluir cadastro'),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeleteClinicDialog extends StatefulWidget {
  const _DeleteClinicDialog({required this.clinic});

  final ClinicSummary clinic;

  @override
  State<_DeleteClinicDialog> createState() => _DeleteClinicDialogState();
}

class _DeleteClinicDialogState extends State<_DeleteClinicDialog> {
  final _controller = TextEditingController();

  bool get _matchesClinicName => _controller.text.trim() == widget.clinic.name;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Excluir cadastro da clínica'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Essa ação remove definitivamente o cadastro "${widget.clinic.name}".',
          ),
          const SizedBox(height: AppSpacing.sm),
          const Text(
            'Só é permitido excluir clínicas sem usuários, pacientes ou dados clínicos vinculados.',
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Digite exatamente o nome da clínica para confirmar:',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            controller: _controller,
            decoration: InputDecoration(
              hintText: widget.clinic.name,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.error),
          onPressed: _matchesClinicName
              ? () => Navigator.of(context).pop(_controller.text.trim())
              : null,
          icon: const Icon(Icons.delete_outline),
          label: const Text('Excluir'),
        ),
      ],
    );
  }
}

enum _ClinicAction { delete }

class _CreateClinicResult {
  const _CreateClinicResult({
    required this.name,
    required this.clinicType,
    this.document,
    this.email,
    this.phone,
  });

  final String name;
  final String clinicType;
  final String? document;
  final String? email;
  final String? phone;
}

class _CreateClinicSheet extends StatefulWidget {
  const _CreateClinicSheet({this.embedded = false});

  /// true = dentro do painel lateral do desktop (sem alça, título nem moldura).
  final bool embedded;

  @override
  State<_CreateClinicSheet> createState() => _CreateClinicSheetState();
}

class _CreateClinicSheetState extends State<_CreateClinicSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _documentController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _documentController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _fields(context, embedded: true),
          ),
        ),
      );
    }
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final availableHeight =
        MediaQuery.sizeOf(context).height - MediaQuery.paddingOf(context).top;

    return AnimatedPadding(
      duration: AppAnimations.fast,
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: availableHeight * 0.92),
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            elevation: 18,
            shadowColor: AppColors.navy.withValues(alpha: 0.18),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.xxl),
            ),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _fields(context, embedded: false),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _fields(BuildContext context, {required bool embedded}) {
    return [
      if (!embedded) ...[
                      Center(
                        child: Container(
                          width: 32,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Nova clínica',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: AppSpacing.xs),
      ],
                      Text(
                        'Cadastre uma clínica ou consultório com equipe. '
                        'Para psicólogos autônomos, use "Novo usuário" e selecione "Profissional individual".',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      TextFormField(
                        controller: _nameController,
                        decoration: const InputDecoration(labelText: 'Nome *'),
                        textInputAction: TextInputAction.next,
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                                ? 'Informe o nome.'
                                : null,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextFormField(
                        controller: _documentController,
                        decoration: const InputDecoration(
                          labelText: 'CNPJ / CPF (opcional)',
                        ),
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextFormField(
                        controller: _emailController,
                        decoration: const InputDecoration(
                          labelText: 'E-mail de contato (opcional)',
                        ),
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextFormField(
                        controller: _phoneController,
                        decoration: const InputDecoration(
                          labelText: 'Telefone (opcional)',
                        ),
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: _submit,
                          icon: const Icon(Icons.check),
                          label: const Text('Criar clínica'),
                        ),
                      ),
    ];
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      _CreateClinicResult(
        name: _nameController.text.trim(),
        clinicType: 'clinic',
        document: _documentController.text.trim().isEmpty
            ? null
            : _documentController.text.trim(),
        email: _emailController.text.trim().isEmpty
            ? null
            : _emailController.text.trim(),
        phone: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
      ),
    );
  }
}

class _EmptyClinicsCard extends StatelessWidget {
  const _EmptyClinicsCard();

  @override
  Widget build(BuildContext context) {
    return const ClayCard(
      child: Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: Center(child: Text('Nenhuma clínica encontrada.')),
      ),
    );
  }
}
