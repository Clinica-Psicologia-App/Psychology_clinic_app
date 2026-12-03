import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_severity.dart';
import '../../../../shared/widgets/esquema_core_logo.dart';
import '../../../../shared/widgets/homologation_ui.dart';
import '../../../../shared/widgets/icon_optics.dart';
import '../../../profile/domain/avatar_config.dart';
import '../../../profile/domain/avatar_type.dart';
import '../../../profile/domain/profile_role.dart';
import '../../../personality_assessment/presentation/personality_domain_colors.dart';
import '../../../profile/presentation/widgets/user_avatar.dart';
import '../../domain/mental_case_map.dart';
import '../mental_map_node_state.dart';
import '../../domain/mental_map_case_summary.dart';
import '../../domain/mental_map_node_detail.dart';
import '../../domain/mental_map_validation_summary.dart';
import 'glass/map_night.dart';
import 'mental_map_art_icon.dart';
import 'package:terapia_esquema/shared/widgets/clay_card.dart';

/// Converte a severityColorKey do backend para uma cor concreta de UI.
Color _resolveSeverityDotColor(String? key, Color fallback) {
  final severity = AppSeverity.fromColorKey(key);
  return severity.hasSeverity ? severity.color : fallback;
}

class MentalMapDisclaimerBanner extends StatelessWidget {
  const MentalMapDisclaimerBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return const MapInfoBanner(
      title: 'Visão integrada',
      icon: Icons.hub_outlined,
      message: 'Mapa mental em construção. Esta visão organiza informações '
          'registradas, mas não substitui avaliação clínica.',
    );
  }
}

class MentalMapSectionCard extends StatelessWidget {
  const MentalMapSectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.isEmpty,
    required this.emptyMessage,
    required this.child,
    this.emptyHint,
    this.onViewDetails,
    this.accent = kMapTeal,
  });

  final String title;
  final IconData icon;
  final bool isEmpty;
  final String emptyMessage;
  final String? emptyHint;
  final Widget child;
  final VoidCallback? onViewDetails;

  /// Cor do módulo (mini-nó, linha de luz e halo do painel).
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return MapReveal(
      child: GlassPanel(
        accent: accent,
        margin: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MapSectionHeader(icon: icon, title: title, accent: accent),
            const SizedBox(height: 16),
            if (isEmpty)
              MapEmptyPanel(
                icon: icon,
                title: 'Nada por aqui ainda',
                message: emptyMessage,
                hint: emptyHint,
              )
            else
              child,
            if (onViewDetails != null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onViewDetails,
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Ver detalhes'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class MentalMapScoreHighlightTile extends StatelessWidget {
  const MentalMapScoreHighlightTile({
    super.key,
    required this.name,
    required this.code,
    required this.kind,
    required this.displayScore,
    this.score,
    this.maxScore,
    this.severityColorKey,
    this.neutral,
  });

  /// Paciente: tom único (sem severidade); a cor da severidade é ignorada.
  final Color? neutral;

  final String name;

  /// Código técnico (chave lógica); não é exibido.
  final String code;
  final String kind;
  final String displayScore;
  final double? score;

  /// Máximo real do instrumento; sem ele não há trilha.
  final double? maxScore;
  final String? severityColorKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final severity = mapSeverityOf(severityColorKey);
    final tone = neutral ??
        (severity.hasSeverity ? severity.color : theme.colorScheme.primary);
    final fraction = mapTrailFraction(score, maxScore);
    final nameText = Text(
      name,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w500,
      ),
    );

    if (score == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: nameText),
            Text(
              displayScore,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: nameText),
              const SizedBox(width: 8),
              ScoreBadge(
                text: mapFormatNumber(score!),
                suffix: maxScore == null || maxScore! <= 0
                    ? null
                    : 'de ${mapFormatNumber(maxScore!)}',
                color: tone,
              ),
            ],
          ),
          if (fraction != null)
            LightTrailBar(
              fraction: fraction,
              color: tone,
              glow: fraction,
              compact: true,
            ),
        ],
      ),
    );
  }
}

class MentalMapCaseSummaryCard extends StatelessWidget {
  const MentalMapCaseSummaryCard({
    super.key,
    required this.summary,
  });

  final MentalMapCaseSummary summary;

  @override
  Widget build(BuildContext context) {
    return MentalMapSectionCard(
      title: 'Síntese clínica',
      icon: Icons.psychology_alt_outlined,
      accent: kMapViolet,
      isEmpty: !summary.hasContent,
      emptyMessage:
          'Ainda não há material suficiente para consolidar a síntese.',
      emptyHint: 'Preencha anamnese, demandas e instrumentos clínicos.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_hasText(summary.therapyDemands))
            _SummaryTextBlock(
              title: 'Demandas terapêuticas',
              body: summary.therapyDemands!,
            ),
          if (_hasText(summary.currentLifeContext))
            _SummaryTextBlock(
              title: 'Contexto de vida atual',
              body: summary.currentLifeContext!,
            ),
          if (_hasText(summary.intakeSummary))
            _SummaryTextBlock(
              title: 'Síntese inicial',
              body: summary.intakeSummary!,
            ),
          if (summary.centralHypotheses.isNotEmpty)
            _SummaryChipBlock(
              title: 'Hipóteses centrais',
              accent: kMapViolet,
              items: summary.centralHypotheses,
            ),
          if (summary.currentFocuses.isNotEmpty)
            _SummaryChipBlock(
              title: 'Focos atuais de acompanhamento',
              accent: kMapTeal,
              items: summary.currentFocuses,
            ),
        ],
      ),
    );
  }
}

class _SummaryTextBlock extends StatelessWidget {
  const _SummaryTextBlock({
    required this.title,
    required this.body,
  });

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 6),
          Text(body),
        ],
      ),
    );
  }
}

class _SummaryChipBlock extends StatelessWidget {
  const _SummaryChipBlock({
    required this.title,
    required this.items,
    required this.accent,
  });

  final String title;
  final List<String> items;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in items) StarChip(label: item, accent: accent),
            ],
          ),
        ],
      ),
    );
  }
}

bool _hasText(String? value) {
  return value != null && value.trim().isNotEmpty;
}

