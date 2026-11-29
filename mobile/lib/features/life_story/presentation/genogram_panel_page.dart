import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/after_route_transition.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../domain/family_context.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';
import '../../profile/domain/profile_role.dart';
import '../domain/family_person.dart';
import '../domain/genogram_relationship_enums.dart';
import '../domain/life_story_enums.dart';
import '../providers/life_story_providers.dart';
import 'life_story_routes.dart';
import '../../genogram/presentation/genogram_routes.dart';
import '../../../shared/widgets/brand_loading.dart';

/// Painel do terapeuta — Genograma (spec §41). Reúne, para uma pessoa/paciente,
/// os blocos de síntese do que o paciente registrou na Tela 3, e é o ponto de
/// entrada para o cartão clínico de cada figura (§40).
///
/// O bloco "Comentários Clínicos" (nível painel) e o genograma gráfico completo
/// (§36–38) entram depois — o gráfico com sua própria etapa e o comentário de
/// painel junto da Síntese/Hipóteses (§42–43), mesma classe de campo editável.
class GenogramPanelPage extends ConsumerStatefulWidget {
  const GenogramPanelPage({
    super.key,
    required this.patientId,
    this.role = ProfileRole.psychologist,
  });

  final String patientId;
  final ProfileRole role;

  @override
  ConsumerState<GenogramPanelPage> createState() => _GenogramPanelPageState();
}

class _GenogramPanelPageState extends ConsumerState<GenogramPanelPage> {
  bool _navigating = false;

  Future<void> _push(String route, {Object? extra}) async {
    if (_navigating || !mounted) return;
    setState(() => _navigating = true);
    try {
      await context.push(route, extra: extra);
    } finally {
      if (mounted) setState(() => _navigating = false);
    }
  }

  /// Necessidades associadas a apoio, segurança, aceitação, incentivo e
  /// cuidado — base do bloco "Recursos e Fatores Protetores".
  static const _protectiveNeeds = {
    RelationalNeed.affection,
    RelationalNeed.presence,
    RelationalNeed.protection,
    RelationalNeed.safety,
    RelationalNeed.stability,
    RelationalNeed.acceptance,
    RelationalNeed.validation,
    RelationalNeed.encouragement,
    RelationalNeed.confidence,
    RelationalNeed.understanding,
    RelationalNeed.guidance,
  };

