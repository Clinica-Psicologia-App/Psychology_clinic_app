import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_animations.dart';
import '../../../core/theme/app_breakpoints.dart';
import '../../../shared/widgets/error_banner.dart';
import '../domain/library_indication.dart';
import '../domain/library_work.dart';
import '../providers/patient_library_providers.dart';
import 'widgets/library_cine_bar.dart';
import 'widgets/library_cover.dart';
import 'widgets/patient_library_view.dart';

/// Experiência do paciente numa obra indicada: antes / durante / depois de
/// assistir, com ativação 0–10 e cuidados de segurança. Tema escuro.
class PatientLibraryWorkPage extends ConsumerStatefulWidget {
  const PatientLibraryWorkPage({super.key, required this.indicationId});

  final String indicationId;

  @override
  ConsumerState<PatientLibraryWorkPage> createState() =>
      _PatientLibraryWorkPageState();
}

class _PatientLibraryWorkPageState
    extends ConsumerState<PatientLibraryWorkPage> {
  static const _bg = LibraryCine.bg;
  static const _accent = LibraryCine.teal;

  /// Cuidado depois de assistir: a partir desta ativação (decisão do Bruno).
  static const _careFrom = 7;
  static const _solidAfter = 230.0;

  final _scroll = ScrollController();
  bool _solid = false;

  /// Etapa aberta: 1 Antes, 2 Durante, 3 Depois.
  int _step = 1;

  final _answers = <int, TextEditingController>{};
  double _activation = 0;
  bool _share = false;
  bool _saving = false;
  bool _prefilled = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final solid = _scroll.offset > _solidAfter;
      if (solid != _solid) setState(() => _solid = solid);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    for (final c in _answers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _prefill(LibraryIndication ind) {
    if (_prefilled) return;
    _activation = (ind.activation ?? 0).toDouble();
    _share = ind.shareResponses;
    final saved = ind.patientResponses ?? const {};
    final questions = ind.work.patientLayer.after;
    for (var i = 0; i < questions.length; i++) {
      if (_isActivation(questions[i])) continue;
      _answers[i] =
          TextEditingController(text: (saved['q$i'] ?? '').toString());
    }
    _prefilled = true;
  }

  bool _isActivation(LibraryQuestion q) =>
      (q.fieldType ?? '').toLowerCase().contains('escala') ||
      (q.fieldType ?? '').contains('0 a 10');

  Future<void> _markStarted(LibraryIndication ind) async {
    await _update(ind, status: 'Em andamento');
  }

  Future<void> _submit(LibraryIndication ind) async {
    final responses = <String, dynamic>{};
    _answers.forEach((i, c) {
      if (c.text.trim().isNotEmpty) responses['q$i'] = c.text.trim();
    });
    await _update(
      ind,
      status: 'Assistido',
      watchedAt: DateTime.now(),
      activation: _activation.round(),
      responses: responses,
    );
  }

  Future<void> _update(
    LibraryIndication ind, {
    String? status,
    DateTime? watchedAt,
    int? activation,
    Map<String, dynamic>? responses,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(patientLibraryRepositoryProvider).updateMyIndication(
            indicationId: ind.id,
            status: status,
            watchedAt: watchedAt,
            activation: activation,
            shareResponses: _share,
            patientResponses: responses,
          );
      ref.invalidate(myLibraryIndicationsProvider);
      ref.invalidate(myLibraryContentProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(status == 'Assistido'
                ? 'Respostas enviadas. Obrigado por compartilhar.'
                : 'Tudo certo — bom filme!')),
      );
    } catch (e) {
      if (mounted) showErrorBanner(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(myLibraryIndicationsProvider);

    return Scaffold(
      backgroundColor: _bg,
      body: async.when(
        loading: () => const Center(
            child: CircularProgressIndicator(color: Colors.white54)),
        error: (e, _) => _msg('Não foi possível carregar a obra'),
        data: (list) {
          LibraryIndication? ind;
          for (final i in list) {
            if (i.id == widget.indicationId) ind = i;
          }
          if (ind == null) return _msg('Obra não encontrada');
          _prefill(ind);
          return _body(ind);
        },
      ),
    );
  }

  Widget _body(LibraryIndication ind) {
    final wide = AppBreakpoints.isWide(context);
    final w = ind.work;

    Widget bar({required bool titleOnlyWhenSolid, required bool solid}) =>
        LibraryCineBar(
          title: w.displayTitle,
          solid: solid,
          titleOnlyWhenSolid: titleOnlyWhenSolid,
        );

    if (wide) {
      // Web: capa à esquerda, etapas à direita (rola só a coluna da direita).
      return Stack(
        children: [
          Row(
            children: [
              SizedBox(width: 480, child: _hero(ind, height: null)),
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(40, 84, 56, 32),
                  children: [
                    Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: _steps(ind),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: bar(titleOnlyWhenSolid: false, solid: false),
          ),
        ],
      );
    }

    return Stack(
      children: [
        ListView(
          controller: _scroll,
          padding: EdgeInsets.zero,
          children: [
            _hero(ind, height: 350),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
              child: _steps(ind),
            ),
          ],
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: bar(titleOnlyWhenSolid: true, solid: _solid),
        ),
      ],
    );
  }

  /// Arte no topo com o título (a capa voa da lista até aqui).
  Widget _hero(LibraryIndication ind, {required double? height}) {
    final w = ind.work;
    final wide = height == null;
    Widget cover = LibraryCover(
        gradient: _gradientFor(w.id), url: w.coverUrl, art: true);
    if (AppAnimations.shouldAnimate(context)) {
      cover = Hero(tag: libraryCoverHeroTag(ind.id), child: cover);
    }
    final meta = [
      w.workType,
      if (w.year != null) '${w.year}',
      if (w.intensity != null) 'Intensidade ${w.intensity}',
    ].join(' · ');
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          cover,
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: wide ? const [0.4, 0.85] : const [0.3, 0.7, 0.98],
                colors: wide
                    ? const [Color(0x0D0A0A10), Color(0xCC0A0A10)]
                    : const [
                        Color(0x0D0A0A10),
                        Color(0xB30A0A10),
                        LibraryCine.bg,
                      ],
              ),
            ),
          ),
          Positioned(
            left: wide ? 36 : 18,
            right: wide ? 36 : 18,
            bottom: wide ? 36 : 8,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const _Chip('Indicado pelo seu psicólogo'),
                const SizedBox(height: 8),
                Text(
                  w.displayTitle,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: wide ? 40 : 30,
                    fontWeight: FontWeight.w800,
                    height: 1.08,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  meta,
                  style: const TextStyle(
                    color: LibraryCine.text2,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Seletor Antes / Durante / Depois e as três etapas recolhíveis.
  Widget _steps(LibraryIndication ind) {
    final w = ind.work;
    final layer = w.patientLayer;
    const names = [
      'Antes de assistir',
      'Enquanto assiste, observe',
      'Depois de assistir',
    ];
    const tabs = ['Antes', 'Durante', 'Depois'];
    final available = [
      true,
      layer.during.isNotEmpty,
      layer.after.isNotEmpty,
    ];

    final bodies = <Widget>[
      _beforeBody(ind),
      _duringBody(layer),
      _afterBody(ind),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _StepTab(
                  label: tabs[i],
                  selected: _step == i + 1,
                  done: _step > i + 1,
                  onTap: available[i] ? () => setState(() => _step = i + 1) : null,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < 3; i++)
          if (available[i])
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _StepCard(
                number: i + 1,
                title: names[i],
                open: _step == i + 1,
                done: _step > i + 1,
                onToggle: () => setState(() => _step = i + 1),
                child: bodies[i],
              ),
            ),
      ],
    );
  }

  Widget _beforeBody(LibraryIndication ind) {
    final w = ind.work;
    final layer = w.patientLayer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if ((layer.before ?? '').isNotEmpty)
          Text(layer.before!,
              style: const TextStyle(
                  color: Colors.white, fontSize: 14.5, height: 1.5)),
        if (w.intensity != null) ...[
          const SizedBox(height: 12),
          _ContentAlert(intensity: w.intensity!),
        ],
        const SizedBox(height: 14),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: _saving
                ? null
                : () {
                    _markStarted(ind);
                    setState(() => _step = layer.during.isNotEmpty ? 2 : 3);
                  },
            style: FilledButton.styleFrom(
              backgroundColor: _accent,
              foregroundColor: LibraryCine.bg,
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Vou assistir',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ),
        ),
      ],
    );
  }

  Widget _duringBody(LibraryPatientLayer layer) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final d in layer.during)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.remove_red_eye_outlined,
                    size: 18, color: _accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(d,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 14.5, height: 1.4)),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _afterBody(LibraryIndication ind) {
    final layer = ind.work.patientLayer;
    final care = _activation.round() >= _careFrom;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < layer.after.length; i++)
          if (!_isActivation(layer.after[i]))
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _QuestionField(
                question: layer.after[i].question,
                controller: _answers[i]!,
              ),
            ),
        const SizedBox(height: 4),
        _ActivationSlider(
          value: _activation,
          onChanged: (v) => setState(() => _activation = v),
        ),
        _Reveal(
          show: care,
          child: const Padding(
            padding: EdgeInsets.only(top: 12),
            child: _SafetyCard(),
          ),
        ),
        const SizedBox(height: 12),
        Material(
          color: LibraryCine.surface,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _share,
              onChanged: (v) => setState(() => _share = v),
              activeThumbColor: _accent,
              title: const Text(
                'Compartilhar minhas respostas com meu psicólogo',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _accent,
            foregroundColor: LibraryCine.bg,
            minimumSize: const Size.fromHeight(52),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: _saving ? null : () => _submit(ind),
          icon: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: LibraryCine.bg))
              : const Icon(Icons.check),
          label: Text(_saving ? 'Enviando…' : 'Enviar respostas',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        ),
      ],
    );
  }

  Widget _msg(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70)),
        ),
      );

  List<Color> _gradientFor(String id) {
    const palette = <List<Color>>[
      [Color(0xFF3B2F8F), Color(0xFF11808F)],
      [Color(0xFF7A2E5D), Color(0xFF2B1030)],
      [Color(0xFF1F6FEB), Color(0xFF0B2A5B)],
      [Color(0xFFB5462A), Color(0xFF3A150C)],
      [Color(0xFF2E7D57), Color(0xFF0F2E22)],
    ];
    return palette[id.hashCode.abs() % palette.length];
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0x990A0A10),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: LibraryCine.teal.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lightbulb_outline,
                size: 13, color: LibraryCine.tealText),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text.toUpperCase(),
                style: const TextStyle(
                  color: LibraryCine.tealText,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
        ),
      );
}

