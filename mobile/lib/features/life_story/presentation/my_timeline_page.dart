import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/brand_loading.dart';
import '../../coach/domain/coach_step.dart';
import '../../coach/domain/coach_tour.dart';
import '../../coach/providers/coach_providers.dart';
import '../../daily_monitors/providers/daily_monitors_providers.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';
import '../../patients/providers/patients_providers.dart';
import '../../profile/domain/profile_role.dart';
import '../../timeline_line/presentation/horizontal_timeline.dart';
import '../../timeline_line/presentation/timeline_look.dart';
import '../../timeline_line/presentation/timeline_sheet.dart';
import '../domain/family_person.dart';
import '../domain/life_story_deepen_enums.dart';
import '../domain/life_story_enums.dart';
import '../domain/life_timeline_age.dart';
import '../domain/life_timeline_event.dart';
import '../providers/life_story_providers.dart';
import 'life_story_routes.dart';
import 'timeline_event_flow_page.dart';

/// Minha História (spec §15): a linha do tempo deitada, com os períodos como
/// marcos. Registrar, ver e editar acontecem em folhas por cima dela.
///
/// Com [person] preenchida, vira "Momentos com a pessoa" (§39, "Ver
/// momentos"): mesma linha, filtrada aos acontecimentos ligados àquela
/// pessoa pela junção `timeline_event_people`.
class MyTimelinePage extends ConsumerStatefulWidget {
  const MyTimelinePage({super.key, this.person});

  final FamilyPerson? person;

  @override
  ConsumerState<MyTimelinePage> createState() => _MyTimelinePageState();
}

class _MyTimelinePageState extends ConsumerState<MyTimelinePage> {
  final _addKey = GlobalKey();
  bool _tourRequested = false;
  bool _open = false;
  String? _savedId;

  FamilyPerson? get person => widget.person;
  bool get _filtered => widget.person != null;

  CoachTour _tour() => CoachTour(
        id: 'tour_linha_do_tempo',
        steps: [
          const CoachStep(
            id: 'oque',
            text:
                'Esta é a sua Linha do Tempo — os momentos que marcaram a sua '
                'história, dos primeiros anos até hoje.',
            pose: MascotPose.wave,
          ),
          CoachStep(
            id: 'adicionar',
            text:
                'Toque em "Adicionar acontecimento" para registrar um momento '
                'importante. Um de cada vez, no seu ritmo.',
            pose: MascotPose.point,
            targetKey: _addKey,
          ),
          const CoachStep(
            id: 'pessoas',
            text:
                'Cada momento pode se ligar às pessoas da sua família. Assim a '
                'sua história e o seu genograma conversam. Vamos começar? 🙂',
            pose: MascotPose.celebrate,
          ),
        ],
      );

  Future<void> _startTour({bool force = false}) async {
    if (!mounted) return;
    await ref
        .read(coachControllerProvider.notifier)
        .startTour(context, _tour(), force: force);
  }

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

  Future<void> _form(
    BuildContext context, {
    LifeTimelineEvent? event,
    LifeChapter? chapter,
  }) async {
    final before = {
      for (final e
          in ref.read(myTimelineProvider).valueOrNull ?? <LifeTimelineEvent>[])
        e.id,
    };
    final saved = await showLifeEventForm(context,
        event: event, initialChapter: chapter);
    if (!saved || !mounted) return;
    ref.invalidate(myTimelineProvider);
    final after = await ref.read(myTimelineProvider.future);
    if (!mounted) return;
    setState(() => _savedId =
        event?.id ?? after.where((e) => !before.contains(e.id)).firstOrNull?.id);
  }

  Future<void> _view(BuildContext context, LifeTimelineEvent event) async {
    final mine =
        event.createdBy == ref.read(lifeStoryRepositoryProvider).currentUserId;
    final action = await showTimelineSheet<_ViewAction>(
        context, (_) => _EventView(event: event, canEdit: mine));
    if (!mounted || !context.mounted) return;
    switch (action) {
      case _ViewAction.edit:
        await _form(context, event: event);
      case _ViewAction.deepen:
        await context.push(LifeStoryRoutes.deepen, extra: event);
      case null:
    }
  }

