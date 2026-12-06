import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_spacing.dart';
import '../domain/exercise_definition.dart';
import '../domain/exercise_definitions_data.dart';
import '../domain/psychoeducation_module.dart';
import '../providers/psychoeducation_providers.dart';
import '../../../shared/widgets/app_header/app_form_bar.dart';

/// Full-screen interactive exercise for a Fase 2 psychoeducation module.
class PsychoeducationExercisePage extends ConsumerStatefulWidget {
  const PsychoeducationExercisePage({
    super.key,
    required this.module,
  });

  final PsychoeducationModule module;

  @override
  ConsumerState<PsychoeducationExercisePage> createState() =>
      _PsychoeducationExercisePageState();
}

class _PsychoeducationExercisePageState
    extends ConsumerState<PsychoeducationExercisePage> {
  late final ExerciseDefinition _def;
  final Map<String, dynamic> _responses = {};
  String? _difficultyScale;
  bool? _wantsToTalk;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _def = kExerciseDefinitions[widget.module.number]!;

    // Prefill from saved response
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final saved = ref
          .read(exerciseSaveProvider(widget.module.id))
          .valueOrNull;
      if (saved != null && mounted) {
        setState(() {
          _responses.addAll(saved.responses);
          _difficultyScale = saved.difficultyScale;
          _wantsToTalk = saved.wantsToTalk;
        });
      }
    });
  }

  Color get _accentColor => widget.module.color;

  void _setResponse(String key, dynamic value) {
    setState(() => _responses[key] = value);
  }

  void _toggleCheck(String key, String option) {
    final current = List<String>.from(
        (_responses[key] as List?)?.cast<String>() ?? []);
    if (current.contains(option)) {
      current.remove(option);
    } else {
      current.add(option);
    }
    _setResponse(key, current);
  }

  Future<void> _save() async {
    try {
      await ref.read(exerciseSaveProvider(widget.module.id).notifier).save(
            responses: Map<String, dynamic>.from(_responses),
            difficultyScale: _difficultyScale,
            wantsToTalk: _wantsToTalk,
          );
      if (mounted) setState(() => _submitted = true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erro ao salvar: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSaving = ref.watch(exerciseSaveProvider(widget.module.id)).isLoading;

    return Scaffold(
      appBar: AppFormBar(title: 'Exercício', subtitle: widget.module.title),
      body: _submitted
          ? _SuccessView(accentColor: _accentColor, onBack: () => Navigator.of(context).pop())
          : _FormView(
              def: _def,
              responses: _responses,
              difficultyScale: _difficultyScale,
              wantsToTalk: _wantsToTalk,
              accentColor: _accentColor,
              isSaving: isSaving,
              onSetResponse: _setResponse,
              onToggleCheck: _toggleCheck,
              onDifficultyChanged: (v) => setState(() => _difficultyScale = v),
              onWantsToTalkChanged: (v) => setState(() => _wantsToTalk = v),
              onSave: _save,
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Form view — uma etapa por página
// ---------------------------------------------------------------------------

/// Largura máxima do conteúdo no web.
const _kExerciseWidth = 720.0;

class _FormView extends StatefulWidget {
  const _FormView({
    required this.def,
    required this.responses,
    required this.difficultyScale,
    required this.wantsToTalk,
    required this.accentColor,
    required this.isSaving,
    required this.onSetResponse,
    required this.onToggleCheck,
    required this.onDifficultyChanged,
    required this.onWantsToTalkChanged,
    required this.onSave,
  });

  final ExerciseDefinition def;
  final Map<String, dynamic> responses;
  final String? difficultyScale;
  final bool? wantsToTalk;
  final Color accentColor;
  final bool isSaving;
  final void Function(String key, dynamic value) onSetResponse;
  final void Function(String key, String option) onToggleCheck;
  final void Function(String?) onDifficultyChanged;
  final void Function(bool?) onWantsToTalkChanged;
  final VoidCallback onSave;

  @override
  State<_FormView> createState() => _FormViewState();
}

class _FormViewState extends State<_FormView> {
  /// 0..steps-1 = etapas do exercício; steps = fechamento (escala e conversa).
  int _page = 0;

  int get _steps => widget.def.steps.length;
  int get _total => _steps + 1;
  bool get _isClosing => _page == _steps;

  void _go(int delta) => setState(() => _page = (_page + delta).clamp(0, _total - 1));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = widget.accentColor;
    final def = widget.def;

    final Widget content;
    if (_isClosing) {
      content = _ClosingSection(
        difficultyScale: widget.difficultyScale,
        wantsToTalk: widget.wantsToTalk,
        accentColor: accent,
        onDifficultyChanged: widget.onDifficultyChanged,
        onWantsToTalkChanged: widget.onWantsToTalkChanged,
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_page == 0) ...[
            _IntroCard(def: def, accentColor: accent),
            const SizedBox(height: AppSpacing.lg),
          ],
          _StepSection(
            step: def.steps[_page],
            responses: widget.responses,
            accentColor: accent,
            onSetResponse: widget.onSetResponse,
            onToggleCheck: widget.onToggleCheck,
          ),
        ],
      );
    }

    return Column(
      children: [
        _ExerciseSegments(page: _page, total: _total, color: accent),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _kExerciseWidth),
              child: SingleChildScrollView(
                key: ValueKey('exercise-page-$_page'),
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.xl),
                child: content,
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _kExerciseWidth),
              // Largura cheia da coluna central: a barra acompanha os cards.
              child: SizedBox(
                width: double.infinity,
                child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.md),
                child: Row(
                  children: [
                    if (_page > 0) ...[
                      OutlinedButton(
                        onPressed: () => _go(-1),
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 52)),
                        child: const Text('Voltar'),
                      ),
                      const SizedBox(width: AppSpacing.md),
                    ],
                    // Sem flex: o botão (Expanded) fica com TODO o resto da
                    // coluna e a borda direita acompanha os cards.
                    ConstrainedBox(
                      constraints:
                          BoxConstraints(maxWidth: _page > 0 ? 92 : 140),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _isClosing
                              ? 'Fechamento'
                              : 'Etapa ${_page + 1} de $_steps',
                          style: theme.textTheme.labelLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: _isClosing
                          ? FilledButton.icon(
                              onPressed: widget.isSaving ? null : widget.onSave,
                              icon: widget.isSaving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2, color: Colors.white))
                                  : const Icon(Icons.save_outlined),
                              label: Text(widget.isSaving
                                  ? 'Salvando...'
                                  : 'Salvar exercício'),
                              style: FilledButton.styleFrom(
                                backgroundColor: accent,
                                minimumSize: const Size(0, 52),
                              ),
                            )
                          : FilledButton(
                              onPressed: () => _go(1),
                              style: FilledButton.styleFrom(
                                backgroundColor: accent,
                                minimumSize: const Size(0, 52),
                              ),
                              child: const Text('Avançar'),
                            ),
                    ),
                  ],
                ),
              ),
                ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ExerciseSegments extends StatelessWidget {
  const _ExerciseSegments(
      {required this.page, required this.total, required this.color});
  final int page;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final off = color.withValues(alpha: 0.16);
    return Semantics(
      label: 'Página ${page + 1} de $total',
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _kExerciseWidth),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.xs),
            child: ExcludeSemantics(
              child: Row(
                children: [
                  for (var i = 0; i < total; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    Expanded(
                      child: Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: i <= page ? color : off,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IntroCard extends StatelessWidget {
  const _IntroCard({required this.def, required this.accentColor});
  final ExerciseDefinition def;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.self_improvement, color: accentColor, size: 20),
            const SizedBox(width: 8),
            Text('Praticar',
                style: theme.textTheme.labelMedium?.copyWith(
                    color: accentColor, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 6),
          Text(def.title,
              style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface)),
          if (def.intro != null) ...[
            const SizedBox(height: 8),
            Text(def.intro!,
                style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant, height: 1.5)),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Step section
// ---------------------------------------------------------------------------

class _StepSection extends StatelessWidget {
  const _StepSection({
    required this.step,
    required this.responses,
    required this.accentColor,
    required this.onSetResponse,
    required this.onToggleCheck,
  });

  final ExerciseStep step;
  final Map<String, dynamic> responses;
  final Color accentColor;
  final void Function(String key, dynamic value) onSetResponse;
  final void Function(String key, String option) onToggleCheck;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(step.title,
            style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: accentColor,
                letterSpacing: 0.3)),
        if (step.subtitle != null) ...[
          const SizedBox(height: 4),
          Text(step.subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant)),
        ],
        const SizedBox(height: AppSpacing.md),
        for (final field in step.fields)
          _FieldWidget(
            key: ValueKey(field.key),
            field: field,
            value: responses[field.key],
            accentColor: accentColor,
            onSetResponse: (v) => onSetResponse(field.key, v),
            onToggleCheck: (opt) => onToggleCheck(field.key, opt),
            otherKey: '${field.key}_other',
            otherValue: responses['${field.key}_other'] as String?,
            onSetOther: (v) => onSetResponse('${field.key}_other', v),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Field widget
// ---------------------------------------------------------------------------

class _FieldWidget extends StatefulWidget {
  const _FieldWidget({
    super.key,
    required this.field,
    required this.value,
    required this.accentColor,
    required this.onSetResponse,
    required this.onToggleCheck,
    required this.otherKey,
    required this.otherValue,
    required this.onSetOther,
  });

  final ExerciseField field;
  final dynamic value;
  final Color accentColor;
  final void Function(dynamic) onSetResponse;
  final void Function(String) onToggleCheck;
  final String otherKey;
  final String? otherValue;
  final void Function(String) onSetOther;

  @override
  State<_FieldWidget> createState() => _FieldWidgetState();
}

class _FieldWidgetState extends State<_FieldWidget> {
  late final TextEditingController _ctrl;
  late final TextEditingController _otherCtrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
        text: widget.field.type == ExerciseFieldType.text
            ? (widget.value as String? ?? '')
            : '');
    _otherCtrl =
        TextEditingController(text: widget.otherValue ?? '');
  }

  @override
  void didUpdateWidget(covariant _FieldWidget old) {
    super.didUpdateWidget(old);
    // Resposta salva que chega depois da primeira montagem (preenchimento).
    if (widget.field.type == ExerciseFieldType.text) {
      final v = widget.value as String? ?? '';
      if (v != _ctrl.text) _ctrl.text = v;
    }
    final o = widget.otherValue ?? '';
    if (o != _otherCtrl.text) _otherCtrl.text = o;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _otherCtrl.dispose();
    super.dispose();
  }

  InputDecoration _decoration(ThemeData theme, String? hint) => InputDecoration(
        hintText: hint,
        hintStyle: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6)),
        filled: true,
        fillColor: theme.colorScheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              BorderSide(color: widget.accentColor.withValues(alpha: 0.7)),
        ),
        contentPadding: const EdgeInsets.all(12),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final field = widget.field;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (field.prompt.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(field.prompt,
                  style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface)),
            ),
          if (field.type == ExerciseFieldType.text) ...[
            if (field.prefix != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(field.prefix!,
                    style: theme.textTheme.bodySmall?.copyWith(
                        color: widget.accentColor,
                        fontWeight: FontWeight.w600,
                        fontStyle: FontStyle.italic)),
              ),
            TextField(
              controller: _ctrl,
              onChanged: widget.onSetResponse,
              maxLines: null,
              minLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: _decoration(theme, field.hint),
            ),
          ] else if (field.type == ExerciseFieldType.multicheck) ...[
            _Options(
              options: field.options,
              isSelected: (o) =>
                  (widget.value as List?)?.contains(o) ?? false,
              onTap: widget.onToggleCheck,
              color: widget.accentColor,
              radio: false,
            ),
            if (field.allowOther) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _otherCtrl,
                onChanged: widget.onSetOther,
                decoration: _decoration(theme, 'Outro: especifique'),
              ),
            ],
          ] else if (field.type == ExerciseFieldType.singlecheck) ...[
            _Options(
              options: field.options,
              isSelected: (o) => widget.value == o,
              onTap: (o) => widget.onSetResponse(o),
              color: widget.accentColor,
              radio: true,
            ),
          ],
        ],
      ),
    );
  }
}

