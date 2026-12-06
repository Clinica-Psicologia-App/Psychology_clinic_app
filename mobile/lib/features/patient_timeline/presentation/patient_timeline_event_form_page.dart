import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/error_mapper.dart';
import '../../../core/theme/app_animations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_page_header.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/leave_guard.dart';
import '../../genogram/providers/genogram_providers.dart';
import '../../patient_check_ins/presentation/widgets/patient_check_in_widgets.dart';
import '../../profile/domain/profile_role.dart';
import '../../timeline_line/presentation/timeline_look.dart';
import '../../timeline_line/presentation/timeline_sheet.dart';
import '../domain/patient_timeline_event.dart';
import '../domain/patient_timeline_event_input.dart';
import '../domain/psychologist_option_labels.dart';
import '../providers/patient_timeline_providers.dart';
import '../../../shared/widgets/brand_loading.dart';

/// Formulário de acontecimento em tela própria (rotas `new` e `edit`).
class PatientTimelineEventFormPage extends StatelessWidget {
  const PatientTimelineEventFormPage({
    super.key,
    required this.role,
    this.patientId,
    this.eventId,
  });

  final ProfileRole role;
  final String? patientId;
  final String? eventId;

  @override
  Widget build(BuildContext context) => TimelineLook(
        child: PatientTimelineEventForm(
          role: role,
          patientId: patientId,
          eventId: eventId,
        ),
      );
}

/// Os 6 passos do acontecimento. Com [inSheet] é a folha sobre a linha e
/// devolve o acontecimento salvo; sem, é o corpo da tela das rotas.
class PatientTimelineEventForm extends ConsumerStatefulWidget {
  const PatientTimelineEventForm({
    super.key,
    required this.role,
    this.patientId,
    this.eventId,
    this.initialStage,
    this.inSheet = false,
  });

  final ProfileRole role;
  final String? patientId;
  final String? eventId;

  /// Etapa já marcada quando se toca num marco da linha.
  final String? initialStage;
  final bool inSheet;

  bool get isEdit => eventId != null;

  static const stepCount = 6;

  @override
  ConsumerState<PatientTimelineEventForm> createState() =>
      _PatientTimelineEventFormState();
}