  @override
  Widget build(BuildContext context) {
    final timelineAsync = ref.watch(myTimelineProvider);
    final patientIdAsync = ref.watch(myPatientIdProvider);

    // Auto-start só na linha principal (não na visão filtrada por pessoa).
    if (!_filtered && !_tourRequested) {
      _tourRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _startTour());
    }

    final pageTitle = _filtered
        ? 'MOMENTOS COM ${person!.fullName.toUpperCase()}'
        : 'MINHA HISTÓRIA';

    Widget body(String patientId) => timelineAsync.when(
          loading: () => const BrandLoader(),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Não conseguimos carregar agora.'),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => ref.invalidate(myTimelineProvider),
                    child: const Text('Tentar de novo'),
                  ),
                ],
              ),
            ),
          ),
          data: (events) {
            final shown = _filtered
                ? events
                    .where((e) => e.peopleIds.contains(person!.id))
                    .toList()
                : events;
            if (_filtered && shown.isEmpty) {
              return _NoMomentsForPerson(name: person!.fullName);
            }
            final birth = ref
                .watch(patientDetailProvider(patientId))
                .valueOrNull
                ?.birthDate;
            // Contexto de dentro do tema, para as folhas abrirem nele.
            return Builder(
              builder: (context) => _LifeLine(
                events: shown,
                marks: lifeTimelineMarks(shown,
                    birth: birth, addable: !_filtered),
                filtered: _filtered,
                savedId: _savedId,
                addKey: _addKey,
                onAdd: (chapter) =>
                    _once(() => _form(context, chapter: chapter)),
                onEvent: (event) => _once(() => _view(context, event)),
              ),
            );
          },
        );

    return TimelineLook(
      child: patientIdAsync.when(
        loading: () => PatientHeaderState(
          title: pageTitle,
          wide: const AppCanopyScaffold(body: Center(child: BrandLoader())),
          body: const Center(child: BrandLoader()),
        ),
        error: (_, __) => PatientHeaderState(
          title: pageTitle,
          wide: const AppScaffold(
            title: 'Minha História',
            accent: AppColors.cyan,
            body: Center(child: Text('Erro ao identificar paciente.')),
          ),
          body: const Center(child: Text('Erro ao identificar paciente.')),
        ),
        data: (patientId) => AppCanopyScaffold(
          body: AppHeaderScroll(
            header: PatientContextHeader(
              patientId: patientId,
              pageTitle: pageTitle,
              role: ProfileRole.patient,
              actions: _filtered
                  ? null
                  : [
                      PatientHeaderActionBtn(
                        icon: Icons.insights_outlined,
                        label: 'Infográfico',
                        onTap: () =>
                            context.push(LifeStoryRoutes.myInfographic),
                      ),
                      PatientHeaderActionBtn(
                        icon: Icons.help_outline_rounded,
                        label: 'Tutorial',
                        onTap: () => _startTour(force: true),
                      ),
                    ],
            ),
            body: body(patientId),
          ),
        ),
      ),
    );
  }
}

/// O que vai em cima do título no ponto. Ano só com a data de nascimento.
String lifeTimelineWhen(LifeTimelineEvent event, DateTime? birth) {
  if (event.agePrecision == AgePrecision.approximate) {
    return event.lifeChapter?.label ?? 'Idade aproximada';
  }
  final age = event.ageAtEvent;
  final label = LifeAgeSpan(start: age, end: event.ageTo).label;
  if (label == null) return event.lifeChapter?.label ?? '';
  return birth == null ? label : '$label · ${birth.year + age!}';
}

