// Contador de quadros lentos (só com --dart-define=MEDIR_QUADROS=true).
import 'dart:async';
import 'dart:ui' show FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:terapia_esquema/core/debug/frame_meter.dart';

/// Quadro com [uiMs] de montagem e [rasterMs] de desenho, começando em [atMs].
FrameTiming _frame(int number, {int atMs = 0, int uiMs = 4, int rasterMs = 4}) {
  final start = atMs * 1000;
  final buildEnd = start + uiMs * 1000;
  final rasterEnd = buildEnd + rasterMs * 1000;
  return FrameTiming(
    vsyncStart: start,
    buildStart: start,
    buildFinish: buildEnd,
    rasterStart: buildEnd,
    rasterFinish: rasterEnd,
    rasterFinishWallTime: rasterEnd,
    frameNumber: number,
  );
}

GoRouter _router() => GoRouter(
      initialLocation: '/inicio',
      routes: [
        GoRoute(
          path: '/inicio',
          builder: (_, __) => const Scaffold(body: Text('início')),
        ),
        GoRoute(
          path: '/pacientes/:patientId',
          builder: (_, __) => const Scaffold(body: Text('ficha')),
        ),
      ],
    );

void main() {
  test('desligado por padrão', () => expect(kFrameMeterEnabled, isFalse));

  test('soma por tela e separa montagem de desenho', () {
    final stats = FrameStats()..enter('/a', afterFrame: 0);
    stats.add(_frame(1), budgetMs: 16.7);
    stats.add(_frame(2, atMs: 20, uiMs: 30), budgetMs: 16.7);
    stats.enter('/b', afterFrame: 3);
    // Chega depois da troca, mas é da tela anterior.
    stats.add(_frame(3, atMs: 40, rasterMs: 25), budgetMs: 16.7);
    stats.add(_frame(4, atMs: 60, uiMs: 20), budgetMs: 16.7);
    stats.add(_frame(5, atMs: 2000, rasterMs: 40), budgetMs: 16.7);

    final a = stats.routes['/a']!;
    expect([a.total, a.slow, a.slowUi, a.slowRaster], [3, 2, 1, 1]);
    expect([a.worstUi, a.worstRaster], [30, 25]);
    final b = stats.routes['/b']!;
    expect([b.total, b.slow, b.slowEntrance], [2, 2, 1]);
    expect(stats.summary(budgetMs: 16.7), contains('lentos 2 de 3'));

    stats.clear();
    expect(stats.routes, isEmpty);
    stats.add(_frame(6, atMs: 2100, uiMs: 20), budgetMs: 16.7);
    expect(stats.routes.keys, ['/b']);
  });

  testWidgets('a tela aparece pelo padrão da rota, sem o id', (tester) async {
    final router = _router();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    expect(currentRoutePattern(router), '/inicio');
    unawaited(router.push('/pacientes/abc-123'));
    await tester.pumpAndSettle();
    expect(currentRoutePattern(router), '/pacientes/:patientId');
    router.pop();
    await tester.pumpAndSettle();
    router.go('/pacientes/abc-123');
    await tester.pumpAndSettle();
    expect(currentRoutePattern(router), '/pacientes/:patientId');
  });

  testWidgets('o selo abre o resumo e fecha', (tester) async {
    final router = _router();
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      builder: (context, child) => FrameMeter(router: router, child: child!),
    ));
    await tester.pumpAndSettle();
    expect(find.text('0 lentos'), findsOneWidget);
    await tester.tap(find.byKey(const Key('frame_meter_badge')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Quadros lentos'), findsOneWidget);
    expect(find.text('Copiar'), findsOneWidget);
    await tester.tap(find.text('Zerar'));
    await tester.tap(find.text('Fechar'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('frame_meter_badge')), findsOneWidget);
    expect(find.text('início'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