class MentalMapValidationBanner extends StatelessWidget {
  const MentalMapValidationBanner({
    super.key,
    required this.summary,
  });

  final MentalMapValidationSummary summary;

  @override
  Widget build(BuildContext context) {
    return MapInfoBanner(
      title: summary.title,
      icon: Icons.verified_user_outlined,
      message: summary.message,
    );
  }
}

class MentalMapVisualHub extends StatelessWidget {
  const MentalMapVisualHub({
    super.key,
    required this.caseMap,
    required this.nodes,
  });

  final MentalCaseMap caseMap;
  final List<MentalMapHubNodeData> nodes;

  @override
  Widget build(BuildContext context) {
    return ClayCard(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const HomologationSectionHeader(
              icon: Icons.hub_outlined,
              title: 'Formulação visual do caso',
              subtitle: 'Núcleo clínico e contexto terapêutico',
            ),
            const SizedBox(height: 16),
            MentalMapRadialHub(
              center: caseMap.center,
              nodes: nodes,
            ),
          ],
        ),
      ),
    );
  }
}

class MentalMapRadialHub extends StatelessWidget {
  const MentalMapRadialHub({
    super.key,
    required this.center,
    required this.nodes,
  });

  final MentalCaseMapCenter center;
  final List<MentalMapHubNodeData> nodes;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (width < 600) {
          return _MentalMapMobileOrbit(nodes: nodes, center: center);
        }

        final hubHeight = (width * 0.9).clamp(360.0, 520.0);
        final centerSize = (width * 0.34).clamp(124.0, 164.0);
        final nodeWidth = (width * 0.27).clamp(112.0, 144.0);
        final nodeHeight = (hubHeight * 0.22).clamp(90.0, 116.0);
        final centerX = (width - centerSize) / 2;
        final centerY = (hubHeight - centerSize) / 2;

        final topY = 8.0;
        final upperY = hubHeight * 0.18;
        final lowerY = hubHeight * 0.58;
        final bottomY = hubHeight - nodeHeight - 8;
        final leftX = 0.0;
        final centerNodeX = (width - nodeWidth) / 2;
        final rightX = width - nodeWidth;

        final nodeMap = <String, MentalMapHubNodeData>{
          for (final node in nodes) node.id: node,
        };

        // Posições compartilhadas entre o painter de conexões e os
        // Positioned dos nodos — a mesma fonte alimenta os dois.
        final slotPositions = <String, Rect>{
          'schemas': Rect.fromLTWH(centerNodeX, topY, nodeWidth, nodeHeight),
          'modes': Rect.fromLTWH(rightX, upperY, nodeWidth, nodeHeight),
          'problems': Rect.fromLTWH(rightX, lowerY, nodeWidth, nodeHeight),
          'goals': Rect.fromLTWH(centerNodeX, bottomY, nodeWidth, nodeHeight),
          'attachment': Rect.fromLTWH(leftX, upperY, nodeWidth, nodeHeight),
          'coping':
              Rect.fromLTWH(leftX, hubHeight * 0.36, nodeWidth, nodeHeight),
          'parental': Rect.fromLTWH(leftX, lowerY, nodeWidth, nodeHeight),
          'history': Rect.fromLTWH(leftX, bottomY, nodeWidth, nodeHeight),
          'personality': Rect.fromLTWH(rightX, bottomY, nodeWidth, nodeHeight),
        };

        return SizedBox(
          key: const ValueKey('mental-map-radial-layout'),
          width: width,
          height: hubHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: _HubConnections(
                  hubCenter: Offset(
                    centerX + centerSize / 2,
                    centerY + centerSize / 2,
                  ),
                  hubRadius: centerSize / 2,
                  targets: [
                    for (final entry in slotPositions.entries)
                      if (nodeMap[entry.key] case final node?)
                        _hubTarget(entry.value, node),
                  ],
                ),
              ),
              Positioned(
                left: centerX,
                top: centerY,
                width: centerSize,
                height: centerSize,
                child: _MentalMapHubCenter(center: center),
              ),
              for (final entry in slotPositions.entries)
                if (nodeMap[entry.key] case final node?)
                  Positioned(
                    left: entry.value.left,
                    top: entry.value.top,
                    width: entry.value.width,
                    height: entry.value.height,
                    child: _MentalMapOrbitNode(data: node, large: true),
                  ),
            ],
          ),
        );
      },
    );
  }
}

/// Distância que o fluxo percorre a cada ciclo do controller. Todos os
/// espaçamentos de [flowSpacingFor] dividem este valor — condição para o
/// laço não dar salto quando o controller volta de 1 para 0.
const double _flowCycleDistance = 60;

/// Espaçamento entre as partículas da fibra. A velocidade é a mesma em
/// todas as conexões; o que muda é a distância entre as partículas, então a
/// densidade do fluxo lê como quantidade de registros sem precisar de número.
///
/// Todo valor devolvido aqui precisa dividir [flowCycleDistance] — é o que
/// impede o laço de dar um salto quando o controller volta de 1 para 0.
@visibleForTesting
double flowSpacingFor(int itemCount) {
  if (itemCount >= 3) return 12;
  if (itemCount == 2) return 15;
  if (itemCount == 1) return 20;
  return 30;
}

/// Exposto para o teste conferir a divisibilidade citada acima.
@visibleForTesting
const double flowCycleDistance = _flowCycleDistance;

/// Anchor do nodo para o painter de conexões: o círculo do nodo fica
/// centralizado horizontalmente e um pouco acima do centro vertical da sua
/// caixa (a Column reserva espaço abaixo para o rótulo).
_HubConnectionTarget _hubTarget(
  Rect box,
  MentalMapHubNodeData node, {
  Offset? center,
  double radius = 32,
}) {
  return _HubConnectionTarget(
    center: center ?? Offset(box.center.dx, box.top + box.height * 0.42),
    radius: radius,
    isFilled: node.isFilled,
    color: node.severityColor ?? node.accentColor,
    // Só quem tem registro conduz fluxo: área vazia fica com a fibra
    // tênue e parada, e o contraste vira a informação.
    flowSpacing: node.isFilled ? flowSpacingFor(node.items.length) : null,
  );
}