/// Os períodos como marcos, na ordem da spec; dentro deles, pela idade.
/// Sem [addable] (momentos com uma pessoa), só os períodos com acontecimento.
List<TimelineMark> lifeTimelineMarks(
  List<LifeTimelineEvent> events, {
  DateTime? birth,
  bool addable = true,
}) {
  final ordered = [...events]..sort((a, b) {
      const last = 1000;
      return (a.ageAtEvent ?? last).compareTo(b.ageAtEvent ?? last);
    });
  List<LifeTimelineEvent> inOrder(LifeChapter? chapter) {
    final own = ordered.where((e) => e.lifeChapter == chapter);
    if (chapter != LifeChapter.birth) return own.toList();
    return birthMomentFirst(own, (e) => e.ageAtEvent);
  }

  List<TimelineEntry> entries(LifeChapter? chapter) => [
        for (final e in inOrder(chapter))
          TimelineEntry(
            id: e.id,
            title: e.title,
            when: lifeTimelineWhen(e, birth),
          ),
      ];
  final other = entries(null);
  return [
    for (final chapter in kLifeChaptersInOrder)
      if (addable || entries(chapter).isNotEmpty)
        TimelineMark(
          id: chapter.name,
          label: chapter.label,
          addable: addable,
          entries: entries(chapter),
        ),
    if (other.isNotEmpty)
      TimelineMark(
        id: 'other',
        label: 'Outros momentos',
        addable: false,
        entries: other,
      ),
  ];
}

class _LifeLine extends StatelessWidget {
  const _LifeLine({
    required this.events,
    required this.marks,
    required this.filtered,
    required this.savedId,
    required this.addKey,
    required this.onAdd,
    required this.onEvent,
  });

  final List<LifeTimelineEvent> events;
  final List<TimelineMark> marks;
  final bool filtered;
  final String? savedId;
  final Key addKey;
  final ValueChanged<LifeChapter?> onAdd;
  final ValueChanged<LifeTimelineEvent> onEvent;

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(0, 14, 0, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Expanded(
                  child: filtered
                      ? const SizedBox.shrink()
                      : Semantics(
                          header: true,
                          child: Text(
                            'Sua linha do tempo',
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
          if (!filtered && events.isEmpty)
            _EmptyInvite(onStart: () => onAdd(null)),
          const SizedBox(height: 12),
          HorizontalTimeline(
            highlightId: savedId,
            marks: marks,
            onMark: (mark) => onAdd(kLifeChaptersInOrder.byName(mark.id)),
            onEntry: (entry) =>
                onEvent(events.firstWhere((e) => e.id == entry.id)),
          ),
          if (!filtered)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: FilledButton.icon(
                key: addKey,
                onPressed: () => onAdd(null),
                icon: const Icon(Icons.add),
                label: const Text('Adicionar acontecimento'),
              ),
            ),
        ],
      ),
    );
  }
}

/// Abertura — convite quando ainda não há acontecimentos (spec §3).
class _EmptyInvite extends StatelessWidget {
  const _EmptyInvite({required this.onStart});
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Column(
        children: [
          Text('Vamos construir sua Linha do Tempo',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w700, color: p.ink)),
          const SizedBox(height: 8),
          Text(
            'Algumas experiências marcam nossa história e ajudam a '
            'compreender quem somos hoje. Vamos registrar momentos '
            'importantes da sua vida, dos primeiros anos até o momento '
            'atual. Podem ser experiências difíceis, felizes, mudanças, '
            'conquistas ou pessoas que marcaram você.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: p.ink2, height: 1.5),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: onStart,
            child: const Text('Começar minha história'),
          ),
        ],
      ),
    );
  }
}

