import 'package:flutter/material.dart';
import '../../../../shared/widgets/visibility_badge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/error_banner.dart';
import '../../../profile/domain/profile_role.dart';
import '../../domain/life_chapter.dart';
import '../../domain/timeline_belief.dart';
import '../../domain/timeline_entry.dart';
import '../../providers/patient_history_providers.dart';

/// Abre o editor de um evento da Linha do Tempo (criar ou editar).
///
/// [popParentOnSave]: quando true, fecha também o bottom sheet pai após salvar
/// (usado pelo terapeuta que abre o editor a partir do detail sheet). No fluxo
/// do paciente deve ser false (padrão) para permanecer na tela após salvar.
Future<void> showTimelineEventEditor({
  required BuildContext context,
  required InitialAssessmentContext ctx,
  LifeChapter? initialChapter,
  TimelineEntry? entry,
  bool popParentOnSave = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _TimelineEventEditor(
      ctx: ctx,
      initialChapter: initialChapter,
      entry: entry,
      popParentOnSave: popParentOnSave,
    ),
  );
}

class _TimelineEventEditor extends ConsumerStatefulWidget {
  const _TimelineEventEditor({
    required this.ctx,
    this.initialChapter,
    this.entry,
    this.popParentOnSave = false,
  });

  final InitialAssessmentContext ctx;
  final LifeChapter? initialChapter;
  final TimelineEntry? entry;
  final bool popParentOnSave;

  @override
  ConsumerState<_TimelineEventEditor> createState() =>
      _TimelineEventEditorState();
}

class _TimelineEventEditorState extends ConsumerState<_TimelineEventEditor> {
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _age;
  late final TextEditingController _beliefOther;
  late LifeChapter? _chapter;
  int? _impact;
  final Set<TimelineBelief> _beliefs = {};
  bool _isSensitive = false;
  bool _sharedWithPatient = false;
  bool _saving = false;

  bool get _isEditing => widget.entry != null;

