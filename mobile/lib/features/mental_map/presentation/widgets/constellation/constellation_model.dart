import 'dart:math' as math;
import 'dart:ui';

import '../../mental_map_node_state.dart';
import '../mental_map_formulation_widgets.dart' show MentalMapFormulationTab;
import '../mental_map_widgets.dart' show MentalMapHubNodeData;

/// Altura da área do mapa (sem a barra de status) e centro do mundo, em
/// pixels lógicos. O palco soma o inset da barra de status por cima.
const double kConstellationMapHeight = 700;
const double kConstellationCenterY = 360;

/// Cinza dos nós sem dado (Pendente/Bloqueado).
const Color kConstellationIdle = Color(0xFF94A3B8);

/// Cores de módulo para os nós sem severidade (Demandas, Objetivos,
/// Personalidade e História): vêm do protótipo aprovado.
const Map<String, Color> kConstellationNeutral = {
  'problems': Color(0xFF7B5CF6),
  'goals': Color(0xFF00B2A9),
  'personality': Color(0xFF3B82F6),
  'history': Color(0xFF0096D6),
};

/// Paleta da marca usada no mapa do paciente (sem cor de severidade).
const List<Color> kConstellationBrand = [
  Color(0xFF00B2A9),
  Color(0xFF0096D6),
  Color(0xFF3B82F6),
  Color(0xFF7B5CF6),
];

/// Posição de um nó no mundo: camada (aba), ângulo e raio em torno do centro.
class ConstellationSlot {
  const ConstellationSlot(this.id, this.layer, this.angleDeg, this.radius,
      {this.labelDx = 0});

  /// Deslocamento horizontal do rótulo do nó (px do mundo).
  final double labelDx;
  final String id;
  final MentalMapFormulationTab layer;
  final double angleDeg;
  final double radius;

  Offset get offset {
    final a = angleDeg * math.pi / 180;
    return Offset(
      (radius * math.cos(a)).roundToDouble(),
      (radius * math.sin(a)).roundToDouble(),
    );
  }
}

/// Os 9 nós em camadas = as abas Núcleo / História / Plano.
const List<ConstellationSlot> kConstellationSlots = [
  ConstellationSlot('schemas', MentalMapFormulationTab.nucleus, -90, 112),
  ConstellationSlot('modes', MentalMapFormulationTab.nucleus, -18, 100),
  // rótulo largo: sai um pouco para a esquerda, longe do halo de Demandas
  ConstellationSlot('coping', MentalMapFormulationTab.nucleus, 60, 100,
      labelDx: -14),
  ConstellationSlot('attachment', MentalMapFormulationTab.nucleus, 120, 100),
  ConstellationSlot('personality', MentalMapFormulationTab.nucleus, 198, 100),
  ConstellationSlot('history', MentalMapFormulationTab.history, -132, 185),
  ConstellationSlot('parental', MentalMapFormulationTab.history, -48, 185),
  ConstellationSlot('goals', MentalMapFormulationTab.plan, 132, 185),
  ConstellationSlot('problems', MentalMapFormulationTab.plan, 48, 185),
];

/// Ordem de cada nó no sentido horário a partir do topo (0..8): a ordem em
/// que o carregamento os acende e a transição para o mapa os faz nascer.
final Map<String, int> kConstellationOrder = () {
  double key(ConstellationSlot s) => (s.angleDeg + 450) % 360;
  final sorted = [...kConstellationSlots]
    ..sort((a, b) => key(a).compareTo(key(b)));
  return {for (var i = 0; i < sorted.length; i++) sorted[i].id: i};
}();

ConstellationSlot? constellationSlotFor(String id) {
  for (final s in kConstellationSlots) {
    if (s.id == id) return s;
  }
  return null;
}

/// Rótulo curto da camada, como nas abas.
String constellationLayerLabel(MentalMapFormulationTab layer) =>
    switch (layer) {
      MentalMapFormulationTab.nucleus => 'Esquemas',
      MentalMapFormulationTab.history => 'Linha do tempo',
      MentalMapFormulationTab.plan => 'Plano de tratamento',
    };