/// Opções em duas colunas (uma só quando a tela é estreita ou o texto cresce),
/// cada uma com alvo de toque de 48 px.
class _Options extends StatelessWidget {
  const _Options({
    required this.options,
    required this.isSelected,
    required this.onTap,
    required this.color,
    required this.radio,
  });

  final List<String> options;
  final bool Function(String) isSelected;
  final void Function(String) onTap;
  final Color color;
  final bool radio;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      const gap = 8.0;
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final twoCols = c.maxWidth >= 300 && scale <= 1.15;
      final w = twoCols ? (c.maxWidth - gap) / 2 : c.maxWidth;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final o in options)
            SizedBox(
              width: w,
              child: _CheckTile(
                label: o,
                checked: isSelected(o),
                color: color,
                radio: radio,
                onTap: () => onTap(o),
              ),
            ),
        ],
      );
    });
  }
}

class _CheckTile extends StatelessWidget {
  const _CheckTile({
    required this.label,
    required this.checked,
    required this.color,
    required this.onTap,
    this.radio = false,
  });
  final String label;
  final bool checked;
  final Color color;
  final bool radio;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = radio
        ? (checked ? Icons.radio_button_checked : Icons.radio_button_off)
        : (checked ? Icons.check_box : Icons.check_box_outline_blank);
    return Semantics(
      checked: checked,
      inMutuallyExclusiveGroup: radio,
      child: Material(
        color: checked
            ? color.withValues(alpha: 0.10)
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: checked
                      ? color.withValues(alpha: 0.6)
                      : theme.colorScheme.outlineVariant),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: checked ? color : theme.colorScheme.onSurfaceVariant,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight:
                              checked ? FontWeight.w700 : FontWeight.w500)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Closing section (scale + wants_to_talk)
// ---------------------------------------------------------------------------

class _ClosingSection extends StatelessWidget {
  const _ClosingSection({
    required this.difficultyScale,
    required this.wantsToTalk,
    required this.accentColor,
    required this.onDifficultyChanged,
    required this.onWantsToTalkChanged,
  });