/// Aba do seletor Antes / Durante / Depois (a aberta fica branca).
class _StepTab extends StatelessWidget {
  const _StepTab({
    required this.label,
    required this.selected,
    required this.done,
    this.onTap,
  });

  final String label;
  final bool selected;
  final bool done;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? LibraryCine.bg : Colors.white;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? Colors.white : LibraryCine.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
              color: selected ? Colors.white : const Color(0x42FFFFFF)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (done) ...[
                    Icon(Icons.check, size: 16, color: fg),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Etapa recolhível: número (ou check), título e seta que gira.
class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.number,
    required this.title,
    required this.open,
    required this.done,
    required this.onToggle,
    required this.child,
  });

  final int number;
  final String title;
  final bool open;
  final bool done;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fast = AppAnimations.resolve(context, AppAnimations.block);
    return Container(
      decoration: BoxDecoration(
        color: LibraryCine.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
            color: open ? const Color(0x38FFFFFF) : const Color(0x1AFFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            label: title,
            excludeSemantics: true,
            onTap: onToggle,
            child: InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(18),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: done
                              ? LibraryCine.teal
                              : const Color(0xFF7B7FF0),
                        ),
                        child: done
                            ? const Icon(Icons.check,
                                size: 16, color: LibraryCine.bg)
                            : Text('$number',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(title,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w800)),
                      ),
                      AnimatedRotation(
                        turns: open ? 0.5 : 0,
                        duration: fast,
                        child: const Icon(Icons.keyboard_arrow_down_rounded,
                            color: LibraryCine.text2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          _Reveal(
            show: open,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// Mostra/esconde com altura animada (sem animação com reduzir movimento).
class _Reveal extends StatelessWidget {
  const _Reveal({required this.show, required this.child});

  final bool show;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final content = show ? child : const SizedBox(width: double.infinity);
    if (!AppAnimations.shouldAnimate(context)) return content;
    return AnimatedSize(
      duration: AppAnimations.block,
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: content,
    );
  }
}

class _ContentAlert extends StatelessWidget {
  const _ContentAlert({required this.intensity});
  final String intensity;

  @override
  Widget build(BuildContext context) {
    final high = intensity.toLowerCase() == 'alta';
    final color = high ? const Color(0xFFE8A33D) : Colors.white54;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              high
                  ? 'Esta obra tem intensidade alta e pode trazer cenas fortes. '
                      'Assista com cuidado e pause se precisar.'
                  : 'Intensidade $intensity. Assista no seu ritmo e pause se '
                      'perceber ativação emocional.',
              style: const TextStyle(color: Colors.white70, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuestionField extends StatelessWidget {
  const _QuestionField({required this.question, required this.controller});
  final String question;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(question,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          minLines: 2,
          maxLines: 5,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'Sua resposta…',
            hintStyle: const TextStyle(color: Colors.white38),
            filled: true,
            fillColor: const Color(0xFF0F0F16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0x42FFFFFF)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0x42FFFFFF)),
            ),
          ),
        ),
      ],
    );
  }
}