/// Câmera: centro do mundo em (x, y), zoom [s] e linha do palco onde o centro
/// do mundo aparece ([cy], já com o inset da barra de status).
class ConstellationCamera {
  const ConstellationCamera(this.x, this.y, this.s, this.cy);

  final double x;
  final double y;
  final double s;
  final double cy;

  static ConstellationCamera lerp(
    ConstellationCamera a,
    ConstellationCamera b,
    double t,
  ) =>
      ConstellationCamera(
        a.x + (b.x - a.x) * t,
        a.y + (b.y - a.y) * t,
        a.s + (b.s - a.s) * t,
        a.cy + (b.cy - a.cy) * t,
      );
}

/// Zoom inicial: um pouco maior nas telas largas.
double constellationHomeScale(double width) => width >= 400 ? 1.08 : 1.0;

/// Câmera de cada camada (aproxima o grupo do anel/arco). O zoom é limitado
/// para o grupo inteiro caber na largura (nó + rótulo de 94 px).
ConstellationCamera constellationLayerCamera(
  MentalMapFormulationTab layer,
  double width,
  double cy,
) {
  final wide = width >= 400 ? 1.1 : 1.0;
  double fit(double reach) => (width / 2 - 6) / (reach + 47);
  return switch (layer) {
    MentalMapFormulationTab.nucleus =>
      ConstellationCamera(0, 0, math.min(1.32 * wide, fit(100)), cy),
    MentalMapFormulationTab.history =>
      ConstellationCamera(0, -120, math.min(1.45 * wide, fit(125)), cy),
    MentalMapFormulationTab.plan =>
      ConstellationCamera(0, 120, math.min(1.45 * wide, fit(125)), cy),
  };
}

/// Aparência de um nó: cor, intensidade (0..1), diâmetro e contorno.
class ConstellationNodeStyle {
  const ConstellationNodeStyle({
    required this.color,
    required this.intensity,
    required this.diameter,
    required this.active,
    required this.dashed,
  });

  final Color color;

  /// Cresce com os registros: define tamanho, brilho e ritmo do halo.
  final double intensity;
  final double diameter;

  /// Preenchido ou parcial (conduz fluxo).
  final bool active;

  /// Contorno tracejado (parcial, pendente, bloqueado).
  final bool dashed;
}

ConstellationNodeStyle constellationNodeStyle(
  MentalMapHubNodeData node, {
  required int index,
  required bool patient,
}) {
  final state = node.visualState;
  final active = state == MentalMapNodeVisualState.filled ||
      state == MentalMapNodeVisualState.partial;
  final Color color;
  if (!active) {
    color = kConstellationIdle;
  } else if (patient) {
    color = kConstellationBrand[index % kConstellationBrand.length];
  } else {
    color = node.severityColor ??
        kConstellationNeutral[node.id] ??
        kConstellationBrand[1];
  }
  final k = active ? (node.items.length / 3).clamp(0.3, 1.0).toDouble() : 0.0;
  return ConstellationNodeStyle(
    color: color,
    intensity: k,
    diameter: patient ? 50 : (44 + 14 * k).roundToDouble(),
    active: active,
    dashed: state != MentalMapNodeVisualState.filled,
  );
}

/// Período do halo: nó mais intenso pulsa mais rápido (3,2 s → 1,6 s).
double constellationHaloPeriod(double intensity) => 3.2 - 1.6 * intensity;

/// Quantidade de partículas de fluxo na ligação de um nó (∝ registros).
int constellationParticleCount({
  required int items,
  required bool patient,
  required bool hot,
}) =>
    math.min(8, items * (patient ? 1 : 2) + (hot ? 3 : 0));

/// Ponto da curva (Bézier quadrática) do centro até o nó, em [k] de 0 a 1.
Offset constellationCurvePoint(Offset node, double k) {
  final mx = node.dx / 2 - node.dy * .16;
  final my = node.dy / 2 + node.dx * .16;
  final u = 1 - k;
  return Offset(
    2 * u * k * mx + k * k * node.dx,
    2 * u * k * my + k * k * node.dy,
  );
}

/// Ponto de controle da curva do centro até o nó.
Offset constellationControlPoint(Offset node) =>
    Offset(node.dx / 2 - node.dy * .16, node.dy / 2 + node.dx * .16);
