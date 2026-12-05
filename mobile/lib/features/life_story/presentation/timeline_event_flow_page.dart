import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/error_mapper.dart';
import '../../../core/theme/app_animations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/leave_guard.dart';
import '../../../shared/widgets/relationship_role_picker.dart';
import '../../timeline_line/presentation/timeline_look.dart';
import '../../timeline_line/presentation/timeline_sheet.dart';
import '../domain/life_story_enums.dart';
import '../domain/life_timeline_age.dart';
import '../domain/life_timeline_event.dart';
import '../domain/timeline_person.dart';
import '../providers/life_story_providers.dart';
import 'widgets/flow_ui.dart' show FlowHeader;
import '../../../shared/widgets/brand_loading.dart';

/// Fluxo em etapas para registrar ou editar um acontecimento, em tela própria.
class TimelineEventFlowPage extends StatelessWidget {
  const TimelineEventFlowPage({super.key, this.event});

  /// Evento existente a editar; `null` = criar novo.
  final LifeTimelineEvent? event;

  @override
  Widget build(BuildContext context) =>
      TimelineLook(child: TimelineEventFlow(event: event));
}

/// Os passos em folha sobre a linha. `true` = gravou.
Future<bool> showLifeEventForm(
  BuildContext context, {
  LifeTimelineEvent? event,
  LifeChapter? initialChapter,
}) async {
  final saved = await showTimelineSheet<bool>(
    context,
    (_) => TimelineEventFlow(
      event: event,
      initialChapter: initialChapter,
      inSheet: true,
    ),
  );
  return saved ?? false;
}

/// Quando [event] é passado, entra em modo de edição: pré-preenche todos os
/// campos e chama [updateTimelineEventProvider] ao salvar.
class TimelineEventFlow extends ConsumerStatefulWidget {
  const TimelineEventFlow({
    super.key,
    this.event,
    this.initialChapter,
    this.inSheet = false,
  });

  final LifeTimelineEvent? event;

  /// Período já marcado quando se toca num marco da linha.
  final LifeChapter? initialChapter;
  final bool inSheet;

  @override
  ConsumerState<TimelineEventFlow> createState() => _TimelineEventFlowState();
}

class _TimelineEventFlowState extends ConsumerState<TimelineEventFlow> {
  static const _stepCountCreate = 5;
  static const _stepCountEdit = 4; // pula etapa "Quem"
  int _step = 0;
  bool _busy = false;

  bool get _isEditing => widget.event != null;
  int get _stepCount => _isEditing ? _stepCountEdit : _stepCountCreate;

  // Etapa 1 — quando
  LifeChapter? _chapter;
  final _ageController = TextEditingController();
  final _ageEndController = TextEditingController();
  bool _dontRememberAge = false;

  int? get _ageStart => int.tryParse(_ageController.text.trim());
  int? get _ageEnd => int.tryParse(_ageEndController.text.trim());

  /// Hoje e "não consigo localizar" não têm idade a informar.
  bool get _chapterNeedsAge =>
      _chapter != LifeChapter.today && _chapter != LifeChapter.cannotLocate;

  String? get _ageError =>
      LifeAgeSpan.validate(start: _ageStart, end: _ageEnd);

  // Etapa 2 — o quê
  final _descriptionController = TextEditingController();
  final _titleController = TextEditingController();

  // Etapa 3 — quem
  final Set<String> _selectedPeople = {};

  // Etapa 4 — como se sentiu
  final Set<TimelineEmotion> _emotions = {};
  final _emotionOtherController = TextEditingController();
  bool _emotionOtherOn = false;
  double _impact = 5;

  @override
  void initState() {
    super.initState();
    final e = widget.event;
    if (e == null) {
      _chapter = widget.initialChapter;
      _baseline = _snapshot();
      return;
    }
    _chapter = e.lifeChapter;
    _dontRememberAge = e.agePrecision == AgePrecision.approximate;
    if (!_dontRememberAge) {
      final start = e.ageFrom ?? e.ageAtEvent;
      if (start != null) _ageController.text = start.toString();
      if (e.ageTo != null) _ageEndController.text = e.ageTo.toString();
    }
    _titleController.text = e.title;
    _descriptionController.text = e.description ?? '';
    _selectedPeople.addAll(e.peopleIds);
    _emotions.addAll(e.emotions);
    if (e.emotionOther != null) {
      _emotionOtherOn = true;
      _emotionOtherController.text = e.emotionOther!;
    }
    _impact = (e.emotionalImpact ?? 5).toDouble();
    _baseline = _snapshot();
  }

