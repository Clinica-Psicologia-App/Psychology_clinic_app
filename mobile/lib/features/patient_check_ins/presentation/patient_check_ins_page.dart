import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_page_header.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/async_state_body.dart';
import '../../../shared/widgets/brand_loading.dart';
import '../../daily_monitors/providers/daily_monitors_providers.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';
import '../../profile/domain/profile_role.dart';
import '../domain/check_in_diary_stats.dart';
import '../domain/check_in_evolution.dart';
import '../domain/patient_check_in.dart';
import '../providers/patient_check_ins_providers.dart';
import 'patient_check_in_routes.dart';
import '../../../core/theme/app_breakpoints.dart';
import 'widgets/check_in_day_content.dart';
import 'widgets/check_in_diary_widgets.dart';
import 'widgets/check_in_evolution_widgets.dart';
import 'widgets/check_in_week_widgets.dart';

class PatientCheckInsPage extends ConsumerWidget {
  const PatientCheckInsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listAsync = ref.watch(myPatientCheckInsProvider);
    final patientIdAsync = ref.watch(myPatientIdProvider);

    final body = AsyncStateBody<List<PatientCheckIn>>(
      asyncValue: listAsync,
      onRetry: () {
        ref.read(myPatientCheckInsProvider.notifier).refresh();
        ref.invalidate(todayCheckInProvider);
      },
      emptyMessage: 'Seu diário ainda está em branco. '
          'A primeira página é a de hoje.',
      emptyIcon: Icons.menu_book_outlined,
      dataBuilder: (items) => RefreshIndicator(
        onRefresh: () async {
          await ref.read(myPatientCheckInsProvider.notifier).refresh();
          ref.invalidate(todayCheckInProvider);
        },
        child: _PatientDiary(
          items: items,
          clock: ref.watch(checkInClockProvider),
          onWriteToday: () => _openCreate(context, ref),
          onEditToday: (c) => _edit(context, ref, c),
          onOpen: (c) async {
            await context.push(PatientCheckInRoutes.patientDetail(c.id));
            ref.read(myPatientCheckInsProvider.notifier).refresh();
            ref.invalidate(todayCheckInProvider);
          },
        ),
      ),
    );

    return patientIdAsync.when(
      loading: () => const PatientHeaderState(
        title: 'Check-ins',
        wide: AppCanopyScaffold(body: Center(child: BrandLoader())),
        body: Center(child: BrandLoader()),
      ),
      error: (_, __) => const PatientHeaderState(
        title: 'Check-ins',
        wide: AppScaffold(
          title: 'Check-ins',
          accent: AppColors.turquoise,
          body: Center(child: Text('Erro ao identificar paciente.')),
        ),
        body: Center(child: Text('Erro ao identificar paciente.')),
      ),
      data: (patientId) => AppCanopyScaffold(
        body: AppHeaderScroll(
          header: PatientContextHeader(
            patientId: patientId,
            pageTitle: 'Check-ins',
            role: ProfileRole.patient,
          ),
          body: body,
        ),
      ),
    );
  }

  Future<void> _edit(
      BuildContext context, WidgetRef ref, PatientCheckIn c) async {
    await context.push(PatientCheckInRoutes.patientEdit(c.id));
    ref.read(myPatientCheckInsProvider.notifier).refresh();
    ref.invalidate(todayCheckInProvider);
  }

  Future<void> _openCreate(BuildContext context, WidgetRef ref) async {
    final created =
        await context.push<bool>(PatientCheckInRoutes.patientCreate);
    if (created == true) {
      ref.read(myPatientCheckInsProvider.notifier).refresh();
      ref.invalidate(todayCheckInProvider);
    }
  }
}

/// Meu diário (paciente): capa com o humor de 14 dias, a semana em 7 cartões,
/// a página do dia escolhido e as páginas anteriores.
class _PatientDiary extends StatefulWidget {
  const _PatientDiary({
    required this.items,
    required this.clock,
    required this.onWriteToday,
    required this.onEditToday,
    required this.onOpen,
  });

  final List<PatientCheckIn> items;

  /// "Hoje" (checkInClockProvider; DateTime.now fora dos testes).
  final DateTime Function() clock;
  final VoidCallback onWriteToday;
  final void Function(PatientCheckIn) onEditToday;
  final void Function(PatientCheckIn) onOpen;

  @override
  State<_PatientDiary> createState() => _PatientDiaryState();
}

