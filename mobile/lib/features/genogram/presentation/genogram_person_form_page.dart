import 'package:flutter/material.dart';
import '../../../shared/widgets/visibility_badge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/errors/error_mapper.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_page_header.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/status_chip.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';
import '../../profile/domain/profile_role.dart';
import '../data/genogram_repository.dart';
import '../domain/genogram_gender.dart';
import '../domain/genogram_person.dart';
import '../domain/genogram_person_input.dart';
import '../providers/genogram_providers.dart';
import '../../../shared/widgets/brand_loading.dart';
import '../../../shared/widgets/relationship_role_picker.dart';
import '../../life_story/domain/life_story_enums.dart';

class GenogramPersonFormPage extends ConsumerStatefulWidget {
  const GenogramPersonFormPage({
    super.key,
    required this.role,
    this.patientId,
    this.personId,
  });

  final ProfileRole role;
  final String? patientId;
  final String? personId;

  bool get isEdit => personId != null;

  @override
  ConsumerState<GenogramPersonFormPage> createState() =>
      _GenogramPersonFormPageState();
}

class _GenogramPersonFormPageState
    extends ConsumerState<GenogramPersonFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  RelationshipRole? _relationshipRole;
  final _birthYearController = TextEditingController();
  final _deathYearController = TextEditingController();
  final _notesController = TextEditingController();

  GenogramGender? _gender;
  String? _illnessType;
  String? _pregnancyLossType;
  bool _isDeceased = false;
  bool _isSensitive = false;
  bool _saving = false;
  bool _loaded = false;
  bool _lockedByTeam = false;
  // Pessoa do próprio paciente ('Paciente'/'self'): o vínculo não muda.
  String? _selfRelationship;
  bool _notesEditable = true;
  String? _notesNotice;
  String _notesInitial = '';

  @override
  void dispose() {
    _fullNameController.dispose();
    _birthYearController.dispose();
    _deathYearController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _populate(GenogramPerson person) {
    if (_loaded) return;
    _loaded = true;
    final input = GenogramPersonInput.fromPerson(person);
    _fullNameController.text = input.fullName;
    _relationshipRole = relationshipRoleFromKey(input.relationshipToPatient);
    _birthYearController.text =
        input.birthYear != null ? '${input.birthYear}' : '';
    _deathYearController.text =
        input.deathYear != null ? '${input.deathYear}' : '';
    _notesController.text = input.notes ?? '';
    _gender = input.gender;
    _illnessType = input.illnessType;
    _pregnancyLossType = input.pregnancyLossType;
    _isDeceased = input.isDeceased;
    _isSensitive = input.isSensitive;
    _notesInitial = input.notes ?? '';
    final rel = person.relationshipToPatient;
    _selfRelationship = (rel == 'Paciente' || rel == 'self') ? rel : null;
    _notesEditable = person.notesLoaded && !person.notesLocked;
    _notesNotice = !person.notesLoaded
        ? 'Observações indisponíveis no momento. Tente de novo mais tarde.'
        : person.notesLocked
            ? 'Esta pessoa já tem uma observação da equipe. Você não pode alterá-la.'
            : null;
    _lockedByTeam = widget.role == ProfileRole.patient &&
        !GenogramRepository.patientMayEdit(
          createdBy: person.createdBy,
          currentUserId: ref.read(genogramRepositoryProvider).currentUserId,
          relationshipToPatient: person.relationshipToPatient,
        );
  }

  int? _parseYear(String text) {
    final t = text.trim();
    if (t.isEmpty) return null;
    return int.tryParse(t);
  }

  GenogramPersonInput _buildInput() {
    return GenogramPersonInput(
      fullName: _fullNameController.text,
      relationshipToPatient: _selfRelationship ?? _relationshipRole?.key,
      gender: _gender,
      birthYear: _parseYear(_birthYearController.text),
      deathYear: _parseYear(_deathYearController.text),
      isDeceased: _isDeceased,
      illnessType: _illnessType,
      pregnancyLossType: _pregnancyLossType,
      notes: _notesController.text,
      // Só envia observações lidas com sucesso e alteradas (nunca grava vazio por cima).
      writeNotes: widget.isEdit
          ? _notesEditable &&
              !_lockedByTeam &&
              _notesController.text.trim() != _notesInitial.trim()
          : _notesController.text.trim().isNotEmpty,
      isSensitive: _isSensitive,
    );
  }

  Future<void> _save() async {
    if (_lockedByTeam) return;
    if (!_formKey.currentState!.validate()) return;

    final input = _buildInput();
    final localError = input.validate();
    if (localError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(localError)),
      );
      return;
    }

    setState(() => _saving = true);

    try {
      final repo = ref.read(genogramRepositoryProvider);

      if (widget.isEdit) {
        await repo.updatePerson(id: widget.personId!, input: input);
      } else {
        final ctx = await repo.resolvePatientContext(
          patientId: widget.patientId,
        );
        await repo.createPerson(
          clinicId: ctx.clinicId,
          patientId: ctx.patientId,
          input: input,
        );
      }

      if (!mounted) return;
      context.pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is AppException
                  ? userMessageFor(e)
                  : 'Não foi possível salvar.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEdit) {
      final personAsync =
          ref.watch(genogramPersonDetailProvider(widget.personId!));
      return personAsync.when(
        loading: () => const AppScaffold(
          title: 'Carregando...',
          accent: AppColors.blue,
          body: BrandLoader(),
        ),
        error: (_, __) => AppScaffold(
          title: 'Erro',
          accent: AppColors.blue,
          body: Center(
            child: FilledButton(
              onPressed: () => ref.invalidate(
                genogramPersonDetailProvider(widget.personId!),
              ),
              child: const Text('Tentar novamente'),
            ),
          ),
        ),
        data: (person) {
          if (person == null) {
            return const AppScaffold(
              title: 'Pessoa',
              accent: AppColors.blue,
              body: Center(child: Text('Pessoa não encontrada.')),
            );
          }
          _populate(person);
          return _buildForm();
        },
      );
    }

    return _buildForm();
  }

  Widget _buildForm() {
    final pageTitle =
        widget.isEdit ? 'Editar pessoa' : 'Nova pessoa';

    final formBody = MotionReveal(
      child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.xxl,
          ),
          children: [
              AppPageHeader(
                icon: Icons.person_outline,
                titleInHeader: true,
                title: widget.isEdit ? 'Editar pessoa' : 'Nova pessoa',
                subtitle:
                    'Registre membros e figuras significativas para compor o mapa familiar.',
                metadata: [
                  StatusChip(
                    label: _isSensitive ? 'Sensível' : 'Visível',
                    tone: _isSensitive
                        ? AppStatusTone.warning
                        : AppStatusTone.info,
                    icon: _isSensitive
                        ? Icons.lock_outline
                        : Icons.visibility_outlined,
                  ),
                  if (_isDeceased)
                    const StatusChip(
                      label: 'Falecido',
                      tone: AppStatusTone.neutral,
                      icon: Icons.history_outlined,
                    ),
                ],
              ),
              if (_lockedByTeam) ...[
                const SizedBox(height: AppSpacing.md),
                const _TeamRowNotice(
                  text:
                      'Esta pessoa foi cadastrada pela equipe. Você pode ver, mas só a equipe pode alterar.',
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              const AppSectionHeader(
                title: 'Identificação',
                subtitle:
                    'Informe nome, vínculo com o paciente e dados básicos da pessoa.',
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _fullNameController,
                decoration: const InputDecoration(
                  labelText: 'Nome completo *',
                ),
                textCapitalization: TextCapitalization.words,
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Informe o nome.' : null,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Relação com o paciente',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 8),
              if (_selfRelationship != null)
                Text(
                  'Esta pessoa é você; o parentesco não muda.',
                  key: const Key('genogram_self_relationship_notice'),
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                RelationshipRolePicker(
                  selected: _relationshipRole,
                  onChanged: (r) => setState(() => _relationshipRole = r),
                ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<GenogramGender?>(
                initialValue: _gender,
                decoration: const InputDecoration(labelText: 'Gênero'),
                items: [
                  const DropdownMenuItem<GenogramGender?>(
                    value: null,
                    child: Text('Não informado'),
                  ),
                  ...GenogramGender.values.map(
                    (g) => DropdownMenuItem(
                      value: g,
                      child: Text(g.label),
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => _gender = v),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String?>(
                initialValue: _pregnancyLossType,
                decoration: const InputDecoration(
                  labelText: 'Perda gestacional',
                  helperText:
                      'Substitui o símbolo padrão por um triângulo no genograma.',
                ),
                items: const [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Nenhuma'),
                  ),
                  DropdownMenuItem(
                    value: 'miscarriage',
                    child: Text('Aborto espontâneo'),
                  ),
                  DropdownMenuItem(
                    value: 'stillbirth',
                    child: Text('Natimorto'),
                  ),
                  DropdownMenuItem(
                    value: 'abortion',
                    child: Text('Interrupção voluntária'),
                  ),
                ],
                onChanged: (v) => setState(() => _pregnancyLossType = v),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String?>(
                initialValue: _illnessType,
                decoration: const InputDecoration(
                  labelText: 'Adoecimento / condição de saúde',
                  helperText:
                      'Preenche a metade inferior do símbolo com uma cor de destaque.',
                ),
                items: const [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Sem condição registrada'),
                  ),
                  DropdownMenuItem(
                    value: 'physical',
                    child: Text('Doença física'),
                  ),
                  DropdownMenuItem(
                    value: 'mental',
                    child: Text('Transtorno mental'),
                  ),
                  DropdownMenuItem(
                    value: 'both',
                    child: Text('Física e mental'),
                  ),
                ],
                onChanged: (v) => setState(() => _illnessType = v),
              ),
              const SizedBox(height: AppSpacing.lg),
              const AppSectionHeader(
                title: 'Ciclo de vida',
                subtitle:
                    'Anos aproximados já ajudam a organizar gerações e eventos familiares.',
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _birthYearController,
                decoration: const InputDecoration(
                  labelText: 'Ano de nascimento',
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 4,
              ),
              const SizedBox(height: AppSpacing.xs),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Falecido'),
                value: _isDeceased,
                onChanged: (v) => setState(() => _isDeceased = v),
              ),
              if (_isDeceased) ...[
                TextFormField(
                  controller: _deathYearController,
                  decoration: const InputDecoration(
                    labelText: 'Ano de falecimento',
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 4,
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              const SizedBox(height: AppSpacing.lg),
              // Pessoa da equipe: a paciente nem vê o campo (e ele nunca é enviado).
              if (!_lockedByTeam) ...[
                const AppSectionHeader(
                  title: 'Observações clínicas',
                  subtitle:
                      'Use notas e marcação sensível quando houver informação que exige cuidado na visualização.',
                ),
                const SizedBox(height: AppSpacing.sm),
                if (_notesNotice != null) ...[
                  Text(
                    _notesNotice!,
                    key: const Key('genogram_notes_notice'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                ],
                TextFormField(
                  controller: _notesController,
                  enabled: _notesEditable,
                  decoration: const InputDecoration(
                    labelText: 'Observações',
                    alignLabelWithHint: true,
                  ),
                  maxLines: 4,
                ),
                if (widget.role != ProfileRole.patient)
                  const Padding(
                    padding: EdgeInsets.only(top: 6, left: 4),
                    child: VisibilityBadge(Visibilidade.soEquipe, compact: true),
                  ),
                const SizedBox(height: AppSpacing.xs),
              ],
              // Só a equipe marca conteúdo sensível (a paciente nem vê a opção).
              if (widget.role != ProfileRole.patient)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Conteúdo sensível'),
                  subtitle: const Text(
                    'Oculta detalhes na visualização principal e exibe aviso antes do acesso.',
                  ),
                  value: _isSensitive,
                  onChanged: (v) => setState(() => _isSensitive = v),
                ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                onPressed: _saving || _lockedByTeam ? null : _save,
                child: _saving
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(widget.isEdit
                        ? 'Salvar alterações'
                        : 'Adicionar pessoa'),
              ),
            ],
          ),
        ),
    );

    if (widget.patientId != null) {
      return AppCanopyScaffold(
        body: AppHeaderScroll(
          header: PatientContextHeader(
            patientId: widget.patientId!,
            pageTitle: pageTitle,
            role: widget.role,
          ),
          body: formBody,
        ),
      );
    }

    return AppScaffold(
      title: pageTitle,
      accent: AppColors.blue,
      body: formBody,
    );
  }
}

/// Aviso de linha criada pela equipe (a paciente só consegue ler).
class _TeamRowNotice extends StatelessWidget {
  const _TeamRowNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_outline, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              text,
              key: const Key('genogram_team_row_notice'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