  String? _error;

  /// Retrato do que foi aberto: diferente disso, há algo a perder.
  String? _baseline;

  String _snapshot() => [
        _chapter?.name,
        _ageController.text.trim(),
        _ageEndController.text.trim(),
        _dontRememberAge,
        _titleController.text.trim(),
        _descriptionController.text.trim(),
        ([..._selectedPeople]..sort()).join(','),
        ([for (final e in _emotions) e.name]..sort()).join(','),
        _emotionOtherOn,
        _emotionOtherController.text.trim(),
        _impact.round(),
      ].join('\u0001');

  bool get _dirty => _baseline != null && _snapshot() != _baseline;

  Future<bool> _confirmLeave() async {
    if (_busy) return false;
    if (!_dirty) return true;
    return confirmTimelineDiscard(context);
  }

  TimelinePalette get _p => TimelinePalette.of(context);

  @override
  void dispose() {
    _ageController.dispose();
    _ageEndController.dispose();
    _descriptionController.dispose();
    _titleController.dispose();
    _emotionOtherController.dispose();
    super.dispose();
  }

  /// Idade inicial obrigatória, salvo "não lembro exatamente" ou um período
  /// sem idade (hoje / não consigo localizar).
  bool get _whenValid {
    if (_ageError != null) return false;
    final needsAge = _chapterNeedsAge && !_dontRememberAge;
    return needsAge
        ? _ageStart != null
        : (_chapter != null || _dontRememberAge);
  }

  bool get _canAdvance {
    switch (_step) {
      case 0:
        return _whenValid;
      case 1:
        return _titleController.text.trim().isNotEmpty;
      default:
        return true; // etapas 2, 3 e revisão são opcionais para avançar
    }
  }

  void _goTo(int step) {
    FocusScope.of(context).unfocus();
    setState(() {
      _step = step;
      _error = null;
    });
  }

  void _next() {
    if (_step < _stepCount - 1) _goTo(_step + 1);
  }

  void _back() {
    if (_step > 0) _goTo(_step - 1);
  }

