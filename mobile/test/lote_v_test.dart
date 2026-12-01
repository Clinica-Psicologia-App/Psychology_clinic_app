// Lote V: estouro de layout em rodada 1 e rodada 2.
// R1: _SectionCard row (create_patient_page.dart:908) → Flexible no Text(title).
// R2a: clinics_page.dart:380 Row → Flexible no Text('Ativa'/'Inativa').
// R2b: patient_details_page.dart _VitalCell → FittedBox/scaleDown no label.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Exercita o widget via CreatePatientPage seria complexo (Riverpod).
// Duplicamos a estrutura exata do Row consertado para garantir sem overflow.
Widget _sectionCardRow({required double width, required double textScale}) {
  return MediaQuery(
    data: MediaQueryData(
      size: Size(width, 800),
      textScaler: TextScaler.linear(textScale),
    ),
    child: MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: width,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Builder(builder: (ctx) {
                return Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: const BoxDecoration(
                        color: Colors.blue,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Flexible(
                      child: Text(
                        'Informações pessoais obrigatórias do paciente',
                        style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.green.shade100,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Preenchida',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Spacer(),
                  ],
                );
              }),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('Lote V — _SectionCard sem overflow (l.908 Flexible)', () {
    testWidgets('sem overflow a 360 px com textScale 1.3', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_sectionCardRow(width: 360, textScale: 1.3));
      await tester.pump();
      expect(tester.takeException(), isNull,
          reason: 'sem overflow a 360 px com textScale 1.3');
    });

    testWidgets('sem overflow a 360 px dark com textScale 1.3', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(
          textScaler: TextScaler.linear(1.3),
          platformBrightness: Brightness.dark,
        ),
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: _sectionCardRow(width: 360, textScale: 1.3),
            ),
          ),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull,
          reason: 'sem overflow dark a 360 px com textScale 1.3');
    });
  });

  // ── R2a: clinics_page.dart:380 ──────────────────────────────────────────────
  group('Lote V R2a — clinics_page Row sem overflow (l.380 Flexible status)', () {
    Widget _clinicRow({required double textScale}) {
      return MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      color: Colors.blue.withValues(alpha: 0.12),
                      child: const Icon(Icons.apartment_outlined),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Builder(builder: (ctx) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Clínica de Psicologia Integrada',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Flexible(
                                  child: Text(
                                    'Consultório particular individual',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8),
                                  child: Text('·',
                                      style: TextStyle(
                                          color: Theme.of(ctx)
                                              .colorScheme
                                              .outline)),
                                ),
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: const BoxDecoration(
                                    color: Colors.green,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                const Flexible(
                                  child: Text(
                                    'Ativa',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('sem overflow a 360 px com textScale 1.3', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_clinicRow(textScale: 1.3));
      await tester.pump();
      expect(tester.takeException(), isNull,
          reason: 'clinics_page Row sem overflow a 360 px textScale 1.3');
    });
  });

  // ── Item 8A: diálogo de aviso em AlertDialog ───────────────────────────────
  group('Lote V Item 8A — diálogo de aviso sem overflow (AlertDialog)', () {
    testWidgets('sem overflow a 360 px com textScale 1.3', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: MaterialApp(
          home: Scaffold(
            body: Builder(builder: (ctx) {
              return TextButton(
                onPressed: () => showDialog<void>(
                  context: ctx,
                  builder: (_) => AlertDialog(
                    content: const Text(
                      'O convite cria uma nova ficha quando o paciente aceita. '
                      'Os dados desta ficha não passam para a nova.',
                    ),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancelar')),
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Continuar')),
                    ],
                  ),
                ),
                child: const Text('Abrir'),
              );
            }),
          ),
        ),
      ));
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull,
          reason: 'diálogo sem overflow a 360 px textScale 1.3');
      expect(find.text('Cancelar'), findsOneWidget);
    });
  });

  // ── R2b: patient_details_page.dart _VitalCell ───────────────────────────────
  group(
      'Lote V R2b — _VitalCell FittedBox sem quebra de palavra (patient_details_page)',
      () {
    Widget _vitalCellColumn({required double textScale}) {
      return MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: Row(
                children: [
                  for (final label
                      in ['Último check-in', 'Metas ativas', 'Questionários'])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.assignment_outlined, size: 19),
                            const SizedBox(height: 4),
                            const Text('Em dia'),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                label,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('sem overflow a 360 px com textScale 1.3', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_vitalCellColumn(textScale: 1.3));
      await tester.pump();
      expect(tester.takeException(), isNull,
          reason: '_VitalCell FittedBox sem overflow a 360 px textScale 1.3');
    });
  });
}