  @override
  Widget build(BuildContext context) {
    final patientId = widget.patientId;
    final familyAsync = ref.watch(familyForPatientProvider(patientId));
    // Pedido junto com as pessoas; só os blocos de clima e padrões o observam,
    // para a chegada dele não remontar a tela.
    ref.listen(familyContextForPatientProvider(patientId), (_, __) {});

    return AppCanopyScaffold(
      body: AppHeaderScroll(
        header: PatientContextHeader(
          patientId: patientId,
          pageTitle: 'História de vida',
          role: widget.role,
        ),
        body: AfterRouteTransition(
          child: familyAsync.when(
            loading: () => const BrandLoader(),
            error: (e, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: OutlinedButton(
                  onPressed: () =>
                      ref.invalidate(familyForPatientProvider(patientId)),
                  child: const Text('Tentar de novo'),
                ),
              ),
            ),
            data: (people) {
              final caregivers = people
                  .where(
                    (p) =>
                        p.caregiverRole == CaregiverRole.important ||
                        p.caregiverRole == CaregiverRole.partial,
                  )
                  .toList();
              final withBond = people
                  .where((p) => p.hasRelationshipData)
                  .toList();
              final protective = [
                for (final p in people)
                  if (p.receivedNeeds.any(_protectiveNeeds.contains))
                    (
                      p,
                      p.receivedNeeds.where(_protectiveNeeds.contains).toList(),
                    ),
              ];

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                  // O diagrama é o protagonista desta tela — fica no topo,
                  // como destaque, e não escondido dentro do bloco de estrutura.
                  _GenogramHeroCard(
                    patientId: patientId,
                    peopleCount: people.length,
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: FilledButton.icon(
                      onPressed: _navigating
                          ? null
                          : () => _push(
                              LifeStoryRoutes.developmentalSynthesis,
                              extra: patientId,
                            ),
                      icon: const Icon(Icons.auto_stories_outlined, size: 18),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.navy,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      label: const Text('Síntese Desenvolvimental'),
                    ),
                  ),
                  // Superfície de edição: cadastrar/editar pessoas e relações.
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _NavGuardButton.outlined(
                      route: GenogramRoutes.staffListFor(patientId),
                      icon: Icons.edit_outlined,
                      label: 'Editar pessoas e relações',
                    ),
                  ),
                  // Bootstrap: infere os vínculos estruturais.
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _NavGuardButton.text(
                      route: GenogramRoutes.bootstrapFor(patientId),
                      icon: Icons.auto_fix_high_outlined,
                      label: 'Sugerir vínculos a partir dos papéis',
                    ),
                  ),
                  _StructureBlock(people: people, patientId: patientId),
                  if (caregivers.isNotEmpty)
                    _FiguresBlock(people: caregivers, patientId: patientId),
                  if (withBond.isNotEmpty) _BondsBlock(people: withBond),
                  if (withBond.isNotEmpty) _NeedsBlock(people: withBond),
                  _FamilyContextBlocks(patientId: patientId),
                  if (protective.isNotEmpty) _ProtectiveBlock(items: protective),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Clima e padrões da família (vazio enquanto não chegam).
class _FamilyContextBlocks extends ConsumerWidget {
  const _FamilyContextBlocks({required this.patientId});

  final String patientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final famContext = ref
            .watch(familyContextForPatientProvider(patientId))
            .asData
            ?.value ??
        const FamilyContext();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (famContext.climateTraits.isNotEmpty ||
            (famContext.climateNote ?? '').trim().isNotEmpty)
          _ClimateBlock(context: famContext),
        if (famContext.hasPatterns != null ||
            famContext.patternTraits.isNotEmpty)
          _PatternsBlock(context: famContext),
      ],
    );
  }
}

// ── Blocos ───────────────────────────────────────────────────────────────────

class _Block extends StatelessWidget {
  const _Block({required this.title, this.subtitle, required this.child});
  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title.toUpperCase(),
              style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: AppColors.turquoise)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!,
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary)),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// Chip de pessoa que abre o cartão clínico (§40).
class _PersonPill extends StatefulWidget {
  const _PersonPill({required this.person});
  final FamilyPerson person;

  @override
  State<_PersonPill> createState() => _PersonPillState();
}

class _PersonPillState extends State<_PersonPill> {
  bool _navigating = false;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: _navigating
          ? null
          : () async {
              if (!mounted) return;
              setState(() => _navigating = true);
              try {
                await context.push(
                  LifeStoryRoutes.therapistPersonCard,
                  extra: widget.person,
                );
              } finally {
                if (mounted) setState(() => _navigating = false);
              }
            },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F7FE),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFDDE7F7)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.person.fullName,
                style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navy)),
            if (widget.person.role != null) ...[
              const SizedBox(width: 6),
              Text('· ${widget.person.role!.label}',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary)),
            ],
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right,
                size: 16, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

/// Ação principal da tela: abrir o genograma em diagrama. Card de destaque
/// para não competir de igual para igual com as ações secundárias.
class _GenogramHeroCard extends StatefulWidget {
  const _GenogramHeroCard({
    required this.patientId,
    required this.peopleCount,
  });

  final String patientId;
  final int peopleCount;

  @override
  State<_GenogramHeroCard> createState() => _GenogramHeroCardState();
}

