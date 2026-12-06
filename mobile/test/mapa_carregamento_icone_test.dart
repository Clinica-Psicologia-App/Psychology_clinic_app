// Verifica o ícone do EsquemaCore na tela de carregamento do mapa mental.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/map_entry_state.dart';

// Monta MapEntryGate com estado controlado por notifier.
Widget _appDynamic(ValueNotifier<AsyncValue<int>> notifier) => ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<AsyncValue<int>>(
            valueListenable: notifier,
            builder: (_, v, __) => MapEntryGate<int>(
              async: v,
              patientView: false,
              builder: (_, __) => const SizedBox.shrink(),
              onRetry: () {},
            ),
          ),
        ),
      ),
    );

Widget _app({bool patient = false, bool dark = false}) => ProviderScope(
      child: MaterialApp(
        theme: dark
            ? ThemeData(brightness: Brightness.dark)
            : ThemeData(brightness: Brightness.light),
        home: Scaffold(
          body: MapEntryGate<int>(
            async: const AsyncValue.loading(),
            patientView: patient,
            builder: (_, __) => const SizedBox.shrink(),
            onRetry: () {},
          ),
        ),
      ),
    );

void main() {
  testWidgets('ícone aparece durante carregamento', (t) async {
    t.view.physicalSize = const Size(412, 900);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app());
    await t.pump(const Duration(milliseconds: 100));
    final icon = find.byWidgetPredicate((w) =>
        w is Image &&
        w.image is AssetImage &&
        (w.image as AssetImage).assetName ==
            'assets/branding/esquema_core_icon.png');
    expect(icon, findsOneWidget);
  });

  testWidgets('ícone aparece no tema claro', (t) async {
    t.view.physicalSize = const Size(360, 780);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(dark: false, patient: true));
    await t.pump(const Duration(milliseconds: 100));
    final icon = find.byWidgetPredicate((w) =>
        w is Image &&
        w.image is AssetImage &&
        (w.image as AssetImage).assetName ==
            'assets/branding/esquema_core_icon.png');
    expect(icon, findsOneWidget);
  });

  testWidgets('ícone é decorativo (ExcludeSemantics)', (t) async {
    t.view.physicalSize = const Size(412, 900);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app());
    await t.pump(const Duration(milliseconds: 100));
    final icon = find.byWidgetPredicate((w) =>
        w is Image &&
        w.image is AssetImage &&
        (w.image as AssetImage).assetName ==
            'assets/branding/esquema_core_icon.png');
    expect(
      find.ancestor(of: icon, matching: find.byType(ExcludeSemantics)),
      findsAtLeast(1),
    );
  });

  testWidgets('legenda de carregamento ainda presente', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app());
    // A legenda aparece após captionAfter (1200 ms); avança o relógio.
    await t.pump(const Duration(milliseconds: 1300));
    expect(find.byKey(MapEntryGate.captionKey), findsOneWidget);
  });

  testWidgets('sem pulso em reduzir movimento', (t) async {
    t.view.physicalSize = const Size(412, 900);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    // Desabilita animações (simula acessibilidade).
    await t.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: _app(),
    ));
    await t.pump(const Duration(milliseconds: 100));
    // Nenhum Transform.scale com escala > 1.0 (pulso parado em 1.0).
    final transforms = t.widgetList<Transform>(find.byType(Transform));
    for (final tr in transforms) {
      final m = tr.transform;
      // Extrai escala (m[0] e m[5] = scaleX/Y em Matrix4 identidade-escala).
      final sx = m.storage[0];
      expect(sx, lessThanOrEqualTo(1.0 + 1e-6),
          reason: 'pulso deve ficar em 1.0 com reduzir movimento');
    }
  });

  testWidgets('pulso para quando o overlay sai (após done)', (t) async {
    t.view.physicalSize = const Size(412, 900);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);

    final notifier = ValueNotifier<AsyncValue<int>>(const AsyncValue.loading());
    addTearDown(notifier.dispose);

    await t.pumpWidget(_appDynamic(notifier));
    // Pulso em curso durante carregamento.
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(MapEntryGate.loadingKey), findsOneWidget);

    // Dado chega: espera minLoad (350 ms) + saída (350 ms) + folga.
    notifier.value = const AsyncValue.data(42);
    await t.pump(const Duration(milliseconds: 50));  // notifier propagado
    await t.pump(const Duration(milliseconds: 350)); // minLoad restante
    await t.pump(const Duration(milliseconds: 400)); // saída (350 ms) + folga

    // Overlay sumiu.
    expect(find.byKey(MapEntryGate.loadingKey), findsNothing,
        reason: 'overlay deve ter saído após done');

    // pumpAndSettle completa → nenhuma animação repetindo (pulso parado).
    await t.pumpAndSettle(const Duration(milliseconds: 100));
  });
}