/// Desenha as linhas do núcleo até cada nodo, parando na borda do círculo —
/// nunca atravessando o ícone ou o rótulo. Nodos preenchidos ganham conexão
/// mais presente com um micro-nodo no ponto médio; vazios ficam tênues.
class _HubConnectionsPainter extends CustomPainter {
  const _HubConnectionsPainter({
    required this.hubCenter,
    required this.hubRadius,
    required this.targets,
    this.flowPhase = 0,
  });

  final Offset hubCenter;
  final double hubRadius;
  final List<_HubConnectionTarget> targets;

  /// Avanço do fluxo, de 0 a 1 por ciclo do controller.
  final double flowPhase;

  @override
  void paint(Canvas canvas, Size size) {
    for (final target in targets) {
      final direction = target.center - hubCenter;
      final distance = direction.distance;
      // Só pula em caso degenerado (nodo praticamente sobre o centro do
      // hub) — nunca por estarem "próximos": alguns nodos deste layout
      // ficam a menos de hubRadius+targetRadius de distância, e ainda
      // assim precisam de uma linha (curta) até a borda do círculo.
      if (distance < 1) continue;
      final unit = direction / distance;
      final start = hubCenter + unit * hubRadius;
      // Garante que o fim da linha nunca fique mais perto do centro do
      // que o início — quando o nodo está muito próximo, a linha encolhe
      // até um ponto, mas nunca "volta" para dentro do círculo do hub.
      final endDistance = (distance - target.radius).clamp(hubRadius, distance);
      final end = hubCenter + unit * endDistance;

      // Curva suave em vez de linha reta — mesma organicidade da
      // constelação da marca. O ponto de controle é deslocado
      // perpendicularmente à linha direta.
      final normal = Offset(-unit.dy, unit.dx);
      final mid = Offset.lerp(start, end, 0.5)!;
      final control = mid + normal * (distance * 0.07);

      final color = target.isFilled ? target.color : AppColors.turquoise;
      final alpha = target.isFilled ? 0.45 : 0.24;

      final linePaint = Paint()
        ..color = color.withValues(alpha: alpha)
        ..strokeWidth = target.isFilled ? 1.8 : 1.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
      canvas.drawPath(path, linePaint);

      final dotPaint = Paint()..color = color.withValues(alpha: alpha + 0.2);
      canvas.drawCircle(start, 2.2, dotPaint);

      if (target.flowSpacing case final spacing?) {
        _paintFlow(canvas, path, spacing, color);
      } else {
        // Sem fluxo, o micro-nodo do meio dá alguma presença à fibra
        // apagada. Com fluxo ele só competiria com as partículas.
        canvas.drawCircle(control, 2.4, dotPaint);
      }
    }
  }

  /// Distribui partículas ao longo da fibra e as desloca em direção ao
  /// núcleo. As posições são `i * spacing - phase`: quando `phase` completa
  /// um `spacing`, o conjunto coincide com o do início, então o laço fecha
  /// sem salto visível.
  void _paintFlow(Canvas canvas, Path path, double spacing, Color color) {
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final metric = metrics.first;
    final length = metric.length;
    // Fibra curta demais não mostra fluxo — vira um borrão piscando.
    if (length < 12) return;

    final phase = (flowPhase * _flowCycleDistance) % spacing;
    final dot = Paint()..style = PaintingStyle.fill;

    for (var i = 0;; i++) {
      final distance = i * spacing - phase;
      if (distance > length) break;
      if (distance < 0) continue;
      final tangent = metric.getTangentForOffset(distance);
      if (tangent == null) continue;
      // Sem o esmaecimento nas pontas a partícula aparece e some de
      // estalo, o que denuncia o truque.
      final edge = math.min(distance, length - distance);
      final fade = (edge / 8).clamp(0.0, 1.0);
      dot.color = color.withValues(alpha: 0.9 * fade);
      canvas.drawCircle(tangent.position, 1.9, dot);
    }
  }

  @override
  bool shouldRepaint(_HubConnectionsPainter oldDelegate) =>
      oldDelegate.hubCenter != hubCenter ||
      oldDelegate.hubRadius != hubRadius ||
      oldDelegate.flowPhase != flowPhase ||
      !listEquals(oldDelegate.targets, targets);
}

class _HubConnectionTarget {
  const _HubConnectionTarget({
    required this.center,
    required this.radius,
    required this.isFilled,
    required this.color,
    this.flowSpacing,
  });

  final Offset center;
  final double radius;
  final bool isFilled;
  final Color color;

  /// Distância entre as partículas do fluxo. `null` = fibra sem fluxo.
  final double? flowSpacing;

  @override
  bool operator ==(Object other) =>
      other is _HubConnectionTarget &&
      other.center == center &&
      other.radius == radius &&
      other.isFilled == isFilled &&
      other.color == color &&
      other.flowSpacing == flowSpacing;

  @override
  int get hashCode => Object.hash(center, radius, isFilled, color, flowSpacing);
}

/// Envolve o painter das conexões com o controller do fluxo. Existe como
/// widget próprio porque os dois layouts (mobile e largo) precisam da mesma
/// animação, e o layout largo é stateless.
class _HubConnections extends StatefulWidget {
  const _HubConnections({
    required this.hubCenter,
    required this.hubRadius,
    required this.targets,
  });

  final Offset hubCenter;
  final double hubRadius;
  final List<_HubConnectionTarget> targets;

  @override
  State<_HubConnections> createState() => _HubConnectionsState();
}

class _HubConnectionsState extends State<_HubConnections>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flow;

  @override
  void initState() {
    super.initState();
    _flow = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Com "reduzir movimento" o fluxo congela, mas as partículas continuam
    // desenhadas: a densidade segue informando a quantidade de registros,
    // que é o dado — só o movimento é supérfluo.
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _flow
        ..stop()
        ..value = 0;
    } else if (!_flow.isAnimating) {
      _flow.repeat();
    }
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _flow,
          builder: (context, _) => CustomPaint(
            size: Size.infinite,
            painter: _HubConnectionsPainter(
              hubCenter: widget.hubCenter,
              hubRadius: widget.hubRadius,
              targets: widget.targets,
              flowPhase: _flow.value,
            ),
          ),
        ),
      ),
    );
  }
}

