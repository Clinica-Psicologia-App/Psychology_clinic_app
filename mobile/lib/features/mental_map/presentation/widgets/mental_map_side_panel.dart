import 'package:flutter/material.dart';

import '../../domain/mental_case_map.dart';
import 'glass/map_night.dart';
import 'mental_map_widgets.dart' show MentalMapHubNodeData;

/// Painel "Visão integrada" do mapa da psicóloga (>= 1024 px): o que o mapa já
/// mostra, num lugar só e sempre à vista. Não leva nome nem dado identificável
/// da paciente; não aparece no modo apresentação.
class MentalMapSidePanel extends StatelessWidget {
  const MentalMapSidePanel({
    super.key,
    required this.palette,
    required this.center,
    required this.nodes,
    this.compact = false,
  });

  final MapPalette palette;
  final MentalCaseMapCenter center;
  final List<MentalMapHubNodeData> nodes;

  /// Área estreita: o painel vai em faixa, embaixo do palco, em colunas.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dark = palette.dark;
    final ink = dark ? Colors.white : const Color(0xFF0D1B3D);
    final ink2 =
        dark ? Colors.white.withValues(alpha: 0.72) : const Color(0xFF55627D);
    final line = dark
        ? Colors.white.withValues(alpha: 0.14)
        : const Color(0xFF0D1B3D).withValues(alpha: 0.10);

    Widget row(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 16, color: ink2),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text,
                    style: TextStyle(fontSize: 13, height: 1.3, color: ink)),
              ),
            ],
          ),
        );

    // Só leitura: um ponto da cor do estado e o texto (sem círculo, sem
    // seta, sem toque), para não parecer um botão.
    Widget item(MentalMapHubNodeData n) => Semantics(
          key: Key('mapa_painel_no_${n.id}'),
          label: '${n.title}, ${n.subtitle}',
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 5, right: 10),
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: n.isFilled
                          ? (n.severityColor ?? n.accentColor)
                          : ink2.withValues(alpha: 0.5),
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(n.title,
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: ink)),
                      Text(n.subtitle,
                          style: TextStyle(
                              fontSize: 12, height: 1.3, color: ink2)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

    return Container(
      key: const Key('mapa_painel_lateral'),
      width: compact ? null : 320,
      decoration: BoxDecoration(
        // Fundo do próprio mapa (a página atrás do painel é branca).
        color: Color.alphaBlend(
            dark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.white.withValues(alpha: 0.6),
            palette.base),
        border: compact
            ? Border(top: BorderSide(color: line))
            : Border(left: BorderSide(color: line)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Visão integrada',
                  style: TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800, color: ink)),
            ),
            const SizedBox(height: 14),
            row(Icons.assignment_late_outlined, center.activeProblemsLabel),
            row(Icons.flag_outlined, center.activeGoalsLabel),
            row(Icons.event_available_outlined, center.lastCheckInLabel),
            const SizedBox(height: 8),
            Divider(color: line, height: 1),
            const SizedBox(height: 12),
            if (compact)
              Wrap(
                spacing: 20,
                children: [
                  for (final n in nodes) SizedBox(width: 260, child: item(n)),
                ],
              )
            else
              for (final n in nodes) item(n),
          ],
        ),
      ),
    );
  }
}