class _PatientTimelineEventFormState
    extends ConsumerState<PatientTimelineEventForm> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _periodLabelController = TextEditingController();
  final _categoryController = TextEditingController();
  final _emotionalNeedOtherController = TextEditingController();
  final _emotionsFeltController = TextEditingController();
  final _selfMeaningController = TextEditingController();
  final _othersMeaningController = TextEditingController();
  final _worldMeaningController = TextEditingController();
  final _copingOtherController = TextEditingController();
  final _presentReactionController = TextEditingController();

  DateTime? _eventDate;
  Set<String> _emotionalNeedKeys = {};
  Set<String> _copingKeys = {};
  bool _includePresentInfluence = false;
  int _presentInfluence = 5;
  Set<String> _presentAreaKeys = {};
  bool _isSensitive = false;
  bool _saving = false;
  bool _loaded = false;
  String? _relatedPersonId;

  int _step = 0;
  bool _showErrors = false;
  String? _error;

  /// Retrato do que foi aberto: diferente disso, há algo a perder.
  String? _baseline;

  @override
  void initState() {
    super.initState();
    final stage = widget.initialStage;
    if (stage != null && _lifeStageOptions.any((o) => o.key == stage)) {
      _periodLabelController.text = stage;
    }
    if (!widget.isEdit) _baseline = _snapshot();
    for (final c in _controllers) {
      c.addListener(_onTyped);
    }
  }

  List<TextEditingController> get _controllers => [
        _titleController,
        _descriptionController,
        _periodLabelController,
        _categoryController,
        _emotionalNeedOtherController,
        _emotionsFeltController,
        _selfMeaningController,
        _othersMeaningController,
        _worldMeaningController,
        _copingOtherController,
        _presentReactionController,
      ];

  bool _wasDirty = false;

  /// Só reconstrói quando muda a resposta de "há algo a perder?" ou um erro
  /// à mostra precisa sumir.
  void _onTyped() {
    if (!mounted || _baseline == null) return;
    if (_dirty != _wasDirty || _showErrors || _error != null) {
      setState(() {
        _wasDirty = _dirty;
        _error = null;
      });
    }
  }

  String _snapshot() {
    final input = _buildInput();
    return [
      ...input.toUpdateJson().values,
      input.relatedPersonIds,
    ].join('\u0001');
  }

  bool get _dirty => _baseline != null && _snapshot() != _baseline;

  Future<bool> _confirmLeave() async {
    if (_saving) return false;
    if (!_dirty) return true;
    return confirmTimelineDiscard(context);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _periodLabelController.dispose();
    _categoryController.dispose();
    _emotionalNeedOtherController.dispose();
    _emotionsFeltController.dispose();
    _selfMeaningController.dispose();
    _othersMeaningController.dispose();
    _worldMeaningController.dispose();
    _copingOtherController.dispose();
    _presentReactionController.dispose();
    super.dispose();
  }

  void _populateFromEvent(PatientTimelineEvent event) {
    if (_loaded) return;
    _loaded = true;
    final input = PatientTimelineEventInput.fromEvent(event);
    _titleController.text = input.title;
    _descriptionController.text = input.description ?? '';
    _periodLabelController.text = input.periodLabel ?? '';
    _categoryController.text = input.category ?? '';
    _emotionalNeedKeys = input.emotionalNeedKeys.toSet();
    _emotionalNeedOtherController.text = input.emotionalNeedOther ?? '';
    _emotionsFeltController.text = input.emotionsFelt ?? '';
    _selfMeaningController.text = input.selfMeaning ?? '';
    _othersMeaningController.text = input.othersMeaning ?? '';
    _worldMeaningController.text = input.worldMeaning ?? '';
    _copingKeys = input.copingKeys.toSet();
    _copingOtherController.text = input.copingOther ?? '';
    _presentAreaKeys = input.presentAreaKeys.toSet();
    _presentReactionController.text = input.presentReaction ?? '';
    _eventDate = input.eventDate;
    _isSensitive = input.isSensitive;
    _relatedPersonId =
        input.relatedPersonIds.isNotEmpty ? input.relatedPersonIds.first : null;
    if (input.presentInfluence != null) {
      _includePresentInfluence = true;
      _presentInfluence = input.presentInfluence!;
    }
    _baseline = _snapshot();
  }

  PatientTimelineEventInput _buildInput() {
    return PatientTimelineEventInput(
      title: _titleController.text,
      description: _descriptionController.text,
      eventDate: _eventDate,
      periodLabel: _periodLabelController.text,
      category: _categoryController.text,
      emotionalNeedKeys: _emotionalNeedKeys.toList(),
      emotionalNeedOther: _emotionalNeedOtherController.text,
      emotionsFelt: _emotionsFeltController.text,
      selfMeaning: _selfMeaningController.text,
      othersMeaning: _othersMeaningController.text,
      worldMeaning: _worldMeaningController.text,
      copingKeys: _copingKeys.toList(),
      copingOther: _copingOtherController.text,
      presentInfluence: _includePresentInfluence ? _presentInfluence : null,
      presentAreaKeys: _presentAreaKeys.toList(),
      presentReaction: _presentReactionController.text,
      isSensitive: _isSensitive,
      relatedPersonIds:
          _relatedPersonId != null ? [_relatedPersonId!] : const [],
    );
  }

  void _fail(int step, String? message) => setState(() {
        _showErrors = true;
        _step = step;
        _error = message;
      });

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (_lifeStageValue == null || _titleController.text.trim().isEmpty) {
      _fail(0, null);
      return;
    }

    final input = _buildInput();
    final localError = input.validate();
    if (localError != null) {
      _fail(
        switch (localError) {
          'Descreva a outra necessidade emocional.' => 1,
          'Descreva a outra forma de lidar.' => 4,
          _ => 0,
        },
        localError,
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final repo = ref.read(patientTimelineRepositoryProvider);
      final PatientTimelineEvent saved;

      if (widget.isEdit) {
        saved = await repo.update(id: widget.eventId!, input: input);
      } else {
        final ctx = await repo.resolvePatientContext(
          patientId: widget.patientId,
        );
        saved = await repo.create(
          clinicId: ctx.clinicId,
          patientId: ctx.patientId,
          input: input,
        );
      }

      if (!mounted) return;
      _baseline = null;
      if (widget.inSheet) {
        Navigator.of(context).pop(saved);
      } else {
        context.pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error =
            e is AppException ? userMessageFor(e) : 'Não foi possível salvar.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickEventDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _eventDate ?? now,
      firstDate: now.subtract(const Duration(days: 365 * 80)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _eventDate = picked);
    }
  }

  String get _title => widget.isEdit ? 'Editar evento' : 'Novo evento';

  /// Carregando, erro ou não encontrado, na folha ou na tela.
  Widget _state(String title, Widget body) => widget.inSheet
      ? TimelineSheetFrame(
          title: title,
          body: SizedBox(height: 160, child: Center(child: body)),
        )
      : AppScaffold(
          title: title,
          accent: AppColors.cyan,
          body: Center(child: body),
        );

  @override
  Widget build(BuildContext context) {
    if (widget.isEdit) {
      final eventAsync =
          ref.watch(patientTimelineEventDetailProvider(widget.eventId!));
      return eventAsync.when(
        loading: () => _state('Carregando...', const BrandLoader()),
        error: (_, __) => _state(
          'Erro',
          FilledButton(
            onPressed: () => ref.invalidate(
              patientTimelineEventDetailProvider(widget.eventId!),
            ),
            child: const Text('Tentar novamente'),
          ),
        ),
        data: (event) {
          if (event == null) {
            return _state('Evento', const Text('Evento não encontrado.'));
          }
          _populateFromEvent(event);
          return _buildFlow(context);
        },
      );
    }

    return _buildFlow(context);
  }

  void _goTo(int step) {
    FocusScope.of(context).unfocus();
    setState(() {
      _step = step;
      _error = null;
    });
  }

  Widget _buildFlow(BuildContext context) {
    final p = TimelinePalette.of(context);
    final back = _step == 0 || _saving ? null : () => _goTo(_step - 1);
    final body = AnimatedSwitcher(
      duration: AppAnimations.resolve(context, AppAnimations.section),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, if (current != null) current],
      ),
      child: KeyedSubtree(
        key: ValueKey('psy-step-$_step'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _stepChildren(context),
        ),
      ),
    );
    final footer = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
        if (_step == PatientTimelineEventForm.stepCount - 1)
          FilledButton(
            key: const ValueKey('psy-flow-finish'),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Concluir'),
          )
        else
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('psy-flow-save'),
                  onPressed: _saving ? null : _save,
                  child: const Text('Salvar'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  key: const ValueKey('psy-flow-next'),
                  onPressed: _saving ? null : () => _goTo(_step + 1),
                  child: const Text('Avançar'),
                ),
              ),
            ],
          ),
      ],
    );
    final Widget screen = widget.inSheet
        ? TimelineSheetFrame(
            title: _title,
            step: _step,
            stepCount: PatientTimelineEventForm.stepCount,
            onBack: back,
            scrollKey: ValueKey('psy-scroll-$_step'),
            body: body,
            footer: footer,
          )
        : AppScaffold(
            title: _title,
            accent: AppColors.cyan,
            body: Column(
              children: [
                Expanded(
                  child: MotionReveal(
                    child: SingleChildScrollView(
                      key: ValueKey('psy-scroll-$_step'),
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: body,
                    ),
                  ),
                ),
                Container(
                  color: p.sheet,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (back != null)
                        IconButton(
                          tooltip: 'Voltar',
                          onPressed: back,
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                      Expanded(child: footer),
                    ],
                  ),
                ),
              ],
            ),
          );
    return LeaveGuard(
      confirmLeave: _confirmLeave,
      child: PopScope(
        // Salvando não se sai: o resultado precisa chegar a quem abriu.
        canPop: !_dirty && !_saving,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final navigator = Navigator.of(context);
          if (await _confirmLeave() && mounted) {
            _baseline = null;
            navigator.pop();
          }
        },
        child: screen,
      ),
    );
  }

  List<Widget> _stepChildren(BuildContext context) => switch (_step) {
        0 => _stepEvent(context),
        1 => _stepNeed(),
        2 => _stepEmotions(),
        3 => _stepMeaning(),
        4 => _stepCoping(),
        _ => _stepPresent(context),
      };

  List<Widget> _stepEvent(BuildContext context) {
    const subtitle =
        'Registre o acontecimento, o impacto emocional e a ponte com o presente em etapas clínicas claras.';
    final p = TimelinePalette.of(context);
    return [
      if (widget.inSheet)
        Text(subtitle,
            style: TextStyle(fontSize: 13, height: 1.4, color: p.ink2))
      else
        AppPageHeader(
          titleInHeader: true,
          icon: Icons.timeline_outlined,
          title: _title,
          subtitle: subtitle,
        ),
      const SizedBox(height: AppSpacing.md),
      _StageField(
        selected: _lifeStageValue,
        errorText: _showErrors && _lifeStageValue == null
            ? 'Selecione a etapa da vida.'
            : null,
        onChanged: (v) => setState(() => _periodLabelController.text = v),
      ),
      const SizedBox(height: AppSpacing.md),
      TextField(
        key: const ValueKey('psy-title'),
        controller: _titleController,
        decoration: InputDecoration(
          labelText: 'Título *',
          hintText:
              'Ex.: falecimento, nascimento, viagem, conquista, mudança importante',
          errorText: _showErrors && _titleController.text.trim().isEmpty
              ? 'Informe o título.'
              : null,
        ),
        textCapitalization: TextCapitalization.sentences,
      ),
      const SizedBox(height: AppSpacing.md),
      TextField(
        key: const ValueKey('psy-description'),
        controller: _descriptionController,
        decoration: const InputDecoration(
          labelText: 'Descrição do evento',
          alignLabelWithHint: true,
        ),
        maxLines: 5,
        minLines: 2,
        textCapitalization: TextCapitalization.sentences,
      ),
      const SizedBox(height: AppSpacing.md),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Data do evento (opcional)'),
        subtitle: Text(
          _eventDate == null
              ? 'Não definida'
              : MaterialLocalizations.of(context).formatFullDate(
                  _eventDate!,
                ),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.calendar_today_outlined),
          onPressed: _pickEventDate,
        ),
      ),
      if (_eventDate != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _eventDate = null),
            child: const Text('Remover data'),
          ),
        ),
      const SizedBox(height: AppSpacing.xs),
      TextField(
        controller: _categoryController,
        decoration: const InputDecoration(
          labelText: 'Observações',
          hintText: 'Ex.: onde isso aconteceu, quem estava envolvido',
        ),
        textCapitalization: TextCapitalization.sentences,
      ),
      const SizedBox(height: AppSpacing.md),
      _RelatedPersonField(
        role: widget.role,
        patientId: widget.patientId,
        value: _relatedPersonId,
        onChanged: (v) => setState(() => _relatedPersonId = v),
      ),
    ];
  }

  List<Widget> _checks(List<_Option> options, Set<String> selected) => [
        for (final option in options)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            value: selected.contains(option.key),
            title: Text(option.label),
            onChanged: (value) => _toggleKey(selected, option.key, value),
          ),
      ];

  /// Pergunta por cima do campo, inteira mesmo em tela estreita.
  List<Widget> _question(
    String label,
    TextEditingController controller, {
    String? hint,
    int lines = 2,
  }) =>
      [
        _FieldLabel(label),
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            decoration: InputDecoration(hintText: hint),
            minLines: lines,
            maxLines: lines + 2,
            textCapitalization: TextCapitalization.sentences,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
      ];

  List<Widget> _stepNeed() => [
        const _SectionTitle(
            '1. Esse evento impactou em qual necessidade emocional?'),
        ..._checks(_emotionalNeedOptions, _emotionalNeedKeys),
        if (_emotionalNeedKeys.contains('other')) ...[
          const SizedBox(height: AppSpacing.xs),
          TextField(
            key: const ValueKey('psy-need-other'),
            controller: _emotionalNeedOtherController,
            decoration: const InputDecoration(
              labelText: 'Outra necessidade emocional *',
            ),
          ),
        ],
      ];

  List<Widget> _stepEmotions() => [
        ..._question(
          '2. Que emoções você sentiu na época?',
          _emotionsFeltController,
          hint:
              'Ex.: medo, insegurança, tristeza, desamparo, felicidade, entusiasmo, orgulho, realização',
          lines: 3,
        ),
      ];

  List<Widget> _stepMeaning() => [
        const _SectionTitle('3. Significado'),
        ..._question(
          'O que você concluiu sobre você mesmo?',
          _selfMeaningController,
          hint: 'Ex.: "não sou importante"',
        ),
        ..._question(
          'O que você concluiu sobre os outros?',
          _othersMeaningController,
          hint: 'Ex.: "não posso confiar em ninguém"',
        ),
        ..._question(
          'O que você concluiu sobre o mundo?',
          _worldMeaningController,
        ),
      ];

  List<Widget> _stepCoping() => [
        const _SectionTitle('4. O que você fez para lidar com isso?'),
        ..._checks(_copingOptions, _copingKeys),
        if (_copingKeys.contains('other')) ...[
          const SizedBox(height: AppSpacing.xs),
          TextField(
            key: const ValueKey('psy-coping-other'),
            controller: _copingOtherController,
            decoration: const InputDecoration(
              labelText: 'Outra forma de lidar *',
            ),
          ),
        ],
      ];

  List<Widget> _stepPresent(BuildContext context) => [
        const _SectionTitle('5. Ponte com o presente'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Esse evento ainda influencia sua vida hoje?'),
          subtitle: const Text('Escala de 0 a 10'),
          value: _includePresentInfluence,
          onChanged: (v) => setState(() => _includePresentInfluence = v),
        ),
        if (_includePresentInfluence)
          ScoreSliderField(
            label: 'Influência atual',
            value: _presentInfluence,
            onChanged: (v) => setState(() => _presentInfluence = v),
            lowLabel: '0',
            highLabel: '10',
          ),
        const SizedBox(height: AppSpacing.xs),
        Text('Em quais áreas?', style: Theme.of(context).textTheme.titleSmall),
        ..._checks(_presentAreaOptions, _presentAreaKeys),
        ..._question(
          'Quando algo parecido acontece hoje, você reage como?',
          _presentReactionController,
          lines: 3,
        ),
        // Só a equipe marca como sensível (o banco recusa a paciente).
        if (widget.role != ProfileRole.patient)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Conteúdo sensível'),
          subtitle: const Text(
            'Destaca o evento na linha do tempo para atenção na leitura.',
          ),
          value: _isSensitive,
          onChanged: (v) => setState(() => _isSensitive = v),
        ),
      ];

  String? get _lifeStageValue {
    final text = _periodLabelController.text.trim();
    if (text.isEmpty) return null;
    return _lifeStageOptions.any((option) => option.key == text) ? text : null;
  }

  void _toggleKey(Set<String> target, String key, bool? value) {
    setState(() {
      if (value == true) {
        target.add(key);
      } else {
        target.remove(key);
      }
    });
  }
}