  /// "Salvar" em qualquer passo: faltando o título, leva ao passo dele.
  void _saveFromStep() {
    if (!_whenValid) {
      _goTo(0);
    } else if (_titleController.text.trim().isEmpty) {
      _goTo(1);
    } else {
      _save();
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final hasAge = !_dontRememberAge && _chapterNeedsAge;
    final age = hasAge ? _ageStart : null;
    final span = LifeAgeSpan(start: age, end: hasAge ? _ageEnd : null);
    final orig = widget.event;
    final updated = LifeTimelineEvent(
      id: orig?.id ?? '',
      patientId: orig?.patientId ?? '',
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      lifeChapter: _chapter,
      ageAtEvent: age,
      agePrecision: _dontRememberAge
          ? AgePrecision.approximate
          : (age != null ? AgePrecision.exact : null),
      // Faixa só quando a idade final é maior que a inicial; senão é ponto.
      ageFrom: span.isRange ? age : null,
      ageTo: span.isRange ? span.end : null,
      emotions: _emotions.toList(),
      emotionOther:
          _emotionOtherOn && _emotionOtherController.text.trim().isNotEmpty
              ? _emotionOtherController.text.trim()
              : null,
      emotionalImpact: _impact.round(),
      // campos de "aprofundar" preservados no modo de edição
      eventRecurrence: orig?.eventRecurrence,
      categories: orig?.categories ?? const [],
      needs: orig?.needs ?? const [],
      needOther: orig?.needOther,
      needWasMet: orig?.needWasMet,
      meaning: orig?.meaning,
      presentInfluence: orig?.presentInfluence,
      stillInfluences: orig?.stillInfluences,
      presentAreas: orig?.presentAreas ?? const [],
      // chaves de outro vocabulário (psicóloga): nunca apagar
      unknownNeedKeys: orig?.unknownNeedKeys ?? const [],
      unknownPresentAreaKeys: orig?.unknownPresentAreaKeys ?? const [],
      unknownCategoryKeys: orig?.unknownCategoryKeys ?? const [],
      // emoções: a tela as edita; só as desconhecidas são mantidas
      unknownEmotionKeys: orig?.unknownEmotionKeys ?? const [],
    );
    try {
      if (_isEditing) {
        await ref.read(updateTimelineEventProvider.notifier).submit(
              eventId: orig!.id,
              event: updated,
            );
      } else {
        await ref.read(createTimelineEventProvider.notifier).submit(
              event: updated,
              personIds: _selectedPeople.toList(),
            );
      }
      if (!mounted) return;
      // Os providers guardam a falha no estado em vez de lançar.
      final result = ref.read(_isEditing
          ? updateTimelineEventProvider
          : createTimelineEventProvider);
      if (result.hasError) throw result.error!;
      _baseline = null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEditing
              ? 'Momento atualizado.'
              : 'Este momento foi adicionado à sua história.'),
        ),
      );
      if (widget.inSheet) {
        Navigator.of(context).pop(true);
      } else {
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is AppException
            ? userMessageFor(e)
            : 'Ocorreu um erro. Tente novamente.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = _isEditing ? 'Editar momento' : 'Minha História';
    final back = _step == 0 || _busy ? null : _back;

    final Widget screen = widget.inSheet
        ? TimelineSheetFrame(
            title: title,
            step: _step,
            stepCount: _stepCount,
            onBack: back,
            scrollKey: ValueKey('life-scroll-$_step'),
            body: _buildStep(theme),
            footer: _buildNav(),
          )
        : Scaffold(
            backgroundColor: _p.page,
            body: Column(
              children: [
                FlowHeader(
                  title: title,
                  step: _step,
                  stepCount: _stepCount,
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    key: ValueKey('life-scroll-$_step'),
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                    child: _buildStep(theme),
                  ),
                ),
                Container(
                  color: _p.sheet,
                  padding: EdgeInsets.fromLTRB(
                      16, 10, 16, 16 + MediaQuery.paddingOf(context).bottom),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (back != null)
                        IconButton(
                          tooltip: 'Voltar',
                          onPressed: back,
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                      Expanded(child: _buildNav()),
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
        canPop: !_dirty && !_busy,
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

  Widget _buildStep(ThemeData theme) {
    final Widget child;
    if (_isEditing) {
      child = switch (_step) {
        0 => _stepWhen(theme),
        1 => _stepWhat(theme),
        2 => _stepFelt(theme),
        _ => _stepReview(theme),
      };
    } else {
      child = switch (_step) {
        0 => _stepWhen(theme),
        1 => _stepWhat(theme),
        2 => _stepWho(theme),
        3 => _stepFelt(theme),
        _ => _stepReview(theme),
      };
    }
    return AnimatedSwitcher(
      duration: AppAnimations.resolve(context, AppAnimations.section),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, if (current != null) current],
      ),
      child: KeyedSubtree(
        key: ValueKey('life-step-$_step'),
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }

  // ── Etapa 1 · Quando (§4) ────────────────────────────────────────────────
  Widget _stepWhen(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_chapterNeedsAge) _ageSection(),
        _question('Em qual período da sua vida aconteceu?'),
        _hint('Comece pela lembrança que vier primeiro.'),
        // Card largo para Nascimento
        _phaseCard(LifeChapter.birth),
        const SizedBox(height: 8),
        // Grade 2×2 para os quatro capítulos principais
        _phaseRow(LifeChapter.earlyYears, LifeChapter.childhood),
        const SizedBox(height: 8),
        _phaseRow(LifeChapter.adolescence, LifeChapter.adulthood),
        const SizedBox(height: 8),
        // Cards de largura total para as opções especiais
        _phaseCard(LifeChapter.today),
        const SizedBox(height: 6),
        _phaseCard(LifeChapter.cannotLocate),
      ],
    );
  }

  /// Idade no topo da etapa: inicial (obrigatória) e final (opcional). Sem
  /// campo de meses — durações menores que um ano vão na descrição.
  Widget _ageSection() {
    final error = _ageError;
    Widget field(TextEditingController c, String hint) => Expanded(
          child: TextField(
            controller: c,
            enabled: !_dontRememberAge,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            onChanged: (_) => setState(() {}),
            decoration: _fieldDecoration(hint: hint),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _question('Com que idade isso aconteceu?'),
        _hint('Se durou mais de um ano, informe também a idade final. '
            'Se durou menos de um ano, conte na descrição.'),
        Opacity(
          opacity: _dontRememberAge ? 0.4 : 1,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              field(_ageController, 'Idade inicial'),
              const SizedBox(width: 10),
              field(_ageEndController, 'Idade final (opcional)'),
            ],
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(error,
              style: TextStyle(
                  fontSize: 12.5, color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 10),
        Semantics(
          button: true,
          selected: _dontRememberAge,
          child: InkWell(
            onTap: () => setState(() {
              _dontRememberAge = !_dontRememberAge;
              if (_dontRememberAge) {
                _ageController.clear();
                _ageEndController.clear();
              }
            }),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Icon(
                    _dontRememberAge
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: _dontRememberAge ? _p.accent : _p.ink2,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text('Não lembro exatamente',
                        style: TextStyle(fontSize: 13.5, color: _p.ink)),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _phaseRow(LifeChapter a, LifeChapter b) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _phaseCard(a)),
            const SizedBox(width: 8),
            Expanded(child: _phaseCard(b)),
          ],
        ),
      );

  /// Um período para escolher: nome e faixa, sem desenho.
  Widget _phaseCard(LifeChapter chapter) {
    final range = _chapterRangeHint(chapter);
    final selected = _chapter == chapter;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: selected ? _p.accent : _p.fieldBorder),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        key: ValueKey('life-chapter-${chapter.name}'),
        color: selected ? _p.accent : _p.field,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: () => setState(() => _chapter = selected ? null : chapter),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(chapter.label,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? _p.onAccent : _p.ink)),
                if (range.isNotEmpty)
                  Text(range,
                      style: TextStyle(
                          fontSize: 12,
                          color: selected ? _p.onAccent : _p.ink2)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _chapterRangeHint(LifeChapter chapter) => switch (chapter) {
        LifeChapter.birth => 'Ao nascer',
        LifeChapter.earlyYears => '0 a 6 anos',
        LifeChapter.childhood => '7 a 11 anos',
        LifeChapter.adolescence => '12 a 17 anos',
        LifeChapter.adulthood => '18 anos ou mais',
        LifeChapter.today => 'O que está acontecendo agora',
        LifeChapter.cannotLocate => '',
      };

  // ── Etapa 2 · O quê (§5) ─────────────────────────────────────────────────
  Widget _stepWhat(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _question('O que aconteceu nessa época?'),
        _hint('Descreva do jeito que lembrar — sem pressa.'),
        // Título primeiro — é o que aparece na linha do tempo
        _label('Como você chamaria esse momento?'),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('life-title'),
          controller: _titleController,
          onChanged: (_) => setState(() {}),
          decoration: _fieldDecoration(hint: 'Ex.: Separação dos meus pais'),
        ),
        const SizedBox(height: 4),
        Text(
          'Este será o nome exibido na sua linha do tempo.',
          style: TextStyle(fontSize: 12, color: _p.ink2),
        ),
        const SizedBox(height: 20),
        _label('Conte o que aconteceu'),
        const SizedBox(height: 6),
        TextField(
          controller: _descriptionController,
          onChanged: (_) => setState(() {}),
          maxLines: 4,
          decoration: _fieldDecoration(
            hint: 'Ex.: meus pais se separaram; mudei de cidade; '
                'nasceu minha irmã; sofri bullying; entrei na faculdade...',
          ),
        ),
      ],
    );
  }

  // ── Etapa 3 · Quem (§8) ──────────────────────────────────────────────────
  Widget _stepWho(ThemeData theme) {
    final peopleAsync = ref.watch(myTimelinePeopleProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _question('Quem estava envolvido?'),
        _hint('Opcional — selecione quem fez parte desse momento.'),
        peopleAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: BrandLoader(),
          ),
          error: (e, _) => _hint('Não foi possível carregar as pessoas.'),
          data: (people) => Column(
            children: [
              for (final p in people) _personTile(p),
            ],
          ),
        ),
        const SizedBox(height: 4),
        InkWell(
          onTap: _openAddPerson,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: _p.panel,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.add, size: 16, color: _p.accent),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text('Adicionar outra pessoa',
                      style: TextStyle(
                          fontSize: 13.5,
                          color: _p.accent,
                          fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _personTile(TimelinePerson p) {
    final selected = _selectedPeople.contains(p.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => setState(() {
          selected ? _selectedPeople.remove(p.id) : _selectedPeople.add(p.id);
        }),
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? _p.panel : _p.field,
            border: Border.all(
              color: selected ? _p.accent : _p.fieldBorder,
              width: selected ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: selected ? _p.accent : _p.card,
                child: Text(p.initials,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selected ? _p.onAccent : _p.ink)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.fullName,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: _p.ink)),
                    if (p.role != null)
                      Text(p.role!.label,
                          style: TextStyle(fontSize: 12, color: _p.ink2)),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                color: selected ? _p.accent : _p.ink2,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAddPerson() async {
    final created = await showModalBottomSheet<TimelinePerson>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      // O seletor de parentesco é de tema claro: a folha dele fica clara.
      builder: (_) =>
          Theme(data: AppTheme.light, child: const _AddPersonSheet()),
    );
    if (created != null && mounted) {
      setState(() => _selectedPeople.add(created.id));
    }
  }

  // ── Etapa 4 · Como se sentiu (§9) ────────────────────────────────────────
  Widget _stepFelt(ThemeData theme) {
    final selectedCount = _emotions.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _question('Como você se sentiu?'),
        _hint('Selecione até três emoções.'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in kTimelineEmotionsInOrder)
              _choiceChip(
                label: e.label,
                selected: _emotions.contains(e),
                onTap: () => setState(() {
                  if (_emotions.contains(e)) {
                    _emotions.remove(e);
                  } else if (selectedCount < 3) {
                    _emotions.add(e);
                  }
                }),
              ),
            _choiceChip(
              label: 'Outro',
              selected: _emotionOtherOn,
              onTap: () => setState(() => _emotionOtherOn = !_emotionOtherOn),
            ),
          ],
        ),
        if (_emotionOtherOn) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _emotionOtherController,
            onChanged: (_) => setState(() {}),
            decoration:
                _fieldDecoration(hint: 'Como você chamaria esse sentimento?'),
          ),
        ],
        const SizedBox(height: 28),
        _label('O quanto isso marcou você?'),
        const SizedBox(height: 14),
        // Valor de impacto em destaque
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: _p.field,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _p.accent),
              ),
              child: Center(
                child: Text(
                  '${_impact.round()}',
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: _p.ink),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child:
                  Text('/10', style: TextStyle(fontSize: 13, color: _p.ink2)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: _p.accent,
            inactiveTrackColor: _p.border,
            thumbColor: _p.accent,
            overlayColor: _p.accent.withValues(alpha: .15),
            trackHeight: 5,
          ),
          child: Slider(
            value: _impact,
            min: 0,
            max: 10,
            divisions: 10,
            onChanged: (v) => setState(() => _impact = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Expanded(
                child: Text('Quase nada',
                    style: TextStyle(fontSize: 12, color: _p.ink2)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Marcou profundamente',
                    textAlign: TextAlign.end,
                    style: TextStyle(fontSize: 12, color: _p.ink2)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Revisão / salvar (§13) ───────────────────────────────────────────────
  Widget _stepReview(ThemeData theme) {
    final accentColor = _p.border;
    final bgColor = _p.panel;
    final textColor = _p.ink;

    final ageText = _dontRememberAge
        ? 'Idade aproximada'
        : (!_chapterNeedsAge
            ? ''
            : (LifeAgeSpan(start: _ageStart, end: _ageEnd).label ??
                _chapter?.label ??
                ''));
    final chapterLabel = _chapter?.label ?? '';
    final headerLabel = [
      if (chapterLabel.isNotEmpty) chapterLabel,
      if (ageText.isNotEmpty && ageText != chapterLabel) ageText,
    ].join(' · ');

    final emo = [
      ..._emotions.map((e) => e.label),
      if (_emotionOtherOn && _emotionOtherController.text.trim().isNotEmpty)
        _emotionOtherController.text.trim(),
    ].join(' · ');

    final titleText = _titleController.text.trim().isEmpty
        ? 'Sem título'
        : _titleController.text.trim();
    final desc = _descriptionController.text.trim();
    final hasDesc = desc.isNotEmpty;
    final hasEmo = emo.isNotEmpty;
    final hasPeople = _selectedPeople.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _question('Tudo certo com esse momento?'),
        _hint('Revise antes de adicionar à sua história.'),
        // Card de revisão com header colorido (cor do capítulo)
        Container(
          decoration: BoxDecoration(
            color: _p.field,
            border: Border.all(color: _p.fieldBorder),
            borderRadius: BorderRadius.circular(14),
          ),
          clipBehavior: Clip.hardEdge,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header colorido
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                color: bgColor,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (headerLabel.isNotEmpty)
                      Text(headerLabel,
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: textColor,
                              letterSpacing: .3)),
                    const SizedBox(height: 3),
                    Text(titleText,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: textColor)),
                  ],
                ),
              ),
              // Divisor
              Divider(height: 1, color: accentColor),
              // Linhas de detalhe
              if (hasDesc) _reviewRow(Icons.notes_rounded, 'Descrição', desc),
              if (hasEmo) _reviewRow(Icons.sentiment_satisfied_alt_outlined, 'Emoções', emo),
              if (hasPeople)
                _reviewRow(Icons.people_outline, 'Pessoas',
                    '${_selectedPeople.length} pessoa${_selectedPeople.length > 1 ? 's' : ''}'),
              _reviewRow(Icons.bar_chart_rounded, 'Impacto',
                  '${_impact.round()} de 10'),
              if (!hasDesc && !hasEmo && !hasPeople)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Text('Apenas o período e o título foram registrados.',
                      style: TextStyle(fontSize: 12.5, color: _p.ink2)),
                ),
            ],
          ),
        ),
        if (!_isEditing) ...[
          const SizedBox(height: 10),
          Center(
            child: Text('Você pode editar depois tocando no evento.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: _p.ink2)),
          ),
        ],
      ],
    );
  }

  Widget _reviewRow(IconData icon, String label, String value) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: _p.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: _p.ink2),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _p.accent,
                        letterSpacing: .4)),
                const SizedBox(height: 1),
                Text(value,
                    style: TextStyle(fontSize: 13.5, color: _p.ink)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Navegação inferior ───────────────────────────────────────────────────
  Widget _buildNav() {
    final isLast = _step == _stepCount - 1;
    final hasTitle = _titleController.text.trim().isNotEmpty;
    const spinner = SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!,
                  style:
                      TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ),
        if (isLast)
          FilledButton(
            key: const ValueKey('life-flow-finish'),
            onPressed: hasTitle && !_busy ? _save : null,
            child: _busy
                ? spinner
                : Text(
                    _isEditing
                        ? 'Salvar alterações'
                        : 'Adicionar à minha história',
                    textAlign: TextAlign.center,
                  ),
          )
        else
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('life-flow-save'),
                  onPressed: _canAdvance && !_busy ? _saveFromStep : null,
                  child: _busy ? spinner : const Text('Salvar'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  key: const ValueKey('life-flow-next'),
                  onPressed: _canAdvance && !_busy ? _next : null,
                  child: const Text('Avançar'),
                ),
              ),
            ],
          ),
      ],
    );
  }

  // ── Helpers de UI ────────────────────────────────────────────────────────
  Widget _question(String text) => Text(
        text,
        style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: _p.ink,
            height: 1.3),
      );

  Widget _label(String text) => Text(text,
      style: TextStyle(
          fontSize: 13.5, fontWeight: FontWeight.w700, color: _p.ink));

  Widget _hint(String text) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 14),
        child: Text(text,
            style: TextStyle(fontSize: 13, color: _p.ink2, height: 1.4)),
      );

  Widget _choiceChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final shape = StadiumBorder(
      side: BorderSide(color: selected ? _p.accent : _p.fieldBorder),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? _p.accent : _p.field,
        shape: shape,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(label,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: selected ? _p.onAccent : _p.ink,
                    fontWeight: FontWeight.w700,
                  )),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration({required String hint}) =>
      InputDecoration(hintText: hint);
}