class _MentalMapMobileOrbit extends StatefulWidget {
  const _MentalMapMobileOrbit({
    required this.nodes,
    required this.center,
  });

  final List<MentalMapHubNodeData> nodes;
  final MentalCaseMapCenter center;

  @override
  State<_MentalMapMobileOrbit> createState() => _MentalMapMobileOrbitState();
}

class _MentalMapMobileOrbitState extends State<_MentalMapMobileOrbit>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A flutuação ambiente dos nodos também obedece a "reduzir movimento".
    // Ela é puramente decorativa — diferente do fluxo, onde as partículas
    // seguem desenhadas porque a densidade é o dado.
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _controller
        ..stop()
        ..value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nodeMap = <String, MentalMapHubNodeData>{
      for (final node in widget.nodes) node.id: node,
    };

    // Layout polar: todos os nodos à mesma distância do núcleo. O Alignment
    // que havia antes deixava os de cima e os de baixo a distâncias
    // diferentes (o rótulo sob o círculo desloca a âncora para cima), e as
    // fibras acabavam com 0 a 8px — sem percurso para o fluxo correr.
    const slotIds = [
      'schemas',
      'modes',
      'problems',
      'personality',
      'attachment',
      'goals',
      'coping',
    ];
    final slots = [
      for (var i = 0; i < slotIds.length; i++)
        (id: slotIds[i], angleDeg: -90 + i * 360 / slotIds.length),
    ];

    const nodeWidth = 84.0;
    const nodeDiameter = 44.0;
    const hubDiameter = 88.0;
    const floatAmplitude = 4.0;
    // Reserva a altura real do rótulo, inclusive com texto ampliado, sem
    // reduzir a fonte nem comprimir o círculo para caber na caixa antiga.
    final labelPainter = TextPainter(
      text: TextSpan(
        text: 'Ág',
        style:
            theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final labelHeight = labelPainter.height;
    labelPainter.dispose();
    final nodeHeight = math.max(72.0, nodeDiameter + 6 + labelHeight);
    final boxHeight = 300.0 + 2 * (nodeHeight - 72.0 + floatAmplitude);
    // Onde o círculo cai dentro da caixa do nodo: a Column centraliza
    // [círculo, espaço, rótulo], então o círculo fica acima do meio.
    final circleAnchor =
        (nodeHeight - (nodeDiameter + 6 + labelHeight)) / 2 + nodeDiameter / 2;

    final activeCount = widget.nodes.where((node) => node.isFilled).length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final hubCenter = Offset(width / 2, boxHeight / 2);
        // Raio limitado pelo que cabe embaixo (rótulo do nodo inferior) e
        // pelas laterais (nodos a ±30° da horizontal).
        final radius = math.min(
          103.0,
          math.min(
            boxHeight / 2 - (nodeHeight - circleAnchor) - floatAmplitude,
            (width / 2 - nodeWidth / 2) /
                slots
                    .map(
                        (slot) => math.cos(slot.angleDeg * math.pi / 180).abs())
                    .reduce(math.max),
          ),
        );

        final circleCenters = <String, Offset>{
          for (final slot in slots)
            slot.id: hubCenter +
                Offset(
                  radius * math.cos(slot.angleDeg * math.pi / 180),
                  radius * math.sin(slot.angleDeg * math.pi / 180),
                ),
        };

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              key: const ValueKey('mental-map-connected-list'),
              height: boxHeight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Center(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.navy.withValues(alpha: 0.06),
                          ),
                        ),
                        child: SizedBox.square(dimension: radius * 2),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: _HubConnections(
                      hubCenter: hubCenter,
                      hubRadius: hubDiameter / 2,
                      targets: [
                        for (final slot in slots)
                          if (nodeMap[slot.id] case final node?)
                            _hubTarget(
                              Rect.zero,
                              node,
                              center: circleCenters[slot.id],
                              radius: nodeDiameter / 2 + 2,
                            ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: hubCenter.dx - hubDiameter / 2,
                    top: hubCenter.dy - hubDiameter / 2,
                    width: hubDiameter,
                    height: hubDiameter,
                    child: _MentalMapHubCenter(
                      center: widget.center,
                      compactSummary: activeCount == 1
                          ? '1 área ativa'
                          : '$activeCount áreas ativas',
                    ),
                  ),
                  for (var i = 0; i < slots.length; i++)
                    if (nodeMap[slots[i].id] case final node?)
                      () {
                        // O rótulo vai para o lado oposto ao núcleo. Só o
                        // nodo do topo precisa disso: nele a fibra desce
                        // reta e passaria exatamente por cima do texto.
                        final labelAbove =
                            math.sin(slots[i].angleDeg * math.pi / 180) < -0.7;
                        final anchor = labelAbove
                            ? nodeHeight - circleAnchor
                            : circleAnchor;
                        return Positioned(
                          left: circleCenters[slots[i].id]!.dx - nodeWidth / 2,
                          top: circleCenters[slots[i].id]!.dy - anchor,
                          width: nodeWidth,
                          height: nodeHeight,
                          child: AnimatedBuilder(
                            animation: _controller,
                            builder: (context, child) => Transform.translate(
                              offset: Offset(
                                0,
                                math.sin((_controller.value * math.pi) + i) *
                                    floatAmplitude,
                              ),
                              child: child,
                            ),
                            child: _MentalMapOrbitNode(
                              data: node,
                              diameter: nodeDiameter,
                              labelAbove: labelAbove,
                            ),
                          ),
                        );
                      }(),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // O núcleo encolheu para abrir percurso para o fluxo, então
            // estas três leituras saíram de dentro dele para cá — mudaram
            // de lugar, não foram removidas.
            Text(
              [
                widget.center.activeProblemsLabel,
                widget.center.activeGoalsLabel,
                widget.center.lastCheckInLabel,
              ].join(' · '),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        );
      },
    );
  }
}

