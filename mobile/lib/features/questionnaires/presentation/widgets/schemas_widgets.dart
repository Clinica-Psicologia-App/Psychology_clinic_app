import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../clinical_dashboard/domain/consolidated_domain_group.dart';
import '../../../clinical_dashboard/domain/consolidated_schema_row.dart';
import '../../../clinical_dashboard/presentation/widgets/clinical_dashboard_widgets.dart'
    show ConsolidatedActivationSheet;
import '../../../results/domain/schema_activation.dart';
import '../../../../shared/widgets/clay_card.dart';

/// Escala do YSQ (1 a 6) quando o instrumento não informa outra.
const double kSchemasDefaultScaleMax = 6;

/// "4,6" (vírgula, uma casa).
String schemaScoreText(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

/// Barra de pontuação com a marca do limiar de ativação. Escala 1 a 6.
class SchemaScoreBar extends StatelessWidget {
  const SchemaScoreBar({
    super.key,
    required this.score,
    required this.activated,
    this.scaleMax = kSchemasDefaultScaleMax,
    this.scaleMin = 1,
    this.showThreshold = true,
  });

  /// A marca do limiar só aparece para a psicóloga.
  final bool showThreshold;
  final double score;
  final bool activated;
  final double scaleMax;
  final double scaleMin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final span = (scaleMax - scaleMin).clamp(0.1, 100.0);
    final fraction = ((score - scaleMin) / span).clamp(0.0, 1.0);
    final cut =
        ((kSchemaActivationThreshold - scaleMin) / span).clamp(0.0, 1.0);
    final color = activated ? AppColors.purple : AppColors.disabled;
    return SizedBox(
      height: 10,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: w * fraction,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          if (showThreshold)
            Positioned(
              left: (w * cut).clamp(0.0, w - 1.5),
              top: -3,
              bottom: -3,
              width: 1.5,
              child: DecoratedBox(
                decoration:
                    BoxDecoration(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
        ]);
      }),
    );
  }
}

/// Linha de um esquema: nome, "Automático"/"Manual", barra e nota. Para a
/// psicóloga, tocar abre a marcação manual (a mesma folha de sempre).
class SchemaResultTile extends StatelessWidget {
  const SchemaResultTile({
    super.key,
    required this.schema,
    this.subtitle,
    this.onActivationChanged,
  });

  final ConsolidatedSchemaRow schema;

  /// Segunda linha (ex.: o domínio). Nulo = sem.
  final String? subtitle;
  final VoidCallback? onActivationChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activated = schema.isActivated;
    final auto = schema.isAutoActivated;
    final color = activated ? AppColors.purple : AppColors.disabled;
    final scaleMax = schema.scaleMax ?? kSchemasDefaultScaleMax;

    final label = !activated
        ? null
        : auto
            ? 'Automático'
            : 'Manual';

    final tile = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: activated
                    ? (auto ? color : color.withValues(alpha: 0.16))
                    : Colors.transparent,
                border: Border.all(
                    color: activated ? color : theme.colorScheme.outline,
                    width: 2),
              ),
              child: activated
                  ? Icon(auto ? Icons.lock_outline_rounded : Icons.touch_app,
                      size: 11, color: auto ? Colors.white : color)
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    schema.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: activated ? FontWeight.w700 : FontWeight.w400,
                      color: activated
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurfaceVariant,
                      height: 1.25,
                    ),
                  ),
                  if (label != null || subtitle != null)
                    Text(
                      [
                        if (label != null) label,
                        if (subtitle != null) subtitle!
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: activated
                            ? color
                            : theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: SchemaScoreBar(
                  score: schema.score,
                  activated: activated,
                  scaleMax: scaleMax),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 34,
              child: Text(
                schemaScoreText(schema.score),
                textAlign: TextAlign.right,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: activated ? color : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return InkWell(
      key: Key('schema_tile_${schema.code}'),
      borderRadius: BorderRadius.circular(10),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => ConsolidatedActivationSheet(
          schema: schema,
          onChanged: onActivationChanged,
        ),
      ),
      child: tile,
    );
  }
}

/// "Quando um esquema conta como ativado": régua 1–6 com a marca em 4,0 e as
/// três situações (Automático, Manual, Não ativado).
class SchemaActivationLegend extends StatelessWidget {
  const SchemaActivationLegend(
      {super.key, this.scaleMax = kSchemasDefaultScaleMax});

  final double scaleMax;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget item(Widget mark, String title, String text) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 22, child: Center(child: mark)),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: '$title: ',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    TextSpan(text: text),
                  ]),
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                ),
              ),
            ],
          ),
        );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.purple.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.purple.withValues(alpha: 0.25)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Quando um esquema conta como ativado',
                style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800, color: AppColors.purple)),
            const SizedBox(height: 10),
            Row(children: [
              Text('1', style: theme.textTheme.labelSmall),
              const SizedBox(width: 8),
              Expanded(
                child: SchemaScoreBar(
                    score: kSchemaActivationThreshold,
                    activated: true,
                    scaleMax: scaleMax),
              ),
              const SizedBox(width: 8),
              Text(scaleMax.toStringAsFixed(0),
                  style: theme.textTheme.labelSmall),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Marca em ${schemaScoreText(kSchemaActivationThreshold)} na régua de 1 a ${scaleMax.toStringAsFixed(0)}.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
            item(
              Container(
                width: 18,
                height: 18,
                decoration: const BoxDecoration(
                    shape: BoxShape.circle, color: AppColors.purple),
                child: const Icon(Icons.lock_outline_rounded,
                    size: 11, color: Colors.white),
              ),
              'Automático',
              'média ${schemaScoreText(kSchemaActivationThreshold)} ou mais. Não pode ser removido.',
            ),
            item(
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.purple.withValues(alpha: 0.16),
                  border: Border.all(color: AppColors.purple, width: 2),
                ),
                child: const Icon(Icons.touch_app,
                    size: 10, color: AppColors.purple),
              ),
              'Manual',
              'só abaixo de ${schemaScoreText(kSchemaActivationThreshold)}, quando você marca. A observação é opcional e privada.',
            ),
            item(
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border:
                      Border.all(color: theme.colorScheme.outline, width: 2),
                ),
              ),
              'Não ativado',
              'toque para marcar quando o caso clínico indicar.',
            ),
          ],
        ),
      ),
    );
  }
}

/// Um domínio de Young: nome inteiro (quebra de linha, sem cortar), a
/// necessidade central e "N de M ativados", com os esquemas por baixo.
class SchemaDomainBlock extends StatelessWidget {
  const SchemaDomainBlock({
    super.key,
    required this.domain,
    this.onActivationChanged,
  });

  final ConsolidatedDomainGroup domain;
  final VoidCallback? onActivationChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = domain.hasActivated ? AppColors.purple : AppColors.disabled;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 3,
              margin: const EdgeInsets.only(right: 10),
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(2)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          '${domain.numeral} · ${domain.name}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w800, height: 1.25),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        domain.activationLabel,
                        style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: domain.hasActivated
                                ? color
                                : theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  Text(
                    domain.coreNeed,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 4),
                  for (final s in domain.schemas)
                    SchemaResultTile(
                        schema: s, onActivationChanged: onActivationChanged),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cartão com cabeçalho (ícone, título, subtítulo e um selo à direita).
class SchemaSectionCard extends StatelessWidget {
  const SchemaSectionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
    this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClayCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, size: 18, color: theme.colorScheme.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(title,
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w800)),
                      ),
                      if (subtitle != null)
                        Text(subtitle!,
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                height: 1.35)),
                    ],
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}