/// Vínculo opcional com uma pessoa do genograma — permite depois navegar do
/// genograma direto para o(s) evento(s) daquela pessoa.
class _RelatedPersonField extends ConsumerWidget {
  const _RelatedPersonField({
    required this.role,
    required this.patientId,
    required this.value,
    required this.onChanged,
  });

  final ProfileRole role;
  final String? patientId;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final genogramAsync = role == ProfileRole.patient
        ? ref.watch(myGenogramProvider)
        : ref.watch(
            staffGenogramProvider(
              StaffGenogramContext(role: role, patientId: patientId!),
            ),
          );

    return genogramAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (data) {
        if (data.people.isEmpty) return const SizedBox.shrink();
        final validValue =
            data.people.any((p) => p.id == value) ? value : null;
        return DropdownButtonFormField<String>(
          initialValue: validValue,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Pessoa do genograma relacionada (opcional)',
            helperText:
                'Assim é possível achar este evento a partir do genograma.',
          ),
          items: [
            const DropdownMenuItem<String>(
              value: null,
              child: Text('Nenhuma'),
            ),
            ...data.people.map(
              (p) => DropdownMenuItem(
                value: p.id,
                child: Text(p.displayName),
              ),
            ),
          ],
          onChanged: onChanged,
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text(
        text,
        style: TextStyle(
            fontSize: 15,
            height: 1.35,
            fontWeight: FontWeight.w700,
            color: p.ink),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 6),
          child: Text(
            text,
            style: TextStyle(
                fontSize: 13.5,
                height: 1.35,
                fontWeight: FontWeight.w700,
                color: TimelinePalette.of(context).ink),
          ),
        ),
      );
}

