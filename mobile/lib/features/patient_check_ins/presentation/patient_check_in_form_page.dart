import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/error_mapper.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../core/theme/app_animations.dart';
import '../domain/check_in_evolution.dart';
import '../domain/check_in_mode.dart';
import '../domain/patient_check_in.dart';
import '../domain/patient_check_in_input.dart';
import '../providers/patient_check_ins_providers.dart';
import 'widgets/check_in_evolution_widgets.dart' show scaleColor;
import '../../../shared/widgets/brand_loading.dart';

class PatientCheckInFormPage extends ConsumerStatefulWidget {
  const PatientCheckInFormPage({super.key, this.checkInId});

  final String? checkInId;

  bool get isEdit => checkInId != null;

  @override
  ConsumerState<PatientCheckInFormPage> createState() =>
      _PatientCheckInFormPageState();
}

class _PatientCheckInFormPageState
    extends ConsumerState<PatientCheckInFormPage> {
  final _notesController = TextEditingController();

  int _mood = 5;
  List<String> _moodEmotions = [];
  int _anxiety = 5;
  int _energy = 5;
  int _sleep = 5;
  int _stress = 5;
  List<CheckInMode> _selectedModes = [];
  final Map<String, TextEditingController> _nicknameControllers = {};
  String? _expandedFamilyId;
  bool _saving = false;
  bool _loaded = false;

  /// Passos: 0=humor, 1=ansiedade, 2=energia, 3=sono, 4=estresse, 5=modos,
  /// 6=notas, 7=revisão ("Confira antes de registrar").
  int _step = 0;
  static const int _kTotalSteps = 8;
  static const int _kReviewStep = 7;

  /// Veio de um lápis da revisão: ao concluir o ajuste, volta para ela.
  bool _fromReview = false;

  @override
  void dispose() {
    _notesController.dispose();
    for (final c in _nicknameControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _populateFromCheckIn(PatientCheckIn checkIn) {
    if (_loaded) return;
    _loaded = true;
    _mood = checkIn.moodScore ?? 5;
    _moodEmotions = List.of(checkIn.moodEmotions);
    _anxiety = checkIn.anxietyScore ?? 5;
    _energy = checkIn.energyScore ?? 5;
    _sleep = checkIn.sleepScore ?? 5;
    _stress = checkIn.stressScore ?? 5;
    _selectedModes = List.of(checkIn.effectiveModes);
    for (final mode in _selectedModes) {
      final key = _modeKey(mode.family, mode.clinicalName, mode.patientLabel);
      _nicknameControllers[key] = TextEditingController(text: mode.nickname ?? '');
    }
    _notesController.text = checkIn.notes ?? '';
  }

  // Inclui patientLabel para distinguir submodos com mesmo clinicalName
  // (ex.: todos os submodos "Adulto Saudável" têm clinicalName idêntico).
  String _modeKey(String family, String clinicalName, String patientLabel) =>
      '${family}_${clinicalName}_$patientLabel';

  void _onMoodChanged(int value) {
    setState(() {
      _mood = value;
      _moodEmotions = [];
    });
  }

  void _toggleMode(String family, ModeOption option) {
    setState(() {
      final key = _modeKey(family, option.clinicalName, option.patientLabel);
      final idx = _selectedModes.indexWhere(
        (m) =>
            m.family == family &&
            m.clinicalName == option.clinicalName &&
            m.patientLabel == option.patientLabel,
      );
      if (idx >= 0) {
        _selectedModes.removeAt(idx);
        _nicknameControllers.remove(key)?.dispose();
      } else {
        _selectedModes.add(CheckInMode(
          family: family,
          clinicalName: option.clinicalName,
          patientLabel: option.patientLabel,
        ));
        _nicknameControllers[key] = TextEditingController();
      }
    });
  }

  bool _isModeSelected(String family, String clinicalName, String patientLabel) {
    return _selectedModes.any(
      (m) =>
          m.family == family &&
          m.clinicalName == clinicalName &&
          m.patientLabel == patientLabel,
    );
  }

  PatientCheckInInput _buildInput() {
    final modes = _selectedModes.map((m) {
      final key = _modeKey(m.family, m.clinicalName, m.patientLabel);
      final nick = _nicknameControllers[key]?.text.trim();
      return CheckInMode(
        family: m.family,
        clinicalName: m.clinicalName,
        patientLabel: m.patientLabel,
        nickname: (nick != null && nick.isNotEmpty) ? nick : null,
      );
    }).toList();

    return PatientCheckInInput(
      moodScore: _mood,
      moodEmotions: _moodEmotions,
      anxietyScore: _anxiety,
      energyScore: _energy,
      sleepScore: _sleep,
      stressScore: _stress,
      selectedModes: modes,
      notes: _notesController.text,
    );
  }

  Future<void> _save() async {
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
      final repo = ref.read(patientCheckInsRepositoryProvider);

      if (widget.isEdit) {
        final existing = await repo.getById(widget.checkInId!);
        if (existing == null) {
          throw AppException(
            code: AppExceptionCodes.notFound,
            message: 'Check-in não encontrado.',
          );
        }
        await repo.update(
          id: widget.checkInId!,
          input: input,
          existing: existing,
        );
      } else {
        final today = await repo.findTodayForCurrentPatient();
        if (today != null) {
          await repo.update(id: today.id, input: input, existing: today);
        } else {
          final ctx = await repo.resolvePatientContext();
          await repo.create(
            clinicId: ctx.clinicId,
            patientId: ctx.patientId,
            input: input,
          );
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Check-in registrado. Obrigado por se cuidar hoje.'),
        ),
      );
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
      final checkInAsync =
          ref.watch(patientCheckInDetailProvider(widget.checkInId!));
      return checkInAsync.when(
        loading: () => const AppScaffold(
          title: 'Carregando...',
          accent: AppColors.turquoise,
          body: BrandLoader(),
        ),
        error: (_, __) => AppScaffold(
          title: 'Erro',
          accent: AppColors.turquoise,
          body: Center(
            child: FilledButton(
              onPressed: () => ref.invalidate(
                patientCheckInDetailProvider(widget.checkInId!),
              ),
              child: const Text('Tentar novamente'),
            ),
          ),
        ),
        data: (checkIn) {
          if (checkIn == null) {
            return const AppScaffold(
              title: 'Check-in',
              accent: AppColors.turquoise,
              body: Center(child: Text('Check-in não encontrado.')),
            );
          }
          if (!checkIn.isEditableToday) {
            return const AppScaffold(
              title: 'Check-in',
              accent: AppColors.turquoise,
              body: Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Este check-in não pode mais ser editado (apenas o de hoje).',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            );
          }
          _populateFromCheckIn(checkIn);
          return _buildForm(context, isEditToday: true);
        },
      );
    }

    return _buildForm(context, isEditToday: false);
  }

  Widget _buildForm(BuildContext context, {required bool isEditToday}) {
    final isLast = _step == _kTotalSteps - 1;

    return AppScaffold(
      title: widget.isEdit || isEditToday ? 'Editar check-in' : 'Check-in',
      accent: AppColors.turquoise,
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
              child: _ProgressSegments(count: _kTotalSteps, index: _step),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                child: SingleChildScrollView(
                  key: ValueKey(_step),
                  padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md, AppSpacing.lg, AppSpacing.md, AppSpacing.lg),
                  child: _stepContent(),
                ),
              ),
            ),
            _navBar(isLast: isLast),
          ],
        ),
      ),
    );
  }

  Widget _stepContent() {
    switch (_step) {
      case 0:
        return _moodStep();
      case 1:
        return _scoreStep(
          question: 'Como está sua ansiedade?',
          helper: 'Do mais tranquilo ao mais agitado.',
          lowLabel: 'Calmo(a)',
          highLabel: 'Muito ansioso(a)',
          faces: const ['😌', '🙂', '😐', '😰', '😱'],
          positiveHigh: false,
          value: _anxiety,
          labels: kAnxietyLabels,
          onChanged: (v) => setState(() => _anxiety = v),
        );
      case 2:
        return _scoreStep(
          question: 'Como está sua energia?',
          helper: 'Avalie o seu nível de energia ao longo do dia.',
          lowLabel: 'Exausto(a)',
          highLabel: 'Muita energia',
          faces: const ['😴', '😪', '🙂', '😀', '🤩'],
          positiveHigh: true,
          value: _energy,
          labels: kEnergyLabels,
          onChanged: (v) => setState(() => _energy = v),
        );
      case 3:
        return _scoreStep(
          question: 'Como foi sua qualidade de sono?',
          helper: 'Considere a noite anterior.',
          lowLabel: 'Péssima',
          highLabel: 'Excelente',
          faces: const ['😵', '😴', '😪', '😌', '😇'],
          positiveHigh: true,
          value: _sleep,
          labels: kSleepLabels,
          onChanged: (v) => setState(() => _sleep = v),
        );
      case 4:
        return _scoreStep(
          question: 'Como está seu estresse?',
          helper: 'O quanto você se sentiu pressionado(a) hoje.',
          lowLabel: 'Nenhum',
          highLabel: 'Muito alto',
          faces: const ['😌', '🙂', '😐', '😤', '🤯'],
          positiveHigh: false,
          value: _stress,
          labels: kStressLabels,
          onChanged: (v) => setState(() => _stress = v),
        );
      case 5:
        return _modesStep();
      case 6:
        return _notesStep();
      default:
        return _reviewStep();
    }
  }

  // ── Passo 0: Humor ────────────────────────────────────────────────────────

  Widget _moodStep() {
    final theme = Theme.of(context);
    final emotions = emotionsForScore(_mood);
    final label = kMoodLabels[_mood] ?? '';
    final surfaceVariant = theme.colorScheme.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Como está seu humor agora?',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: 28),

        Column(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (child, anim) => ScaleTransition(
                scale: anim,
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: Text(
                kMoodEmojis[_mood],
                key: ValueKey(_mood),
                style: const TextStyle(fontSize: 80),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '$_mood',
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: AppColors.turquoise,
                    height: 1,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '— $label',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: surfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 24),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(18),
          ),
          // As 11 carinhas dividem a largura: em tela estreita encolhem em vez
          // de estourar a linha.
          child: LayoutBuilder(builder: (context, c) {
            final cell = c.maxWidth / 11;
            final size = (cell - 2).clamp(22.0, 32.0);
            return Row(
              children: List.generate(11, (i) {
                final selected = _mood == i;
                return Expanded(
                  child: Center(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _onMoodChanged(i),
                      child: AnimatedContainer(
                        duration: AppAnimations.resolve(
                            context, const Duration(milliseconds: 160)),
                        width: size,
                        height: size,
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.turquoise
                              : Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          kMoodEmojis[i],
                          style: TextStyle(fontSize: size * 0.62),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            );
          }),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Péssimo',
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: surfaceVariant)),
              Text('Excelente',
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: surfaceVariant)),
            ],
          ),
        ),
        const SizedBox(height: 28),

        Text(
          'Quer contar um pouco mais? Escolha uma ou mais.',
          style: theme.textTheme.bodyMedium?.copyWith(color: surfaceVariant),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 160),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: emotions.map((emotion) {
              final selected = _moodEmotions.contains(emotion);
              return GestureDetector(
                onTap: () {
                  setState(() {
                    if (selected) {
                      _moodEmotions =
                          _moodEmotions.where((e) => e != emotion).toList();
                    } else {
                      _moodEmotions = [..._moodEmotions, emotion];
                    }
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.turquoise
                        : theme.colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: selected
                          ? AppColors.turquoise
                          : theme.colorScheme.outlineVariant,
                      width: selected ? 0 : 1,
                    ),
                  ),
                  child: Text(
                    emotion,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: selected
                          ? Colors.white
                          : theme.colorScheme.onSurface,
                      fontWeight: selected
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  // ── Passos de escala genérica ─────────────────────────────────────────────

  Widget _scoreStep({
    required String question,
    required String helper,
    required String lowLabel,
    required String highLabel,
    required List<String> faces,
    required bool positiveHigh,
    required int value,
    required ValueChanged<int> onChanged,
    Map<int, String>? labels,
  }) {
    final theme = Theme.of(context);
    final goodness = positiveHigh ? value / 10 : 1 - value / 10;
    final tone = goodness >= 0.66
        ? AppColors.success
        : goodness >= 0.33
            ? AppColors.warning
            : AppColors.error;
    final faceIndex =
        ((value / 10) * (faces.length - 1)).round().clamp(0, faces.length - 1);
    final label = labels?[value];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          question,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          helper,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 22),
        Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              color: tone.withValues(alpha: 0.12),
              shape: BoxShape.circle,
              border: Border.all(color: tone.withValues(alpha: 0.5), width: 2),
            ),
            alignment: Alignment.center,
            child: Text(faces[faceIndex], style: const TextStyle(fontSize: 60)),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$value',
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: tone,
                  height: 1,
                ),
              ),
              if (label != null) ...[
                const SizedBox(width: 8),
                Text(
                  '— $label',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Slider(
          value: value.toDouble(),
          max: 10,
          divisions: 10,
          activeColor: tone,
          label: label ?? '$value',
          onChanged: (v) => onChanged(v.round()),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(lowLabel,
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              Text(highLabel,
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ],
          ),
        ),
      ],
    );
  }

  // ── Passo 5: Modos (múltipla seleção) ────────────────────────────────────

  Widget _modesStep() {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Que modo está aparecendo agora?',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Você pode escolher mais de um.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        ...kModeFamilies.map((family) => _familyCard(family, theme)),
        if (_selectedModes.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            'Dê um apelido para cada modo (opcional)',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Um nome pessoal que facilita reconhecê-lo.',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          ..._selectedModes.map((mode) {
            final key = _modeKey(mode.family, mode.clinicalName, mode.patientLabel);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: _nicknameControllers[key],
                decoration: InputDecoration(
                  labelText: mode.patientLabel,
                  hintText: 'Ex: O General, A Sombra, O Crítico...',
                  prefixIcon: const Icon(Icons.edit_outlined),
                ),
                textCapitalization: TextCapitalization.sentences,
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _familyCard(ModeFamily family, ThemeData theme) {
    final isExpanded = _expandedFamilyId == family.id;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () {
              setState(() {
                _expandedFamilyId = isExpanded ? null : family.id;
              });
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: isExpanded
                    ? AppColors.turquoise.withValues(alpha: 0.1)
                    : theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isExpanded
                      ? AppColors.turquoise
                      : theme.colorScheme.outlineVariant,
                  width: isExpanded ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Text(family.icon, style: const TextStyle(fontSize: 24)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      family.patientLabel,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    isExpanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded)
            Container(
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: AppColors.turquoise.withValues(alpha: 0.3)),
              ),
              child: Column(
                children: family.submodes.asMap().entries.map((entry) {
                  final i = entry.key;
                  final option = entry.value;
                  final isSelected =
                      _isModeSelected(family.id, option.clinicalName, option.patientLabel);

                  return InkWell(
                    onTap: () => _toggleMode(family.id, option),
                    borderRadius: BorderRadius.vertical(
                      top: i == 0
                          ? const Radius.circular(12)
                          : Radius.zero,
                      bottom: i == family.submodes.length - 1
                          ? const Radius.circular(12)
                          : Radius.zero,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.turquoise.withValues(alpha: 0.12)
                            : null,
                        border: i < family.submodes.length - 1
                            ? Border(
                                bottom: BorderSide(
                                  color: theme.colorScheme.outlineVariant
                                      .withValues(alpha: 0.4),
                                ),
                              )
                            : null,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(option.icon,
                              style: const TextStyle(fontSize: 20)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  option.patientLabel,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: isSelected
                                        ? AppColors.turquoise
                                        : null,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '"${option.patientDescription}"',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Checkbox(
                            value: isSelected,
                            onChanged: (_) => _toggleMode(family.id, option),
                            activeColor: AppColors.turquoise,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  // ── Passo de notas ────────────────────────────────────────────────────────

  Widget _notesStep() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Quer contar algo do seu dia?',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Opcional — só se quiser dar um contexto pro seu psicólogo.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _notesController,
          decoration: const InputDecoration(
            hintText: 'Escreva aqui (opcional)',
            alignLabelWithHint: true,
          ),
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
        ),
      ],
    );
  }

  // ── Passo 7: revisão ──────────────────────────────────────────────────────

  void _editStep(int step) => setState(() {
        _step = step;
        _fromReview = true;
      });

  Widget _reviewStep() {
    final theme = Theme.of(context);
    final input = _buildInput();
    final rows = <Widget>[
      _ReviewScore(
        scale: CheckInScale.mood,
        value: _mood,
        detail: _moodEmotions.isEmpty ? null : _moodEmotions.join(' · '),
        onEdit: () => _editStep(0),
      ),
      _ReviewScore(
          scale: CheckInScale.anxiety,
          value: _anxiety,
          onEdit: () => _editStep(1)),
      _ReviewScore(
          scale: CheckInScale.energy,
          value: _energy,
          onEdit: () => _editStep(2)),
      _ReviewScore(
          scale: CheckInScale.sleep,
          value: _sleep,
          onEdit: () => _editStep(3)),
      _ReviewScore(
          scale: CheckInScale.stress,
          value: _stress,
          onEdit: () => _editStep(4)),
      _ReviewText(
        title: 'Modo',
        lines: [
          for (final m in input.selectedModes)
            m.nickname == null
                ? m.patientLabel
                : '${m.patientLabel}  "${m.nickname}"',
        ],
        onEdit: () => _editStep(5),
      ),
      _ReviewText(
        title: 'Observações',
        lines: [
          if (_notesController.text.trim().isNotEmpty)
            _notesController.text.trim(),
        ],
        onEdit: () => _editStep(6),
        last: true,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Confira antes de registrar',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Toque em um item para ajustar.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: theme.shadowColor.withValues(alpha: 0.06),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(children: rows),
        ),
      ],
    );
  }

  // ── Barra de navegação ────────────────────────────────────────────────────

  void _goBack() => setState(() {
        if (_fromReview) {
          _fromReview = false;
          _step = _kReviewStep;
        } else {
          _step -= 1;
        }
      });

  void _goNext() => setState(() {
        if (_fromReview) {
          _fromReview = false;
          _step = _kReviewStep;
        } else {
          _step += 1;
        }
      });

  Widget _navBar({required bool isLast}) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
        child: Row(
          children: [
            if (_step > 0)
              TextButton.icon(
                onPressed: _saving ? null : _goBack,
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Voltar'),
              )
            else
              TextButton(
                onPressed: _saving ? null : () => context.pop(),
                child: const Text('Agora não'),
              ),
            const Spacer(),
            FilledButton(
              onPressed: _saving
                  ? null
                  : isLast
                      ? _save
                      : _goNext,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.turquoise,
                minimumSize: const Size(150, 52),
              ),
              child: _saving
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : Text(isLast
                      ? (widget.isEdit ? 'Salvar' : 'Registrar check-in')
                      : _fromReview
                          ? 'Voltar à revisão'
                          : 'Continuar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Progresso do fluxo: um segmento por tela, o da tela atual e os anteriores
/// cheios.
class _ProgressSegments extends StatelessWidget {
  const _ProgressSegments({required this.count, required this.index});
  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Passo ${index + 1} de $count',
      child: ExcludeSemantics(
        child: Row(
          children: [
            for (var i = 0; i < count; i++) ...[
              if (i > 0) const SizedBox(width: 5),
              Expanded(
                child: AnimatedContainer(
                  duration: AppAnimations.resolve(context, AppAnimations.standard),
                  height: 5,
                  decoration: BoxDecoration(
                    color: i <= index
                        ? AppColors.turquoise
                        : AppColors.turquoise.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Linha de escala na revisão: nome, nota, barra na cor da escala e o lápis.
class _ReviewScore extends StatelessWidget {
  const _ReviewScore({
    required this.scale,
    required this.value,
    required this.onEdit,
    this.detail,
  });

  final CheckInScale scale;
  final int value;
  final String? detail;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = scaleColor(scale);
    return Container(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(scale.label,
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700)),
                    ),
                    Text('$value',
                        style: theme.textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (value / 10).clamp(0.0, 1.0),
                    minHeight: 8,
                    backgroundColor: color.withValues(alpha: 0.18),
                    color: color,
                  ),
                ),
                if (detail != null) ...[
                  const SizedBox(height: 6),
                  Text(detail!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                ],
              ],
            ),
          ),
          _PencilButton(label: 'Ajustar ${scale.label.toLowerCase()}', onTap: onEdit),
        ],
      ),
    );
  }
}

/// Linha de texto na revisão (modo, observações).
class _ReviewText extends StatelessWidget {
  const _ReviewText({
    required this.title,
    required this.lines,
    required this.onEdit,
    this.last = false,
  });

  final String title;
  final List<String> lines;
  final VoidCallback onEdit;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                if (lines.isEmpty)
                  Text('—',
                      style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant))
                else
                  for (final l in lines)
                    Text(l,
                        style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
          _PencilButton(label: 'Ajustar ${title.toLowerCase()}', onTap: onEdit),
        ],
      ),
    );
  }
}

class _PencilButton extends StatelessWidget {
  const _PencilButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: label,
      child: ExcludeSemantics(
        child: IconButton(
          onPressed: onTap,
          tooltip: label,
          icon: const Icon(Icons.edit_outlined, size: 20),
          style: IconButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
          ),
        ),
      ),
    );
  }
}
