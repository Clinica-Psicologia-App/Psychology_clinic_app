import 'package:flutter/material.dart';

import '../../../../core/theme/app_animations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../patients/domain/psychologist_alert.dart';
import '../../../patients/presentation/widgets/home_tones.dart';

/// Notificações do início da psicóloga no celular: até três numa trilha, com o
/// contador e "Ver todas (N)" no título.
class HomeNotificationsCard extends StatefulWidget {
  const HomeNotificationsCard({
    super.key,
    required this.alerts,
    required this.styleOf,
    required this.onOpen,
  });

  final List<PsychologistAlert> alerts;

  /// Ícone e acento de cada tipo (os mesmos do desktop).
  final ({IconData icon, Color accent}) Function(PsychologistAlertKind) styleOf;
  final void Function(PsychologistAlert) onOpen;

  @override
  State<HomeNotificationsCard> createState() => _HomeNotificationsCardState();
}

class _HomeNotificationsCardState extends State<HomeNotificationsCard>
    with SingleTickerProviderStateMixin {
  static const _initialCount = 3;
  static const _step = 110;

  bool _expanded = false;

  /// A trilha desce e os nós acendem, uma vez.
  late final AnimationController _entry;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _entry = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150 + _step * 2 + 320),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppAnimations.shouldAnimate(context)) {
      _entry.value = 1;
    } else if (!_started) {
      _entry.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  Animation<double> _interval(int startMs, int lengthMs) {
    final total = _entry.duration!.inMilliseconds;
    return CurvedAnimation(
      parent: _entry,
      curve: Interval(
        (startMs / total).clamp(0.0, 1.0),
        ((startMs + lengthMs) / total).clamp(0.0, 1.0),
        curve: AppAnimations.enterCurve,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final alerts = widget.alerts;
    final hasMore = alerts.length > _initialCount;
    final visible = _expanded ? alerts : alerts.take(_initialCount).toList();
    final warning = homeTone(context, AppColors.warning);

    final title = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.notifications_outlined,
            size: 17, color: AppColors.warning),
        const SizedBox(width: 8),
        Flexible(
          child: Semantics(
            header: true,
            child: Text(
              'Notificações',
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          constraints: const BoxConstraints(minWidth: 22),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: warning.bg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '${alerts.length}',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelMedium?.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: warning.fg,
            ),
          ),
        ),
      ],
    );

    final seeAll = TextButton(
      key: const ValueKey('home-alerts-toggle'),
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        foregroundColor: warning.fg,
      ),
      onPressed: () => setState(() => _expanded = !_expanded),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _expanded ? 'Mostrar menos' : 'Ver todas (${alerts.length})',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 4),
          AnimatedRotation(
            turns: _expanded ? 0.5 : 0,
            duration: AppAnimations.resolve(context, AppAnimations.block),
            child: const Icon(Icons.expand_more_rounded, size: 16),
          ),
        ],
      ),
    );

    final trail = Stack(
      children: [
        if (visible.length > 1)
          Positioned(
            // Centro dos nós: 16 de margem + 14 de raio.
            left: 29,
            top: 24,
            bottom: 24,
            width: 2,
            child: ScaleTransition(
              alignment: Alignment.topCenter,
              scale: _interval(150, 500),
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.turquoise,
                      AppColors.blue,
                      AppColors.purple,
                    ],
                  ),
                ),
              ),
            ),
          ),
        Column(
          children: [
            for (final (index, alert) in visible.indexed)
              _NotificationRow(
                alert: alert,
                style: widget.styleOf(alert.kind),
                node: _interval(
                    150 + _step * (index > 2 ? 2 : index), 320),
                onTap: () => widget.onOpen(alert),
              ),
          ],
        ),
      ],
    );

    return Container(
      key: const ValueKey('home-notifications'),
      decoration: homeCardDecoration(context),
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, AppSpacing.md, 8, 0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                // Sem largura para os dois, "Ver todas" desce, à direita.
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final narrow = constraints.maxWidth <
                        MediaQuery.textScalerOf(context).scale(300);
                    return Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        title,
                        if (hasMore)
                          narrow
                              ? Align(
                                  alignment: Alignment.centerRight,
                                  child: seeAll,
                                )
                              : seeAll,
                      ],
                    );
                  },
                ),
              ),
            ),
            // Com duração zero o AnimatedSize quebra o layout: sem movimento,
            // a lista entra direto.
            if (AppAnimations.shouldAnimate(context))
              AnimatedSize(
                duration: AppAnimations.block,
                curve: AppAnimations.standardCurve,
                alignment: Alignment.topCenter,
                child: trail,
              )
            else
              trail,
          ],
        ),
      ),
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({
    required this.alert,
    required this.style,
    required this.node,
    required this.onTap,
  });

  final PsychologistAlert alert;
  final ({IconData icon, Color accent}) style;
  final Animation<double> node;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = homeTone(context, style.accent);

    return Semantics(
      // A leitura visual divide nome, assunto e prazo em três textos; o leitor
      // de tela ouve a frase inteira. A ação de toque fica no mesmo nó.
      label: alert.message,
      excludeSemantics: true,
      button: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 14, 2),
          child: ConstrainedBox(
            // Com o respiro, 48 de toque.
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              children: [
                ScaleTransition(
                  scale: node,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: tone.bg,
                      shape: BoxShape.circle,
                      // Separa o nó da linha da trilha.
                      border: Border.all(
                          color: theme.colorScheme.surface,
                          width: 3,
                          strokeAlign: BorderSide.strokeAlignOutside),
                    ),
                    child: Icon(style.icon, size: 15, color: tone.fg),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              alert.patientName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontSize: 13,
                                height: 1.3,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 1),
                            decoration: BoxDecoration(
                              color: tone.bg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              alert.pillLabel,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: tone.fg,
                              ),
                            ),
                          ),
                        ],
                      ),
                      // Uma linha só: o assunto comprido encolhe, sem cortar.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          alert.subtitleLabel,
                          maxLines: 1,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11.5,
                            height: 1.3,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
