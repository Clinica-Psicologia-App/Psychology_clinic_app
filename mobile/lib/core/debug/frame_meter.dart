// Contador de quadros lentos para medir no aparelho.
//
// Desligado por padrão. Liga só na compilação, em release ou profile (em
// debug os tempos não valem):
//   --dart-define=MEDIR_QUADROS=true
// Fica tudo na memória: nada é enviado nem gravado. As telas aparecem pelo
// padrão da rota (":patientId"), sem ids nem nomes.
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

const kFrameMeterEnabled = bool.fromEnvironment('MEDIR_QUADROS');

/// Quanto tempo depois de abrir a tela conta como "na entrada".
const _entranceMicros = 600000;

/// Contagem de uma tela.
class RouteFrames {
  int total = 0;
  int slow = 0;
  int slowEntrance = 0;
  int slowUi = 0;
  int slowRaster = 0;
  double worstUi = 0;
  double worstRaster = 0;
}

/// Soma os quadros por tela. Um quadro é lento quando a montagem (UI) ou o
/// desenho (raster) passa do tempo de um quadro.
class FrameStats {
  final routes = <String, RouteFrames>{};

  // Trocas de tela: quadros depois de `after` pertencem a `route`.
  final _changes = <({int after, String route})>[];
  final _entranceStart = <int, int>{};

  int get slow => routes.values.fold(0, (a, r) => a + r.slow);

  void enter(String route, {required int afterFrame}) {
    if (_changes.isNotEmpty && _changes.last.route == route) return;
    _changes.add((after: afterFrame, route: route));
  }

  void add(FrameTiming timing, {required double budgetMs}) {
    if (_changes.isEmpty) return;
    var index = _changes.length - 1;
    while (index > 0 &&
        timing.frameNumber >= 0 &&
        timing.frameNumber <= _changes[index].after) {
      index--;
    }
    final stats = routes.putIfAbsent(_changes[index].route, RouteFrames.new);
    final start = timing.timestampInMicroseconds(FramePhase.vsyncStart);
    final entered = _entranceStart.putIfAbsent(index, () => start);
    final ui = timing.buildDuration.inMicroseconds / 1000;
    final raster = timing.rasterDuration.inMicroseconds / 1000;
    stats.total++;
    if (ui > stats.worstUi) stats.worstUi = ui;
    if (raster > stats.worstRaster) stats.worstRaster = raster;
    if (ui <= budgetMs && raster <= budgetMs) return;
    stats.slow++;
    if (start - entered <= _entranceMicros) stats.slowEntrance++;
    if (ui > budgetMs) stats.slowUi++;
    if (raster > budgetMs) stats.slowRaster++;
  }

  void clear() {
    routes.clear();
    _entranceStart.clear();
    if (_changes.length > 1) _changes.removeRange(0, _changes.length - 1);
  }

  String summary({required double budgetMs}) {
    final lines = [
      'Quadros lentos (limite ${budgetMs.toStringAsFixed(1)} ms)',
      for (final e in routes.entries)
        '${e.key}\n  lentos ${e.value.slow} de ${e.value.total} '
            '(na entrada ${e.value.slowEntrance}) · '
            'UI ${e.value.slowUi}, pior ${e.value.worstUi.toStringAsFixed(0)} ms · '
            'raster ${e.value.slowRaster}, pior '
            '${e.value.worstRaster.toStringAsFixed(0)} ms',
    ];
    return lines.join('\n');
  }
}

/// Padrão da rota aberta agora (ex.: `/psychologist/patients/:patientId`).
String currentRoutePattern(GoRouter router) {
  final config = router.routerDelegate.currentConfiguration;
  if (config.isEmpty) return '(início)';
  final last = config.last;
  final path =
      last is ImperativeRouteMatch ? last.matches.fullPath : config.fullPath;
  return path.isEmpty ? '(início)' : path;
}

/// Mostra o contador num canto, por cima do app.
class FrameMeter extends StatefulWidget {
  const FrameMeter({super.key, required this.router, required this.child});

  final GoRouter router;
  final Widget child;

  @override
  State<FrameMeter> createState() => _FrameMeterState();
}

class _FrameMeterState extends State<FrameMeter> {
  final _stats = FrameStats();
  final _version = ValueNotifier(0);
  bool _open = false;

  double get _budgetMs {
    final rate = View.of(context).display.refreshRate;
    return 1000 / (rate > 0 ? rate : 60);
  }

  @override
  void initState() {
    super.initState();
    widget.router.routerDelegate.addListener(_onRoute);
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _onRoute();
  }

  @override
  void dispose() {
    widget.router.routerDelegate.removeListener(_onRoute);
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    _version.dispose();
    super.dispose();
  }

  void _onRoute() => _stats.enter(
        currentRoutePattern(widget.router),
        afterFrame:
            SchedulerBinding.instance.platformDispatcher.frameData.frameNumber,
      );

  void _onTimings(List<FrameTiming> timings) {
    if (!mounted) return;
    final budget = _budgetMs;
    final before = _stats.slow;
    for (final timing in timings) {
      _stats.add(timing, budgetMs: budget);
    }
    // Só redesenha quando há novidade: o contador não pode gerar quadros à toa.
    if (_stats.slow != before) _version.value++;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        widget.child,
        Positioned(
          left: 0,
          right: _open ? 0 : null,
          top: MediaQuery.paddingOf(context).top + 120,
          child: Material(
            color: const Color(0xE6101828),
            child: ValueListenableBuilder(
              valueListenable: _version,
              builder: (context, _, __) => _open ? _panel() : _badge(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _badge() => InkWell(
        key: const Key('frame_meter_badge'),
        onTap: () => setState(() => _open = true),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Text(
            '${_stats.slow} lentos',
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ),
      );

  Widget _panel() {
    final budget = _budgetMs;
    Widget action(String label, VoidCallback onTap) => TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          child: Text(label),
        );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 360),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              primary: false,
              padding: const EdgeInsets.all(12),
              child: Text(
                _stats.summary(budgetMs: budget),
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              action(
                'Copiar',
                () => Clipboard.setData(
                    ClipboardData(text: _stats.summary(budgetMs: budget))),
              ),
              action('Zerar', () {
                _stats.clear();
                _version.value++;
              }),
              action('Fechar', () => setState(() => _open = false)),
            ],
          ),
        ],
      ),
    );
  }
}