  /// Só a equipe decide o que aparece no infográfico do paciente.
  bool get _isStaff => widget.ctx.role != ProfileRole.patient;

  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    _title = TextEditingController(text: e?.title ?? '');
    _description = TextEditingController(text: e?.description ?? '');
    _age = TextEditingController(text: e?.ageAtEvent?.toString() ?? '');
    _beliefOther = TextEditingController(text: e?.beliefOther ?? '');
    _chapter = e?.lifeChapter ?? widget.initialChapter;
    _impact = e?.emotionalImpact;
    _beliefs.addAll(e?.beliefs ?? const []);
    _isSensitive = e?.isSensitive ?? false;
    _sharedWithPatient = e?.sharedWithPatient ?? false;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _age.dispose();
    _beliefOther.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      showErrorBanner(context, 'Descreva o acontecimento.');
      return;
    }
    setState(() => _saving = true);
    final notifier =
        ref.read(patientHistoryMutationProvider(widget.ctx).notifier);
    final age = int.tryParse(_age.text.trim());
    final beliefOther = _beliefOther.text.trim();
    try {
      if (_isEditing) {
        await notifier.updateEntry(
          eventId: widget.entry!.id,
          title: _title.text,
          lifeChapter: _chapter,
          description: _nullIfEmpty(_description.text),
          ageAtEvent: age,
          emotionalImpact: _impact,
          beliefs: _beliefs.toList(),
          beliefOther: beliefOther.isEmpty ? null : beliefOther,
          isSensitive: _isStaff ? _isSensitive : null,
          sharedWithPatient: _isStaff ? _sharedWithPatient : null,
        );
      } else {
        await notifier.createEntry(
          title: _title.text,
          lifeChapter: _chapter,
          description: _nullIfEmpty(_description.text),
          ageAtEvent: age,
          emotionalImpact: _impact,
          beliefs: _beliefs.toList(),
          beliefOther: beliefOther.isEmpty ? null : beliefOther,
          isSensitive: _isStaff ? _isSensitive : null,
          sharedWithPatient: _isStaff ? _sharedWithPatient : null,
        );
      }
      if (mounted) {
        final nav = Navigator.of(context);
        nav.pop(); // fecha o editor
        if (widget.popParentOnSave && nav.canPop()) nav.pop();
      }
    } catch (e) {
      if (mounted) showErrorBanner(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Excluir acontecimento?'),
        content: const Text('Esta ação não pode ser desfeita.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(patientHistoryMutationProvider(widget.ctx).notifier)
          .deleteEntry(widget.entry!.id);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showErrorBanner(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _nullIfEmpty(String v) => v.trim().isEmpty ? null : v.trim();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEditing
                          ? 'Editar acontecimento'
                          : 'Novo acontecimento',
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<LifeChapter>(
                initialValue: _chapter,
                decoration: const InputDecoration(labelText: 'Fase da vida'),
                items: [
                  for (final c in kLifeChaptersInOrder)
                    DropdownMenuItem(value: c, child: Text(c.label)),
                ],
                onChanged: (v) => setState(() => _chapter = v),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                minLines: 1,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Qual foi um acontecimento importante dessa fase?',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _age,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Quantos anos você tinha?',
                ),
              ),
              const SizedBox(height: 16),
              _impactRow(theme),
              const SizedBox(height: 8),
              TextField(
                controller: _description,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Gostaria de contar um pouco mais?',
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Depois de viver essas experiências, o que você passou a pensar '
                'sobre você mesmo(a)?',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 4),
              for (final belief in kTimelineBeliefsInOrder)
                CheckboxListTile(
                  value: _beliefs.contains(belief),
                  onChanged: (_) => setState(() {
                    if (!_beliefs.remove(belief)) _beliefs.add(belief);
                  }),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(belief.label),
                ),
              TextField(
                controller: _beliefOther,
                decoration: const InputDecoration(
                  labelText: 'Outro (opcional)',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              // Só a equipe marca como sensível (o banco recusa a paciente).
              if (_isStaff)
                SwitchListTile(
                  value: _isSensitive,
                  onChanged: (v) => setState(() => _isSensitive = v),
                  title: const Text('Acontecimento sensível'),
                  subtitle: const Text(
                    'Marca que este conteúdo é delicado e deve ser tratado com cuidado.',
                  ),
                  secondary: const Icon(Icons.lock_outline),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                ),
              if (_isStaff)
                SwitchListTile(
                  value: _sharedWithPatient,
                  onChanged: (v) => setState(() => _sharedWithPatient = v),
                  title: const Text('Mostrar ao paciente'),
                  subtitle: const Text(
                    'Autoriza este acontecimento a aparecer no infográfico do paciente. Desligado por padrão.',
                  ),
                  secondary: const Icon(Icons.visibility_outlined),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                ),
              // O selo acompanha o botão: muda na hora ao ligar/desligar.
              if (_isStaff)
                Padding(
                  padding: const EdgeInsets.only(left: 4, top: 2),
                  child: VisibilityBadge(
                    Visibilidade.compartilhado(_sharedWithPatient),
                    key: const Key('timeline_visibility_badge'),
                    compact: true,
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (_isEditing)
                    TextButton.icon(
                      onPressed: _saving ? null : _delete,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Excluir'),
                      style: TextButton.styleFrom(
                          foregroundColor: AppColors.error),
                    ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check),
                    label: Text(_saving ? 'Salvando...' : 'Salvar'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _impactRow(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Qual foi o impacto emocional?',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
            Text(
              _impact?.toString() ?? '—',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const Text('/10'),
          ],
        ),
        Slider(
          value: (_impact ?? 0).toDouble(),
          max: 10,
          divisions: 10,
          label: (_impact ?? 0).toString(),
          onChanged: (v) => setState(() => _impact = v.round()),
        ),
      ],
    );
  }
}
