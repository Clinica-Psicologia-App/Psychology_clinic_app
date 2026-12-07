import 'package:flutter/material.dart';
import '../../../core/theme/app_breakpoints.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/async_state_body.dart';
import '../../../shared/widgets/brand_loading.dart';
import '../../daily_monitors/providers/daily_monitors_providers.dart';
import '../../life_story/domain/life_timeline_age.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';
import '../../patients/providers/patients_providers.dart';
import '../../profile/domain/profile_role.dart';
import '../../timeline_line/presentation/horizontal_timeline.dart';
import '../../timeline_line/presentation/timeline_look.dart';
import '../domain/patient_timeline_event.dart';
import '../providers/patient_timeline_providers.dart';
import 'widgets/psy_event_sheets.dart';

class PatientTimelinePage extends ConsumerWidget {
  const PatientTimelinePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listAsync = ref.watch(myPatientTimelineProvider);
    final patientIdAsync = ref.watch(myPatientIdProvider);

    // O vazio é tratado dentro de _TimelineView (linha + botão "Novo evento"
    // + mensagem); o registro evita o atalho de lista vazia do
    // AsyncStateBody, que esconderia o botão.
    Widget body(String patientId) =>
        AsyncStateBody<(List<PatientTimelineEvent>,)>(
          asyncValue: listAsync.whenData((e) => (e,)),
          onRetry: () => ref.read(myPatientTimelineProvider.notifier).refresh(),
          emptyMessage: '',
          emptyIcon: Icons.timeline_outlined,
          dataBuilder: (data) => _TimelineView(
            role: ProfileRole.patient,
            patientId: patientId,
            events: data.$1,
            emptyMessage:
                'Nenhum evento na linha do tempo. Registre marcos da sua história ou do processo terapêutico.',
            title: 'Sua linha do tempo',
            reload: () async {
              ref.invalidate(myPatientTimelineProvider);
              await ref.read(myPatientTimelineProvider.future);
            },
          ),
        );

    return TimelineLook(
      child: patientIdAsync.when(
        loading: () => const PatientHeaderState(
          title: 'Linha do Tempo',
          wide: AppCanopyScaffold(body: Center(child: BrandLoader())),
          body: Center(child: BrandLoader()),
        ),
        error: (_, __) => const PatientHeaderState(
          title: 'Linha do Tempo',
          wide: AppScaffold(
            title: 'Linha do Tempo',
            accent: AppColors.cyan,
            body: Center(child: Text('Erro ao identificar paciente.')),
          ),
          body: Center(child: Text('Erro ao identificar paciente.')),
        ),
        data: (patientId) => AppCanopyScaffold(
          body: AppHeaderScroll(
            header: PatientContextHeader(
              patientId: patientId,
              pageTitle: 'Linha do Tempo',
              role: ProfileRole.patient,
            ),
            body: body(patientId),
          ),
        ),
      ),
    );
  }
}

class StaffPatientTimelinePage extends ConsumerWidget {
  const StaffPatientTimelinePage({
    super.key,
    required this.role,
    required this.patientId,
  });

  final ProfileRole role;
  final String patientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctx = StaffPatientTimelineContext(role: role, patientId: patientId);
    final listAsync = ref.watch(staffPatientTimelineProvider(ctx));

    Future<void> reload() async {
      ref.invalidate(staffPatientTimelineProvider(ctx));
      await ref.read(staffPatientTimelineProvider(ctx).future);
    }

    return TimelineLook(
      child: AppCanopyScaffold(
        body: AppHeaderScroll(
          header: PatientContextHeader(
            patientId: patientId,
            pageTitle: 'Linha do Tempo',
            role: role,
          ),
          body: AsyncStateBody<(List<PatientTimelineEvent>,)>(
            asyncValue: listAsync.whenData((e) => (e,)),
            onRetry: () => ref.invalidate(staffPatientTimelineProvider(ctx)),
            emptyMessage: '',
            emptyIcon: Icons.timeline_outlined,
            dataBuilder: (data) => _TimelineView(
              role: role,
              patientId: patientId,
              events: data.$1,
              emptyMessage: 'Nenhum evento registrado para este paciente.',
              title: 'Linha do tempo clínica',
              reload: reload,
            ),
          ),
        ),
      ),
    );
  }
}