class _PatientDiaryState extends State<_PatientDiary> {
  int _offset = 0;
  DateTime? _selected;

  DateTime get _today => dayOf(widget.clock());

  DateTime get _weekStart {
    final base = weekStartOf(_today);
    return DateTime(base.year, base.month, base.day + 7 * _offset);
  }

  PatientCheckIn? _checkInOn(DateTime day) {
    PatientCheckIn? found;
    for (final c in widget.items) {
      if (dayOf(c.checkedInAt) == day &&
          (found == null || c.checkedInAt.isAfter(found.checkedInAt))) {
        found = c;
      }
    }
    return found;
  }

  void _go(int delta) => setState(() {
        _offset = (_offset + delta).clamp(-520, 0);
        _selected = null; // volta ao dia padrão da semana
      });

  @override
  Widget build(BuildContext context) {
    final start = _weekStart;
    final days = [
      for (var i = 0; i < 7; i++) DateTime(start.year, start.month, start.day + i),
    ];
    final byDay = [for (final d in days) _checkInOn(d)];
    // Dia aberto: o escolhido; senão hoje (semana atual) ou o último com
    // página na semana.
    var selected = _selected;
    if (selected == null || !days.contains(selected)) {
      selected = _offset == 0
          ? _today
          : days.lastWhere((d) => _checkInOn(d) != null, orElse: () => days.last);
    }

    final since = _today.subtract(const Duration(days: 13));
    final stats = buildDiaryStats(widget.items, now: widget.clock());
    final cover = CheckInDiaryCover(
      stats: stats,
      days: [
        for (var i = 0; i < 14; i++)
          DateTime(since.year, since.month, since.day + i),
      ],
      points: dailyPoints(widget.items, CheckInScale.mood, since, _today),
    );

    final weekTop = <Widget>[
      CheckInWeekHeader(
        offset: _offset,
        start: start,
        onPrevious: () => _go(-1),
        onNext: _offset == 0 ? null : () => _go(1),
      ),
      const SizedBox(height: AppSpacing.sm),
      CheckInWeekStrip(
        start: start,
        byDay: byDay,
        today: _today,
        selected: selected,
        onSelect: (d) => setState(() => _selected = d),
      ),
    ];
    final dayPage = CheckInDayPage(
      day: selected,
      checkIn: _checkInOn(selected),
      isToday: selected == _today,
      canEditToday:
          _checkInOn(selected)?.isEditableAt(widget.clock()) ?? false,
      onOpen: () {
        final c = _checkInOn(selected!);
        if (c != null) widget.onOpen(c);
      },
      onEditToday: () {
        final c = _checkInOn(_today);
        if (c != null) widget.onEditToday(c);
      },
      onWriteToday: widget.onWriteToday,
    );
    final week = <Widget>[
      ...weekTop,
      const SizedBox(height: AppSpacing.md),
      dayPage,
    ];

    // Páginas anteriores à semana mostrada, por mês.
    final loc = MaterialLocalizations.of(context);
    final older =
        widget.items.where((c) => dayOf(c.checkedInAt).isBefore(start)).toList();
    final previous = <Widget>[];
    if (older.isNotEmpty) {
      previous
        ..add(const SizedBox(height: AppSpacing.lg))
        ..add(Text('Páginas anteriores',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w800)))
        ..add(const SizedBox(height: AppSpacing.sm));
      String? month;
      for (var i = 0; i < older.length; i++) {
        final c = older[i];
        final at = c.checkedInAt.toLocal();
        final m = loc.formatMonthYear(at);
        if (m != month) {
          month = m;
          previous.add(CheckInMonthDivider(label: m));
        }
        final lastOfMonth = i == older.length - 1 ||
            loc.formatMonthYear(older[i + 1].checkedInAt.toLocal()) != m;
        previous.add(CheckInDiaryEntry(
          checkIn: c,
          isToday: false,
          isLast: lastOfMonth,
          onTap: () => widget.onOpen(c),
        ));
      }
    }