class _ActivationSlider extends StatelessWidget {
  const _ActivationSlider({required this.value, required this.onChanged});
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Qual foi a intensidade da ativação emocional?',
            style:
                TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        Row(
          children: [
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 6,
                  inactiveTrackColor: const Color(0xFF3A3D4A),
                ),
                child: Slider(
                  value: value,
                  min: 0,
                  max: 10,
                  divisions: 10,
                  activeColor: LibraryCine.teal,
                  label: '${value.round()}',
                  onChanged: onChanged,
                ),
              ),
            ),
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF0F2A2A),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('${value.round()}',
                  style: const TextStyle(
                      color: LibraryCine.teal,
                      fontWeight: FontWeight.w800,
                      fontSize: 20)),
            ),
          ],
        ),
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('0 nenhuma',
                style: TextStyle(color: LibraryCine.text3, fontSize: 12)),
            Padding(
              padding: EdgeInsets.only(right: 56),
              child: Text('10 muito intensa',
                  style: TextStyle(color: LibraryCine.text3, fontSize: 12)),
            ),
          ],
        ),
      ],
    );
  }
}

class _SafetyCard extends StatelessWidget {
  const _SafetyCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFE0519A).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: const Color(0xFFE0519A).withValues(alpha: 0.45)),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.favorite, size: 18, color: Color(0xFFE0519A)),
              SizedBox(width: 8),
              Expanded(
                child: Text('Percebi que mexeu bastante com você',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          SizedBox(height: 6),
          Text(
            'Tudo bem sentir. Respire com calma, faça uma pausa se precisar e '
            'lembre do recurso de regulação que você combinou com seu psicólogo. '
            'Se quiser, avise seu psicólogo.',
            style:
                TextStyle(color: Colors.white70, height: 1.4, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}