/// Idade na época: a informada ou, com data e nascimento, a calculada.
int? _ageOf(PatientTimelineEvent event, DateTime? birth) {
  if (event.ageAtEvent != null) return event.ageAtEvent;
  final date = event.eventDate;
  if (date == null || birth == null) return null;
  var age = date.year - birth.year;
  if (date.month < birth.month ||
      (date.month == birth.month && date.day < birth.day)) {
    age--;
  }
  return age < 0 ? null : age;
}

/// O que vai em cima do título no ponto. Ano só com a data de nascimento da
/// ficha; sem idade, vale o rótulo de data de sempre.
String timelineWhen(PatientTimelineEvent event, DateTime? birth) {
  final age = _ageOf(event, birth);
  if (age == null) return event.dateLabel;
  final label = LifeAgeSpan(start: age, end: event.ageTo).label!;
  if (birth == null) return label;
  return '$label · ${event.eventDate?.year ?? birth.year + age}';
}

const _chapterMarks = {
  'birth': 'Nascimento',
  'early_years': 'Primeiros anos',
  'childhood': 'Infância',
  'adolescence': 'Adolescência',
  'adulthood': 'Vida adulta',
  'maturity': 'Maturidade',
  'today': 'Hoje',
  'cannot_locate': 'Não consigo localizar exatamente',
};

const _unplaced = 'Não informado';

/// Em que marco o acontecimento aparece: a etapa gravada ou o capítulo.
/// Nada some da linha: sem nenhum dos dois, vai para "Não informado".
String timelineMarkOf(PatientTimelineEvent event) {
  final stage = event.periodLabel?.trim();
  if (stage != null && _chapterMarks.containsValue(stage)) return stage;
  if (stage == 'Momento atual') return 'Hoje';
  return _chapterMarks[event.lifeChapter] ?? _unplaced;
}

/// Marcos da linha: as 4 etapas do formulário sempre; os demais só quando já
/// há acontecimento neles; Nascimento e Hoje como começo e fim.
List<TimelineMark> staffTimelineMarks(
  List<PatientTimelineEvent> events, {
  DateTime? birth,
  required DateTime today,
}) {
  final ordered = [...events]..sort((a, b) {
      const last = 1000;
      var by =
          (_ageOf(a, birth) ?? last).compareTo(_ageOf(b, birth) ?? last);
      if (by != 0) return by;
      final far = DateTime(9999);
      by = (a.eventDate ?? far).compareTo(b.eventDate ?? far);
      return by != 0 ? by : a.createdAt.compareTo(b.createdAt);
    });
  TimelineMark? mark(
    String label, {
    bool addable = false,
    bool always = false,
    String? caption,
  }) {
    var events = ordered.where((e) => timelineMarkOf(e) == label);
    if (label == 'Nascimento') {
      events = birthMomentFirst(events, (e) => _ageOf(e, birth));
    }
    final own = [
      for (final e in events)
        TimelineEntry(
          id: e.id,
          title: e.title,
          when: timelineWhen(e, birth),
          sensitive: e.isSensitive,
        ),
    ];
    if (own.isEmpty && !always && !addable) return null;
    return TimelineMark(
      id: label,
      label: label,
      addable: addable,
      caption: own.isEmpty ? caption : null,
      entries: own,
    );
  }

  return [
    // O formulário não tem etapa "Nascimento": o "+" abre sem etapa.
    mark('Nascimento', addable: true, caption: birth?.year.toString()),
    mark('Primeiros anos'),
    mark('Infância', addable: true),
    mark('Adolescência', addable: true),
    mark('Vida adulta', addable: true),
    mark('Maturidade', addable: true),
    mark('Hoje',
        always: true, caption: birth == null ? null : '${today.year}'),
    mark('Não consigo localizar exatamente'),
    mark(_unplaced),
  ].nonNulls.toList();
}

/// Título, selos, a linha e "Novo evento". Registrar, ver e editar acontecem
/// em folhas por cima desta tela.
class _TimelineView extends ConsumerStatefulWidget {
  const _TimelineView({
    required this.role,
    required this.patientId,
    required this.events,
    required this.emptyMessage,
    required this.title,
    required this.reload,
  });