// Correção de centramento óptico dos glifos — fonte única em icon_optics.dart,
// compartilhada com os estados vazios (HomologationEmptyPanel). Ver a medição
// em test/tools/measure_icon_drift.dart.
Offset _opticalNudgeFor(IconData icon, double size) =>
    opticalIconNudge(icon, size);

class _MentalMapOrbitNode extends StatelessWidget {
  const _MentalMapOrbitNode({
    required this.data,
    this.diameter = 56,
    this.large = false,
    this.labelAbove = false,
  });

  final MentalMapHubNodeData data;
  final double diameter;
  final bool large;

  /// Coloca o rótulo acima do círculo. No nodo do topo a fibra desce reta
  /// do círculo até o núcleo e passaria por baixo do texto — o rótulo tem
  /// de ficar do lado oposto ao centro.
  final bool labelAbove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Severity overrides the border/fill when available; icon/text keep
    // accentColor to preserve the node's visual identity.
    final effectiveRingColor = data.isFilled
        ? (data.severityColor ?? data.accentColor)
        : theme.colorScheme.outlineVariant;
    final textColor =
        data.isFilled ? data.accentColor : theme.colorScheme.onSurfaceVariant;

    final iconSize = large ? 26.0 : 22.0;

    // Nodo com registro ganha o ícone multicolor desenhado; vazio continua
    // com o glifo Material esmaecido, mantendo intacta a leitura de
    // "adormecido" que o fluxo apagado já reforça.
    final art = data.isFilled ? MentalMapArt.forNodeId(data.id) : null;
    final Widget iconChild = art != null
        ? MentalMapArtIcon(art: art, size: iconSize)
        : Transform.translate(
            offset: _opticalNudgeFor(data.icon, iconSize),
            child: Icon(
              data.icon,
              color: data.isFilled ? data.accentColor : effectiveRingColor,
              size: iconSize,
            ),
          );

    final circle = AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: data.isFilled
            ? effectiveRingColor.withValues(alpha: 0.14)
            : Colors.transparent,
        border: Border.all(
          color: effectiveRingColor,
          width: data.isFilled ? 2 : 1.5,
        ),
        boxShadow: data.isFilled
            ? [
                BoxShadow(
                  color: effectiveRingColor.withValues(alpha: 0.22),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ]
            : const [],
      ),
      child: Center(child: iconChild),
    );

    final label = Text(
      data.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: theme.textTheme.labelSmall?.copyWith(
        color: textColor,
        fontWeight: data.isFilled ? FontWeight.w700 : FontWeight.w600,
      ),
    );

    return InkWell(
      key: ValueKey('mental-map-${data.id}'),
      onTap: data.onTap,
      borderRadius: BorderRadius.circular(22),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: labelAbove
            ? [label, const SizedBox(height: 6), circle]
            : [circle, const SizedBox(height: 6), label],
      ),
    );
  }
}

class MentalMapHubNodeData {
  const MentalMapHubNodeData({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.items,
    required this.emptyLabel,
    required this.icon,
    required this.accentColor,
    required this.isFilled,
    required this.visualState,
    this.severityColor,
    this.onTap,
    this.openDetail,
  });

  final String id;
  final String title;
  final String subtitle;
  final List<String> items;
  final String emptyLabel;
  final IconData icon;
  final Color accentColor;

  /// Cor clínica de severidade resolvida (null = sem dados ou vazio).
  final Color? severityColor;
  final bool isFilled;
  final MentalMapNodeVisualState visualState;
  final VoidCallback? onTap;

  /// Abre a folha de detalhe do nó e completa quando ela fecha (a constelação
  /// usa isso para soltar o foco). Quando nulo, vale [onTap].
  final Future<void> Function()? openDetail;

  bool get isEmpty => items.isEmpty;
}

class MentalMapHubNode extends StatelessWidget {
  const MentalMapHubNode({
    super.key,
    required this.data,
  });

  final MentalMapHubNodeData data;