/// Folha "Adicionar pessoa" (§8): nome + parentesco. Sem perguntas de vínculo
/// — isso pertence ao Genograma.
class _AddPersonSheet extends ConsumerStatefulWidget {
  const _AddPersonSheet();

  @override
  ConsumerState<_AddPersonSheet> createState() => _AddPersonSheetState();
}

class _AddPersonSheetState extends ConsumerState<_AddPersonSheet> {
  final _nameController = TextEditingController();
  RelationshipRole? _role;
  bool _busy = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final person = await ref.read(createPersonProvider.notifier).submit(
            fullName: name,
            role: _role,
          );
      if (mounted) Navigator.of(context).pop(person);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showErrorBanner(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 18, 18, 18 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Quem é essa pessoa?',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.navy)),
          const SizedBox(height: 16),
          const Text('Nome',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          TextField(
            controller: _nameController,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              filled: true,
              fillColor: const Color(0xFFF7F9FC),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.border),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Essa pessoa é seu/sua...',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          // Mesmo seletor agrupado de "Minha Família" e do genograma.
          RelationshipRolePicker(
            selected: _role,
            onChanged: (r) => setState(() => _role = r),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _nameController.text.trim().isNotEmpty && !_busy
                ? _save
                : null,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.turquoise,
              minimumSize: const Size.fromHeight(48),
            ),
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Text('Adicionar'),
          ),
        ],
      ),
    );
  }
}