class _GenogramHeroCardState extends State<_GenogramHeroCard> {
  bool _navigating = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: _navigating
            ? null
            : () async {
                if (!mounted) return;
                setState(() => _navigating = true);
                try {
                  await context.push(
                    LifeStoryRoutes.genogramDiagram,
                    extra: widget.patientId,
                  );
                } finally {
                  if (mounted) setState(() => _navigating = false);
                }
              },
        child: Ink(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.turquoise, AppColors.navy],
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.account_tree_outlined,
                    color: Colors.white, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ver genograma gráfico',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.peopleCount == 0
                          ? 'Monte a árvore familiar em diagrama.'
                          : 'Árvore familiar e vínculos em diagrama · '
                              '${widget.peopleCount} ${widget.peopleCount == 1 ? "pessoa" : "pessoas"}',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: const Color(0xFFCDE9E1), height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward, color: Colors.white, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _StructureBlock extends StatelessWidget {
  const _StructureBlock({required this.people, required this.patientId});
  final List<FamilyPerson> people;
  final String patientId;

  @override
  Widget build(BuildContext context) {
    return _Block(
      title: 'Estrutura Familiar',
      subtitle: '${people.length} '
          '${people.length == 1 ? "pessoa identificada" : "pessoas identificadas"}. '
          'Toque para abrir o cartão da pessoa.',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [for (final p in people) _PersonPill(person: p)],
      ),
    );
  }
}

class _FiguresBlock extends StatelessWidget {
  const _FiguresBlock({required this.people, required this.patientId});
  final List<FamilyPerson> people;
  final String patientId;

  @override
  Widget build(BuildContext context) {
    return _Block(
      title: 'Figuras Significativas de Cuidado/Apego',
      subtitle: 'Identificadas a partir dos dados do paciente.',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [for (final p in people) _PersonPill(person: p)],
      ),
    );
  }
}

class _BondsBlock extends StatelessWidget {
  const _BondsBlock({required this.people});
  final List<FamilyPerson> people;

  @override
  Widget build(BuildContext context) {
    return _Block(
      title: 'Vínculos',
      subtitle: 'Proximidade, conflito e evolução da relação.',
      child: Column(
        children: [
          for (final p in people)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.fullName,
                      style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy)),
                  const SizedBox(height: 6),
                  if (p.closeness != null)
                    _MiniScore(label: 'Proximidade', value: p.closeness!),
                  if (p.conflict != null)
                    _MiniScore(label: 'Conflito', value: p.conflict!),
                  if (p.bondType != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(p.bondType!.label,
                          style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniScore extends StatelessWidget {
  const _MiniScore({required this.label, required this.value});
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(label,
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: value / 10,
                minHeight: 6,
                backgroundColor: const Color(0xFFE7EBF0),
                valueColor: const AlwaysStoppedAnimation(AppColors.turquoise),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text('$value/10',
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy)),
        ],
      ),
    );
  }
}

class _NeedsBlock extends StatelessWidget {
  const _NeedsBlock({required this.people});
  final List<FamilyPerson> people;

  @override
  Widget build(BuildContext context) {
    return _Block(
      title: 'Necessidades Emocionais',
      subtitle: 'Indicadores de atendimento e frustração por figura.',
      child: Column(
        children: [
          for (final p in people)
            if (p.receivedNeeds.isNotEmpty || p.wishedMoreNeeds.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.fullName,
                        style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navy)),
                    const SizedBox(height: 6),
                    if (p.receivedNeeds.isNotEmpty)
                      _NeedLine(
                        color: const Color(0xFF2E7D6B),
                        label: 'Atendidas',
                        value: p.receivedNeeds.map((n) => n.label).join(', '),
                      ),
                    if (p.wishedMoreNeeds.isNotEmpty)
                      _NeedLine(
                        color: const Color(0xFFB5651D),
                        label: 'Frustração',
                        value:
                            p.wishedMoreNeeds.map((n) => n.label).join(', '),
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _NeedLine extends StatelessWidget {
  const _NeedLine({
    required this.color,
    required this.label,
    required this.value,
  });
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 5, right: 6),
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          SizedBox(
            width: 74,
            child: Text(label,
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: color)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontSize: 12.5, color: AppColors.navy, height: 1.35)),
          ),
        ],
      ),
    );
  }
}

class _ClimateBlock extends StatelessWidget {
  const _ClimateBlock({required this.context});
  final FamilyContext context;