  final ProfileRole role;
  final String patientId;
  final List<PatientTimelineEvent> events;
  final String emptyMessage;
  final String title;
  final Future<void> Function() reload;

  @override
  ConsumerState<_TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends ConsumerState<_TimelineView> {
  String? _savedId;
  bool _open = false;

  /// A paciente grava e abre pelas rotas dela (sem id na ficha).
  String? get _staffPatientId =>
      widget.role == ProfileRole.patient ? null : widget.patientId;

  /// Uma folha por vez: dois toques seguidos não empilham.
  Future<void> _once(Future<void> Function() flow) async {
    if (_open) return;
    _open = true;
    try {
      await flow();
    } finally {
      _open = false;
    }
  }

  Future<void> _form({String? eventId, String? stage}) async {
    final saved = await showPsyEventForm(
      context,
      role: widget.role,
      patientId: _staffPatientId,
      eventId: eventId,
      initialStage: stage,
    );
    if (saved == null || !mounted) return;
    setState(() => _savedId = saved.id);
    ref.invalidate(patientTimelineEventDetailProvider(saved.id));
    await widget.reload();
  }

  Future<void> _view(PatientTimelineEvent event, DateTime? birth) async {
    final action = await showPsyEventView(
      context,
      event: event,
      when: timelineWhen(event, birth),
      role: widget.role,
      patientId: _staffPatientId,
    );
    if (!mounted) return;
    switch (action) {
      case PsyViewEdit():
        await _form(eventId: event.id);
      case PsyViewOpen(:final location):
        await context.push(location);
        if (mounted) await widget.reload();
      case null:
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    final events = widget.events;
    final birth = ref
        .watch(patientDetailProvider(widget.patientId))
        .valueOrNull
        ?.birthDate;
    final sensitive = events.where((e) => e.isSensitive).length;
    final present = events.where((e) => e.presentInfluence != null).length;
    const side = EdgeInsets.symmetric(horizontal: 14);

    final wide = AppBreakpoints.isWide(context);
    Widget listView(double top) {
      return ListView(
        padding: EdgeInsets.fromLTRB(0, top, 0, AppSpacing.xxl),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Padding(
            padding: side,
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      widget.title,
                      style: TextStyle(
                          fontSize: 19,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                          color: p.ink),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const TimelineThemeButton(),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _Seal(
                  Icons.event_note_outlined,
                  events.length == 1
                      ? '1 acontecimento registrado'
                      : '${events.length} acontecimentos registrados',
                ),
                if (present > 0)
                  _Seal(Icons.insights_outlined,
                      '$present com influência atual'),
                if (sensitive > 0)
                  _Seal(Icons.lock_outline, '$sensitive sensível(is)'),
              ],
            ),
          ),
          HorizontalTimeline(
            compact: events.isEmpty,
            highlightId: _savedId,
            marks: staffTimelineMarks(events,
                birth: birth, today: DateTime.now()),
            onMark: (mark) => _once(() => _form(stage: mark.id)),
            onEntry: (entry) => _once(() => _view(
                events.firstWhere((e) => e.id == entry.id), birth)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: wide
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: () => _once(_form),
                      icon: const Icon(Icons.add),
                      label: const Text('Novo evento'),
                    ),
                  )
                : FilledButton.icon(
                    onPressed: () => _once(_form),
                    icon: const Icon(Icons.add),
                    label: const Text('Novo evento'),
                  ),
          ),
          if (events.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Text(
                widget.emptyMessage,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, height: 1.4, color: p.ink2),
              ),
            ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: widget.reload,
      // >= 1024 px: o bloco todo desce para o meio da área (sem a metade de
      // baixo vazia) e o botão tem a largura do próprio texto.
      child: wide
          ? LayoutBuilder(
              builder: (context, box) => listView(box.maxHeight.isFinite
                  ? ((box.maxHeight - 600) * 0.4).clamp(14.0, 160.0)
                  : 14.0),
            )
          : listView(14),
    );
  }
}

class _Seal extends StatelessWidget {
  const _Seal(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: p.panel,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: p.accent),
          const SizedBox(width: 6),
          Flexible(
            child: Text(label,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.ink)),
          ),
        ],
      ),
    );
  }
}