  final String? difficultyScale;
  final bool? wantsToTalk;
  final Color accentColor;
  final void Function(String?) onDifficultyChanged;
  final void Function(bool?) onWantsToTalkChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(color: theme.colorScheme.outlineVariant),
        const SizedBox(height: AppSpacing.md),
        Text('Como foi realizar este exercício?',
            style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface)),
        const SizedBox(height: AppSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < ExerciseDefinition.closingScaleOptions.length; i++)
              _EmojiOption(
                emoji: ExerciseDefinition.closingScaleEmojis[i],
                label: ExerciseDefinition.closingScaleOptions[i],
                selected: difficultyScale ==
                    ExerciseDefinition.closingScaleOptions[i],
                color: accentColor,
                onTap: () => onDifficultyChanged(
                    ExerciseDefinition.closingScaleOptions[i]),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        Text('Quero conversar sobre este exercício com meu psicólogo',
            style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface)),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            _YesNoButton(
              label: 'Sim',
              selected: wantsToTalk == true,
              color: accentColor,
              onTap: () => onWantsToTalkChanged(true),
            ),
            const SizedBox(width: AppSpacing.sm),
            _YesNoButton(
              label: 'Não',
              selected: wantsToTalk == false,
              color: accentColor,
              onTap: () => onWantsToTalkChanged(false),
            ),
          ],
        ),
      ],
    );
  }
}