  @override
  Widget build(BuildContext ctx) {
    return _Block(
      title: 'Clima Familiar',
      subtitle: 'Características predominantes da família de origem.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _WrapChips(labels: context.climateTraits.map((c) => c.label).toList()),
          if ((context.climateNote ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('"${context.climateNote!.trim()}"',
                style: const TextStyle(
                    fontSize: 12.5,
                    fontStyle: FontStyle.italic,
                    color: AppColors.textSecondary)),
          ],
        ],
      ),
    );
  }
}

class _PatternsBlock extends StatelessWidget {
  const _PatternsBlock({required this.context});
  final FamilyContext context;

  @override
  Widget build(BuildContext ctx) {
    return _Block(
      title: 'Padrões Transgeracionais',
      subtitle: 'Padrões identificados pelo paciente e gerações relacionadas.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (context.hasPatterns != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('Percebe repetições: ${context.hasPatterns!.label}',
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navy)),
            ),
          if (context.patternTraits.isNotEmpty)
            _WrapChips(
                labels: context.patternTraits.map((p) => p.label).toList()),
          if (context.patternGenerations.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Gerações: '
              '${context.patternGenerations.map((g) => g.label).join(", ")}',
              style: const TextStyle(
                  fontSize: 12.5, color: AppColors.textSecondary),
            ),
          ],
          if ((context.patternsNote ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('"${context.patternsNote!.trim()}"',
                style: const TextStyle(
                    fontSize: 12.5,
                    fontStyle: FontStyle.italic,
                    color: AppColors.textSecondary)),
          ],
        ],
      ),
    );
  }
}

class _ProtectiveBlock extends StatelessWidget {
  const _ProtectiveBlock({required this.items});
  final List<(FamilyPerson, List<RelationalNeed>)> items;

  @override
  Widget build(BuildContext context) {
    return _Block(
      title: 'Recursos e Fatores Protetores',
      subtitle:
          'Pessoas e relações associadas a apoio, segurança, aceitação, '
          'incentivo e cuidado.',
      child: Column(
        children: [
          for (final (person, needs) in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.shield_outlined,
                          size: 16, color: Color(0xFF2E7D6B)),
                      const SizedBox(width: 6),
                      Text(person.fullName,
                          style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navy)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(needs.map((n) => n.label).join(', '),
                      style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                          height: 1.35)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _WrapChips extends StatelessWidget {
  const _WrapChips({required this.labels});
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final l in labels)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFEEF2F7),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(l,
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navy)),
          ),
      ],
    );
  }
}

/// Botão com guard de duplo-toque para navegação via [context.push].
/// Evita o erro `keyReservation.contains(key)` causado por duplas chamadas ao
/// navigator antes da animação de transição completar.
class _NavGuardButton extends StatefulWidget {
  const _NavGuardButton.outlined({
    required this.route,
    required this.icon,
    required this.label,
  }) : _variant = _Variant.outlined;

  const _NavGuardButton.text({
    required this.route,
    required this.icon,
    required this.label,
  }) : _variant = _Variant.text;

  final String route;
  final IconData icon;
  final String label;
  final _Variant _variant;

  @override
  State<_NavGuardButton> createState() => _NavGuardButtonState();
}

enum _Variant { outlined, text }

class _NavGuardButtonState extends State<_NavGuardButton> {
  bool _navigating = false;

  Future<void> _push() async {
    if (_navigating || !mounted) return;
    setState(() => _navigating = true);
    try {
      await context.push(widget.route);
    } finally {
      if (mounted) setState(() => _navigating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final icon = Icon(widget.icon, size: 18);
    final label = Text(widget.label);
    final onPressed = _navigating ? null : _push;

    return switch (widget._variant) {
      _Variant.outlined => OutlinedButton.icon(
          onPressed: onPressed,
          icon: icon,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
          ),
          label: label,
        ),
      _Variant.text => TextButton.icon(
          onPressed: onPressed,
          icon: icon,
          label: label,
        ),
    };
  }
}