    // >= 1024 px: à esquerda a capa e a página do dia escolhido (o que a
    // paciente faz aqui: escrever ou reler a página); à direita a semana e as
    // páginas anteriores, numa coluna de leitura (linhas não esticam).
    if (AppBreakpoints.isWide(context)) {
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          key: const Key('checkin_wide_layout'),
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 400,
                  child: SingleChildScrollView(
                    key: const Key('checkin_coluna_esquerda'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        cover,
                        const SizedBox(height: AppSpacing.md),
                        dayPage,
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xl),
                Expanded(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: ListView(
                        key: const Key('checkin_coluna_direita'),
                        children: [...weekTop, ...previous],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.md, AppSpacing.md, AppSpacing.md, 88),
      children: [
        MotionStaggered(children: [
          cover,
          const SizedBox(height: AppSpacing.md),
          ...week,
          ...previous,
        ]),
      ],
    );
  }
}

class StaffPatientCheckInsPage extends ConsumerStatefulWidget {
  const StaffPatientCheckInsPage({
    super.key,
    required this.role,
    required this.patientId,
  });

  final ProfileRole role;
  final String patientId;

  @override
  ConsumerState<StaffPatientCheckInsPage> createState() =>
      _StaffPatientCheckInsPageState();
}

class _StaffPatientCheckInsPageState
    extends ConsumerState<StaffPatientCheckInsPage> {
  /// 0 = Evolução, 1 = Check-ins.
  int _tab = 0;
  EvolutionRange _range = EvolutionRange.month;

  /// Dia marcado nos cinco gráficos.
  DateTime? _day;

  StaffCheckInsContext get _ctx => StaffCheckInsContext(
      role: widget.role, patientId: widget.patientId);

  void _openDay(PatientCheckIn c) => context.push(
        PatientCheckInRoutes.staffDetail(
          role: widget.role,
          patientId: widget.patientId,
          checkInId: c.id,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final listAsync = ref.watch(staffPatientCheckInsProvider(_ctx));

    return AppCanopyScaffold(
      body: AppHeaderScroll(
        header: PatientContextHeader(
          patientId: widget.patientId,
          pageTitle: 'Check-ins',
          role: widget.role,
        ),
        body: AsyncStateBody<List<PatientCheckIn>>(
          asyncValue: listAsync,
          onRetry: () => ref.invalidate(staffPatientCheckInsProvider(_ctx)),
          emptyMessage: 'Nenhum check-in registrado pelo paciente.',
          emptyIcon: Icons.menu_book_outlined,
          dataBuilder: (items) => RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(staffPatientCheckInsProvider(_ctx));
              await ref.read(staffPatientCheckInsProvider(_ctx).future);
            },
            child: _body(context, items),
          ),
        ),
      ),
    );
  }

  Widget _tabs() => CheckInSegmented<int>(
        filled: true,
        selected: _tab,
        options: const [(0, 'Evolução'), (1, 'Check-ins')],
        onChanged: (v) => setState(() => _tab = v),
      );

  Widget _ranges() => CheckInSegmented<EvolutionRange>(
        selected: _range,
        options: [for (final r in EvolutionRange.values) (r, r.label)],
        onChanged: (v) => setState(() => _range = v),
      );