/// Estado vazio quando uma pessoa ainda não tem acontecimentos ligados.
class _NoMomentsForPerson extends StatelessWidget {
  const _NoMomentsForPerson({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (context) {
        final p = TimelinePalette.of(context);
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.timeline_outlined, size: 44, color: p.accent),
                const SizedBox(height: 16),
                Text(
                  'Ainda não há momentos da sua história ligados a $name.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: p.ink2, height: 1.4),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

enum _ViewAction { edit, deepen }

/// Relato completo do acontecimento, na folha do ponto.
class _EventView extends StatelessWidget {
  const _EventView({required this.event, this.canEdit = true});

  final LifeTimelineEvent event;

  /// Falso para o acontecimento registrado pela equipe: só leitura.
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    final chapter = event.lifeChapter;
    final ageLabel = event.agePrecision == AgePrecision.approximate
        ? (chapter?.label ?? 'Idade aproximada')
        : (LifeAgeSpan(start: event.ageAtEvent, end: event.ageTo).label ??
            chapter?.label ??
            '');
    final periodLabel = [
      if (chapter != null) chapter.label,
      if (ageLabel.isNotEmpty && ageLabel != chapter?.label) ageLabel,
    ].join(' · ');

    Widget meta(IconData icon, String value) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: p.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(value,
                    style:
                        TextStyle(fontSize: 14, color: p.ink, height: 1.45)),
              ),
            ],
          ),
        );

    return TimelineSheetFrame(
      title: event.title,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (periodLabel.isNotEmpty)
            Text(periodLabel,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.accent)),
          if ((event.description ?? '').trim().isNotEmpty)
            TimelineReadField(
                label: 'Descrição', value: event.description!.trim()),
          if (event.emotions.isEmpty)
            meta(Icons.sentiment_satisfied_alt_outlined,
                'Nenhuma emoção registrada')
          else
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final e in event.emotions)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: p.field,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: p.border),
                      ),
                      child: Text('${e.emoji} ${e.label}',
                          style: TextStyle(fontSize: 13, color: p.ink)),
                    ),
                ],
              ),
            ),
          if (event.emotionalImpact != null)
            meta(Icons.bar_chart_rounded, 'Impacto ${event.emotionalImpact}/10'),
          if (event.categories.isNotEmpty)
            meta(Icons.grid_view_rounded,
                event.categories.map((c) => c.label).join(' · ')),
          if (event.needs.isNotEmpty)
            meta(Icons.volunteer_activism_outlined,
                event.needs.map((n) => n.label).join(' · ')),
          if ((event.meaning ?? '').trim().isNotEmpty)
            meta(Icons.lightbulb_outline, '"${event.meaning!.trim()}"'),
          if (event.stillInfluences != null)
            meta(Icons.refresh_rounded,
                'Ainda influencia: ${event.stillInfluences!.label}'),
          const SizedBox(height: 16),
          if (!canEdit)
            Text(
              'Registrado pela equipe. Você pode ver, mas só a equipe altera.',
              style: TextStyle(fontSize: 13, color: p.ink, height: 1.4),
            ),
          if (canEdit) ...[
          _ActionTile(
            icon: event.hasDeepenData
                ? Icons.edit_outlined
                : Icons.search_rounded,
            label: event.hasDeepenData
                ? 'Editar aprofundamento'
                : 'Aprofundar este momento',
            subtitle: event.hasDeepenData
                ? 'Ver ou alterar reflexões registradas'
                : 'Explorar com o psicólogo',
            onTap: () => Navigator.of(context).pop(_ViewAction.deepen),
          ),
          const SizedBox(height: 8),
          _ActionTile(
            icon: Icons.edit_note_rounded,
            label: 'Editar acontecimento',
            subtitle: 'Corrigir título, emoções ou descrição',
            primary: true,
            onTap: () => Navigator.of(context).pop(_ViewAction.edit),
          ),
          ],
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

/// Linha de ação da folha de ver.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final p = TimelinePalette.of(context);
    final ink = primary ? p.onAccent : p.ink;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: p.accent, width: primary ? 0 : 2),
    );
    return Semantics(
      button: true,
      child: Material(
        color: primary ? p.accent : Colors.transparent,
        shape: shape,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 20, color: primary ? p.onAccent : p.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: ink)),
                      Text(subtitle,
                          style: TextStyle(
                              fontSize: 12.5,
                              color: primary ? p.onAccent : p.ink2)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 20, color: ink),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