/// "Etapa da vida *": as mesmas 4 opções, à vista.
class _StageField extends StatelessWidget {
  const _StageField({
    required this.selected,
    required this.onChanged,
    this.errorText,
  });

  final String? selected;
  final ValueChanged<String> onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _FieldLabel('Etapa da vida *'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final option in _lifeStageOptions)
              Semantics(
                button: true,
                selected: selected == option.key,
                child: Material(
                  key: ValueKey('psy-stage-${option.key}'),
                  color: selected == option.key ? p.accent : p.field,
                  shape: StadiumBorder(
                    side: BorderSide(
                        color: selected == option.key
                            ? p.accent
                            : p.fieldBorder),
                  ),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => onChanged(option.key),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Text(
                          option.label,
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: selected == option.key
                                  ? p.onAccent
                                  : p.ink),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 5, left: 4),
            child: Text(errorText!,
                style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.error)),
          ),
      ],
    );
  }
}

class _Option {
  const _Option(this.key, this.label);

  final String key;
  final String label;
}

const _lifeStageOptions = [
  _Option('Infância', 'Infância'),
  _Option('Adolescência', 'Adolescência'),
  _Option('Vida adulta', 'Vida adulta'),
  _Option('Maturidade', 'Maturidade'),
];

final _emotionalNeedOptions = [
  for (final o in kPsychologistEmotionalNeedOptions) _Option(o.$1, o.$2),
];

const _copingOptions = [
  _Option('avoidance', 'Me afastei / evitei sentir'),
  _Option('surrender_adaptation', 'Aceitei e busquei me adaptar'),
  _Option('overcompensation_reaction', 'Explodi / reagi'),
  _Option('emotional_shutdown', 'Desliguei emocionalmente'),
  _Option('help_protection', 'Procurei ajuda / proteção'),
  _Option('perfectionism', 'Tentei "ser perfeito"'),
  _Option('other', 'Outro'),
];

/// Rótulos de "O que você fez para lidar com isso?", para a folha de ver.
final psychologistCopingLabels = {
  for (final o in _copingOptions) o.key: o.label,
};

final _presentAreaOptions = [
  for (final o in kPsychologistPresentAreaOptions) _Option(o.$1, o.$2),
];