  Widget _body(BuildContext context, List<PatientCheckIn> items) {
    final clock = ref.read(checkInClockProvider);
    if (_tab == 1) {
      final list = _CheckInsList(
        items: items,
        clock: clock,
        header: _tabs(),
        onTap: _openDay,
      );
      return AppBreakpoints.isWide(context)
          ? Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 880),
                child: list,
              ),
            )
          : list;
    }
    final evolution = buildEvolution(items, _range, today: clock());
    int? selected;
    if (_day != null) {
      final i = evolution.days.indexWhere((d) => d == _day);
      if (i >= 0 && evolution.byDay[i] != null) selected = i;
    }
    final wide = AppBreakpoints.isWide(context);
    final charts = <Widget>[
      for (final s in CheckInScale.values)
        EvolutionChartCard(
          evolution: evolution,
          scale: s,
          selected: selected,
          onSelect: (i) => setState(() => _day = evolution.days[i]),
        ),
    ];
    final freq = [
      if (evolution.emotions.isNotEmpty || evolution.modes.isNotEmpty)
        Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FrequencyCard(
                compact: true,
                title: 'Emoções mais frequentes',
                items: evolution.emotions,
                color: const Color(0xFF00B2A9),
              ),
              FrequencyCard(
                compact: true,
                title: 'Modos mais frequentes',
                items: evolution.modes,
                color: const Color(0xFF7C5CF6),
              ),
            ],
          ),
        ),
    ];

    if (wide) {
      final panelCheckIn = selected != null
          ? evolution.byDay[selected]
          : evolution.byDay.whereType<PatientCheckIn>().lastOrNull;
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ListView(
                children: [
                  Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(width: 280, child: _tabs()),
                      SizedBox(width: 300, child: _ranges()),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  EvolutionSummary(evolution: evolution),
                  const SizedBox(height: AppSpacing.md),
                  LayoutBuilder(builder: (context, c) {
                    final cols = c.maxWidth >= 900 ? 3 : 2;
                    final w = (c.maxWidth - (cols - 1) * 12) / cols;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final card in [...charts, ...freq])
                          SizedBox(width: w, child: card),
                      ],
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xl),
            SizedBox(
              width: 380,
              child: panelCheckIn == null
                  ? const SizedBox.shrink()
                  : SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          CheckInDayContent(checkIn: panelCheckIn, all: items),
                          const SizedBox(height: AppSpacing.md),
                          OutlinedButton(
                            onPressed: () => _openDay(panelCheckIn),
                            style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(48)),
                            child: const Text('Abrir o dia'),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      );
    }

    final selectedCheckIn = selected == null ? null : evolution.byDay[selected];
    return Stack(
      children: [
        ListView(
          padding: EdgeInsets.fromLTRB(
              AppSpacing.md, AppSpacing.md, AppSpacing.md,
              selectedCheckIn == null ? AppSpacing.xxl : 150),
          children: [
            _tabs(),
            const SizedBox(height: AppSpacing.md),
            _ranges(),
            const SizedBox(height: AppSpacing.md),
            EvolutionSummary(evolution: evolution),
            const SizedBox(height: AppSpacing.md),
            for (final c in [...charts, ...freq]) ...[
              c,
              const SizedBox(height: AppSpacing.md),
            ],
          ],
        ),
        if (selectedCheckIn != null)
          Positioned(
            left: AppSpacing.md,
            right: AppSpacing.md,
            bottom: AppSpacing.md,
            child: SelectedDayCard(
              checkIn: selectedCheckIn,
              onOpen: () => _openDay(selectedCheckIn),
            ),
          ),
      ],
    );
  }
}

/// O caderno da psicóloga: o "Diário do paciente" e as páginas por mês,
/// costuradas por um fio vertical, com os dias sem check-in entre elas.
class _CheckInsList extends StatelessWidget {
  const _CheckInsList({
    required this.items,
    required this.clock,
    required this.onTap,
    this.header,
  });

  final List<PatientCheckIn> items;

  /// "Hoje" (checkInClockProvider; DateTime.now fora dos testes).
  final DateTime Function() clock;
  final void Function(PatientCheckIn checkIn) onTap;

  /// Acima do caderno (abas da visão da psicóloga).
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final loc = MaterialLocalizations.of(context);
    final now = clock();
    final hasToday = items.any((c) => c.isTodayAt(now));

    final blocks = <Widget>[
      if (header != null) ...[header!, const SizedBox(height: AppSpacing.md)],
      AppPageHeader(
        title: 'Diário do paciente',
        subtitle: 'Registros compartilhados pelo paciente ao longo do '
            'processo terapêutico, organizados do mais recente para o mais '
            'antigo.',
        icon: Icons.menu_book_outlined,
        metadata: [
          if (hasToday) const Chip(label: Text('Escreveu hoje')),
          Chip(
            label: Text(
              items.length == 1 ? '1 registro' : '${items.length} registros',
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.lg),
    ];

    // Capítulos por mês. `items` já vem do mais recente para o mais antigo.
    String? currentMonth;
    for (var i = 0; i < items.length; i++) {
      final c = items[i];
      final at = c.checkedInAt.toLocal();
      final month = loc.formatMonthYear(at);
      if (month != currentMonth) {
        currentMonth = month;
        blocks.add(CheckInMonthDivider(label: month));
      }
      final nextIsNewMonth = i == items.length - 1 ||
          loc.formatMonthYear(items[i + 1].checkedInAt.toLocal()) != month;
      blocks.add(
        CheckInDiaryEntry(
          checkIn: c,
          isToday: c.isTodayAt(now),
          // O fio para no fim de cada capítulo, senão atravessa o divisor.
          isLast: nextIsNewMonth,
          showScores: true,
          onTap: () => onTap(c),
        ),
      );
      if (i < items.length - 1) {
        final gap =
            daysWithoutBetween(c.checkedInAt, items[i + 1].checkedInAt);
        if (gap > 0) blocks.add(CheckInGapNote(days: gap));
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        88,
      ),
      children: [MotionStaggered(children: blocks)],
    );
  }
}