  Color _stateColor(
    MentalMapNodeVisualState state,
    Color accent,
    ThemeData theme,
  ) {
    return switch (state) {
      MentalMapNodeVisualState.filled => accent,
      MentalMapNodeVisualState.partial => AppColors.warning,
      MentalMapNodeVisualState.pending => theme.colorScheme.onSurfaceVariant,
      MentalMapNodeVisualState.blocked => theme.colorScheme.error,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxHeight = constraints.maxHeight;
        final visibleItems = maxHeight < 104
            ? 1
            : maxHeight < 128
                ? 2
                : 3;

        return Material(
          color: data.accentColor.withValues(alpha: data.isFilled ? 0.1 : 0.05),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(
              color: data.isFilled
                  ? data.accentColor
                  : data.accentColor.withValues(alpha: 0.45),
              width: data.isFilled ? 1.6 : 1,
              strokeAlign: BorderSide.strokeAlignOutside,
            ),
          ),
          child: InkWell(
            onTap: data.onTap,
            borderRadius: BorderRadius.circular(22),
            child: Stack(
              children: [
                if (!data.isFilled)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _DashedBorderPainter(
                        color: data.accentColor.withValues(alpha: 0.35),
                        borderRadius: 22,
                      ),
                    ),
                  ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(data.icon, color: data.accentColor, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              data.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                height: 1.1,
                              ),
                            ),
                          ),
                          Icon(
                            mentalMapNodeStateIcon(data.visualState),
                            size: 14,
                            semanticLabel:
                                mentalMapNodeStateLabel(data.visualState),
                            color: _stateColor(
                                data.visualState, data.accentColor, theme),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        mentalMapNodeStateLabel(data.visualState),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: _stateColor(
                              data.visualState, data.accentColor, theme),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: data.isEmpty
                            ? Align(
                                alignment: Alignment.topLeft,
                                child: Text(
                                  data.emptyLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (final item
                                      in data.items.take(visibleItems))
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 2),
                                      child: Text(
                                        item,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: data.id == 'personality'
                                              ? personalitySummaryColor(item)
                                              : null,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MentalMapHubCenter extends StatelessWidget {
  const _MentalMapHubCenter({
    required this.center,
    this.compactSummary,
  });

  final MentalCaseMapCenter center;

  /// Quando presente, o núcleo entra em modo compacto: só o nome e este
  /// resumo. Usado no layout mobile, onde o círculo encolheu para abrir
  /// percurso de fibra — as três leituras longas vão para fora do círculo.
  final String? compactSummary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      // No modo compacto o círculo é só a foto — sem texto, a pedido da
      // clínica. O nome e a contagem de áreas seguem aqui para não sumirem
      // de quem navega por leitor de tela.
      label: compactSummary == null
          ? 'Paciente ${center.patientName}'
          : 'Paciente ${center.patientName}, $compactSummary',
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: [
              AppColors.turquoise.withValues(alpha: 0.18),
              theme.colorScheme.surfaceContainerHighest,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border:
              Border.all(color: AppColors.turquoise.withValues(alpha: 0.35)),
          boxShadow: [
            BoxShadow(
              color: AppColors.turquoise.withValues(alpha: 0.15),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.all(compactSummary == null ? 12 : 0),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (compactSummary != null) ...[
                  UserAvatar.parts(
                    fullName: center.patientName,
                    initials: center.initials,
                    role: ProfileRole.patient,
                    avatarType: _toAvatarType(center.avatarType),
                    photoUrl: center.photoUrl,
                    avatarConfig: AvatarConfig.fromJson(center.avatarConfig),
                    size: 88,
                  ),
                ] else ...[
                  const EsquemaCoreLogo.icon(size: 28),
                  const SizedBox(height: 6),
                  Text(
                    center.patientName,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    center.activeProblemsLabel,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    center.activeGoalsLabel,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    center.lastCheckInLabel,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

AvatarType _toAvatarType(MentalCaseMapAvatarType t) => switch (t) {
      MentalCaseMapAvatarType.photo => AvatarType.photo,
      MentalCaseMapAvatarType.custom => AvatarType.custom,
      MentalCaseMapAvatarType.initials => AvatarType.initials,
    };

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({
    required this.color,
    required this.borderRadius,
  });

  final Color color;
  final double borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(borderRadius),
    );

    const dashWidth = 5.0;
    const dashSpace = 4.0;
    final path = Path()..addRRect(rect);
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = distance + dashWidth;
        canvas.drawPath(
          metric.extractPath(distance, next.clamp(0, metric.length)),
          paint,
        );
        distance = next + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.borderRadius != borderRadius;
  }
}

Future<void> showMentalMapNodeDetailSheet({
  required BuildContext context,
  required MentalMapNodeDetail detail,
  required VoidCallback? onPrimaryTap,
  VoidCallback? onSecondaryTap,
  Widget? libraryLink,
  void Function(String itemKey)? onItemTap,
  Widget? Function(String itemKey)? itemTrailingBuilder,
  IconData? icon,
  Color? accent,
  String? stateLabel,
  bool showSeverity = true,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => MentalMapNodeDetailSheet(
      detail: detail,
      onPrimaryTap: onPrimaryTap,
      onSecondaryTap: onSecondaryTap,
      libraryLink: libraryLink,
      onItemTap: onItemTap,
      itemTrailingBuilder: itemTrailingBuilder,
      icon: icon,
      accent: accent,
      stateLabel: stateLabel,
      showSeverity: showSeverity,
    ),
  );
}

class MentalMapNodeDetailSheet extends StatelessWidget {
  const MentalMapNodeDetailSheet({
    super.key,
    required this.detail,
    required this.onPrimaryTap,
    this.onSecondaryTap,
    this.libraryLink,
    this.onItemTap,
    this.itemTrailingBuilder,
    this.icon,
    this.accent,
    this.stateLabel,
    this.showSeverity = true,
  });

  /// Ícone e cor do nó na constelação (o cabeçalho da folha repete o orbe).
  final IconData? icon;
  final Color? accent;

  /// Estado do nó ("Preenchido", "Parcial", "Pendente", "Bloqueado"); sem ele
  /// vale o que o detalhe sabe (Preenchido/Pendente).
  final String? stateLabel;

  /// Só a psicóloga vê a cor de severidade; a paciente vê um tom neutro único.
  final bool showSeverity;

  final MentalMapNodeDetail detail;
  final VoidCallback? onPrimaryTap;
  final VoidCallback? onSecondaryTap;
  final Widget? libraryLink;

  /// Quando presente, os itens com chave em [MentalMapNodeDetail.itemKeys]
  /// viram links (ex.: domínio de personalidade → facetas).
  final void Function(String itemKey)? onItemTap;

  /// Widget à direita de cada item com chave (ex.: botão "Ver card" do
  /// esquema). Quando devolve nulo, o item fica sem ação à direita.
  final Widget? Function(String itemKey)? itemTrailingBuilder;

  static final RegExp _scoreAtEnd =
      RegExp(r'^(.*\S)\s+(-?\d+(?:[.,]\d+)?)(?:/(\d+(?:[.,]\d+)?))?$');

  /// Rótulo de nível do domínio → chave de cor de severidade. Normaliza
  /// (minúsculas, sem acentos, hífen/espaços colapsados); desconhecido = null.
  static String? _levelColorKey(String label) {
    const from = 'áàâãäéèêëíìîïóòôõöúùûüç';
    const to = 'aaaaaeeeeiiiiooooouuuuc';
    var t = label.trim().toLowerCase();
    for (var i = 0; i < from.length; i++) {
      t = t.replaceAll(from[i], to[i]);
    }
    t = t.replaceAll(RegExp(r'\s*[-–—]\s*'), '-').replaceAll(RegExp(r'\s+'), ' ');
    return switch (t) {
      'baixo' => 'green',
      'moderado-baixo' => 'yellow',
      'moderado' => 'amber',
      'elevado' => 'orange',
      'muito elevado' => 'red',
      _ => null,
    };
  }

  /// "Nome — Rótulo" (o rótulo de severidade vira o badge, sem trilha).
  static final RegExp _labelAtEnd = RegExp(r'^(.*\S)\s+—\s+(.+)$');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final base = accent ?? theme.colorScheme.primary;
    // Paciente: tom único (cor de destaque do app), sem severidade.
    final tone = showSeverity ? base : theme.colorScheme.primary;
    final severity =
        mapSeverityOf(showSeverity ? detail.severityColorKey : null);
    final barTone = severity.hasSeverity ? severity.color : tone;
    final label = stateLabel ?? (detail.isFilled ? 'Preenchido' : 'Pendente');
    final isPersonality = detail.id == 'personality';

    // itens com escore no fim ("Abandono 5,80", "Ansiedade 7/10")
    final parsed = [
      for (final item in detail.items) _scoreAtEnd.firstMatch(item),
    ];

    final children = <Widget>[
      _SheetHeader(
        title: detail.title,
        icon: icon,
        tone: tone,
        label: label,
        filled: detail.isFilled,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
        child: _InfoBlocks(
          tone: tone,
          origin: detail.dataSource,
          updated: detail.lastUpdatedAt == null
              ? null
              : loc.formatFullDate(detail.lastUpdatedAt!.toLocal()),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        child: Text(
          'Itens principais',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      if (detail.items.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _EmptyNode(tone: tone, icon: icon ?? Icons.hub_outlined),
        )
      else
        for (final entry in detail.items.asMap().entries)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: _buildItem(
              context,
              index: entry.key,
              item: entry.value,
              match: parsed[entry.key],
              tone: tone,
              barTone: barTone,
              isPersonality: isPersonality,
            ),
          ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (onPrimaryTap != null)
              _GradientButton(
                label: detail.ctaLabel,
                onTap: () {
                  Navigator.of(context).pop();
                  onPrimaryTap!();
                },
              ),
            if (onSecondaryTap != null && detail.secondaryCtaLabel != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  side:
                      BorderSide(color: tone.withValues(alpha: .7), width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  onSecondaryTap!();
                },
                icon: const Icon(Icons.open_in_new),
                label: Text(detail.secondaryCtaLabel!),
              ),
            ],
            if (libraryLink != null) ...[
              const SizedBox(height: 8),
              Align(alignment: Alignment.center, child: libraryLink),
            ],
          ],
        ),
      ),
    ];

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: 16 + bottomInset),
        child: _SheetCascade(children: children),
      ),
    );
  }

  Widget _buildItem(
    BuildContext context, {
    required int index,
    required String item,
    required RegExpMatch? match,
    required Color tone,
    required Color barTone,
    required bool isPersonality,
  }) {
    final theme = Theme.of(context);
    final key = index < detail.itemKeys.length ? detail.itemKeys[index] : null;
    final trailing = (itemTrailingBuilder != null && key != null)
        ? itemTrailingBuilder!(key)
        : null;
    final tap = (onItemTap != null && key != null)
        ? () {
            Navigator.of(context).pop();
            onItemTap!(key);
          }
        : null;

    Widget end() {
      if (trailing != null) {
        return Padding(
          padding: const EdgeInsets.only(left: 8),
          child: trailing,
        );
      }
      if (tap != null) {
        return Icon(
          Icons.chevron_right,
          size: 20,
          color: theme.colorScheme.onSurfaceVariant,
        );
      }
      return const SizedBox.shrink();
    }

    // Personalidade: nível por domínio (cor do domínio, não é severidade).
    // Escore estruturado (do builder): número, "de N", trilha e nível.
    final meta =
        index < detail.itemScores.length ? detail.itemScores[index] : null;
    if (!isPersonality && meta != null && meta.score != null) {
      final sev = showSeverity
          ? mapSeverityOf(meta.severityColorKey)
          : AppSeverity.none;
      final c = sev.hasSeverity ? sev.color : tone;
      final max = meta.maxPossibleScore;
      final f = mapTrailFraction(meta.score, max);
      final level = meta.levelLabel;
      // leitor de tela: nome, escore pt-BR, "de N" e nível (sem cor)
      final spoken = [
        meta.name,
        '${mapFormatNumber(meta.score!)}'
            '${max == null || max <= 0 ? '' : ' de ${mapFormatNumber(max)}'}',
        if (level != null) level,
      ].join(', ');
      return _ItemCard(
        tap: tap,
        tone: tone,
        semanticLabel: spoken,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                RankNode(rank: index + 1, color: c),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(meta.name),
                      if (level != null)
                        Text(
                          level,
                          key: const ValueKey('sheet-level-text'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: showSeverity && sev.hasSeverity
                                ? mapInkOnLight(c)
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight: showSeverity && sev.hasSeverity
                                ? FontWeight.w700
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ScoreBadge(
                  text: mapFormatNumber(meta.score!),
                  suffix: max == null || max <= 0
                      ? null
                      : 'de ${mapFormatNumber(max)}',
                  color: c,
                ),
                end(),
              ],
            ),
            if (f != null)
              LightTrailBar(fraction: f, color: c, glow: f, compact: true),
          ],
        ),
      );
    }

    final labelMatch = isPersonality ? null : _labelAtEnd.firstMatch(item);
    if (labelMatch != null) {
      final level = labelMatch.group(2)!;
      // psicóloga: cor da severidade de CADA nível; paciente: texto discreto
      final levelKey = _levelColorKey(level);
      // rótulo desconhecido: cor do nó (não cinza)
      final levelTone = showSeverity && levelKey != null
          ? mapSeverityOf(levelKey).color
          : tone;
      return _ItemCard(
        tap: tap,
        tone: tone,
        semanticLabel: item,
        child: Row(
          children: [
            RankNode(rank: index + 1, color: levelTone),
            const SizedBox(width: 10),
            Expanded(child: Text(labelMatch.group(1)!)),
            const SizedBox(width: 8),
            if (showSeverity)
              ScoreBadge(text: level, color: levelTone)
            else
              Text(
                level,
                key: const ValueKey('sheet-level-text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            end(),
          ],
        ),
      );
    }
    if (isPersonality || match == null) {
      final dot = (isPersonality ? personalitySummaryColor(item) : null) ??
          _resolveSeverityDotColor(
            showSeverity ? detail.severityColorKey : null,
            theme.colorScheme.primary,
          );
      return _ItemCard(
        tap: tap,
        tone: tone,
        child: Row(
          children: [
            if (isPersonality)
              Icon(Icons.circle, size: 10, color: dot)
            else
              RankNode(rank: index + 1, color: barTone),
            const SizedBox(width: 10),
            Expanded(child: Text(item)),
            end(),
          ],
        ),
      );
    }

    final name = match.group(1)!;
    final value = double.tryParse(match.group(2)!.replaceAll(',', '.')) ?? 0;
    final max = match.group(3) == null
        ? null
        : double.tryParse(match.group(3)!.replaceAll(',', '.'));
    final f = mapTrailFraction(value, max);
    return _ItemCard(
      tap: tap,
      tone: tone,
      semanticLabel: item,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              RankNode(rank: index + 1, color: barTone),
              const SizedBox(width: 10),
              Expanded(child: Text(name)),
              const SizedBox(width: 8),
              ScoreBadge(
                text: mapFormatNumber(value),
                suffix: max == null ? null : 'de ${mapFormatNumber(max)}',
                color: barTone,
              ),
              end(),
            ],
          ),
          if (f != null)
            LightTrailBar(
              fraction: f,
              color: barTone,
              glow: f,
              compact: true,
            ),
        ],
      ),
    );
  }
}