class _EmojiOption extends StatelessWidget {
  const _EmojiOption({
    required this.emoji,
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });
  final String emoji;
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected
                  ? color.withValues(alpha: 0.15)
                  : Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest
                      .withValues(alpha: 0.5),
              shape: BoxShape.circle,
              border: Border.all(
                  color: selected
                      ? color.withValues(alpha: 0.5)
                      : Colors.transparent,
                  width: 2),
            ),
            child: Text(emoji, style: const TextStyle(fontSize: 22)),
          ),
        ],
      ),
    );
  }
}

class _YesNoButton extends StatelessWidget {
  const _YesNoButton({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.12)
              : Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: selected
                  ? color.withValues(alpha: 0.45)
                  : Colors.transparent),
        ),
        child: Text(label,
            style: TextStyle(
                fontWeight: FontWeight.w700,
                color: selected
                    ? color
                    : Theme.of(context).colorScheme.onSurfaceVariant)),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Success view
// ---------------------------------------------------------------------------

class _SuccessView extends StatelessWidget {
  const _SuccessView({required this.accentColor, required this.onBack});
  final Color accentColor;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Text('🌱', style: const TextStyle(fontSize: 36)),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text('Exercício salvo!',
                style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface)),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Reconhecer uma necessidade é o primeiro passo para cuidar dela. '
              'Cada vez que você responde de uma forma mais saudável, '
              'fortalece seu Adulto Saudável.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant, height: 1.5),
            ),
            const SizedBox(height: AppSpacing.xxl),
            FilledButton(
              onPressed: onBack,
              style: FilledButton.styleFrom(backgroundColor: accentColor),
              child: const Text('Voltar à biblioteca'),
            ),
          ],
        ),
      ),
    );
  }
}