/// Entrada em cascata (≤ 300 ms no total): cada bloco sobe 14 px e aparece em
/// sequência; reduzir movimento mostra tudo direto, sem controller.
class _SheetCascade extends StatefulWidget {
  const _SheetCascade({required this.children});

  final List<Widget> children;

  @override
  State<_SheetCascade> createState() => _SheetCascadeState();
}

class _SheetCascadeState extends State<_SheetCascade>
    with SingleTickerProviderStateMixin {
  AnimationController? _c;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) return;
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    )..forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Widget _wrap(int i, int n, AnimationController c) {
    // blocos espalhados nos primeiros 60% do tempo; cada um usa 40% para entrar
    final start = n <= 1 ? 0.0 : 0.6 * i / (n - 1);
    final a = CurvedAnimation(
      parent: c,
      curve: Interval(start, start + .4, curve: Curves.easeOutCubic),
    );
    return FadeTransition(
      opacity: a,
      child: AnimatedBuilder(
        animation: a,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, 14 * (1 - a.value)),
          child: child,
        ),
        child: widget.children[i],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final n = widget.children.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < n; i++)
          if (c == null) widget.children[i] else _wrap(i, n, c),
      ],
    );
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({
    required this.title,
    required this.icon,
    required this.tone,
    required this.label,
    required this.filled,
  });

  final String title;
  final IconData? icon;
  final Color tone;
  final String label;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = mapInkOnLight(tone);
    return Container(
      key: const ValueKey('sheet-band'),
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tone.withValues(alpha: .20), tone.withValues(alpha: .05)],
        ),
        border: Border.all(color: tone.withValues(alpha: .25)),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 14,
        runSpacing: 10,
        children: [
          if (icon != null)
            Container(
              key: const ValueKey('sheet-orb'),
              width: 64,
              height: 64,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: tone.withValues(alpha: .40)),
                boxShadow: [
                  BoxShadow(color: tone.withValues(alpha: .35), blurRadius: 18),
                ],
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color.lerp(tone, Colors.white, .30)!, tone],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .7),
                    width: 2,
                  ),
                ),
                child: Icon(icon, color: Colors.white, size: 28),
              ),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 140),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  key: const ValueKey('sheet-state-chip'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: tone.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: tone.withValues(alpha: .5)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        filled ? Icons.check_circle : Icons.schedule,
                        size: 16,
                        color: ink,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Origem dos dados" e "Última atualização" lado a lado; empilham em tela
/// estreita ou com texto grande.
class _InfoBlocks extends StatelessWidget {
  const _InfoBlocks({required this.tone, required this.origin, this.updated});

  final Color tone;
  final String origin;
  final String? updated;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, box) {
        final a = _InfoTile(
          tone: tone,
          icon: Icons.source_outlined,
          label: 'Origem dos dados',
          value: origin,
        );
        final b = updated == null
            ? null
            : _InfoTile(
                tone: tone,
                icon: Icons.event_available_outlined,
                label: 'Última atualização',
                value: updated!,
              );
        if (b == null) return a;
        if (box.maxWidth < 420 || scale > 1.15) {
          return Column(children: [a, const SizedBox(height: 8), b]);
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: a),
              const SizedBox(width: 8),
              Expanded(child: b),
            ],
          ),
        );
      },
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.tone,
    required this.icon,
    required this.label,
    required this.value,
  });

  final Color tone;
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tone.withValues(alpha: .25)),
        boxShadow: [
          BoxShadow(
            color: tone.withValues(alpha: .08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tone.withValues(alpha: .14),
            ),
            child: Icon(icon, size: 18, color: mapInkOnLight(tone)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.child,
    required this.tone,
    this.tap,
    this.semanticLabel,
  });

  final Widget child;
  final Color tone;
  final VoidCallback? tap;

  /// Lê o item inteiro ("Abandono 5,80") quando o texto foi separado em
  /// nome + badge.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = Material(
      color: tone.withValues(alpha: .05),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: .6),
            ),
          ),
          child: child,
        ),
      ),
    );
    if (semanticLabel == null) return card;
    return Semantics(
      container: true,
      label: semanticLabel,
      child: ExcludeSemantics(child: card),
    );
  }
}

class _EmptyNode extends StatelessWidget {
  const _EmptyNode({required this.tone, required this.icon});

  final Color tone;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey('sheet-empty'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [tone.withValues(alpha: .09), tone.withValues(alpha: .02)],
        ),
        border: Border.all(color: tone.withValues(alpha: .25)),
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border:
                  Border.all(color: tone.withValues(alpha: .55), width: 1.5),
              color: tone.withValues(alpha: .08),
            ),
            child: Icon(icon, color: mapInkOnLight(tone), size: 24),
          ),
          const SizedBox(height: 10),
          Text(
            'Nenhum dado registrado neste nó ainda.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Botão primário: degradê do app (AA com texto branco) e ícone.
class _GradientButton extends StatelessWidget {
  const _GradientButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(colors: kMapPillGradient),
          boxShadow: [
            BoxShadow(
              color: kMapPillGradient[1].withValues(alpha: .35),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              alignment: Alignment.center,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.open_in_new, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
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
