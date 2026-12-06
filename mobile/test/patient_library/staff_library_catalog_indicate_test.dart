import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/features/patient_library/domain/library_work_full.dart';
import 'package:terapia_esquema/features/patient_library/presentation/staff_library_catalog_page.dart';
import 'package:terapia_esquema/features/patient_library/providers/staff_library_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

/// Indicar uma obra não exige entrar na ficha: marca-se a caixa da obra e a
/// barra "Indicar ao paciente" (P3) indica. A caixa fica sempre no mesmo
/// lugar da linha, curto ou longo o esquema.
void main() {
  const work = LibraryWorkFull(
    id: 'work-1',
    displayTitle: 'A viagem de Chihiro',
    workType: 'Filme',
    year: 2001,
    primarySchema: 'Fracasso',
    coverUrl: 'https://example.com/chihiro.jpg',
  );

  Future<void> pumpCatalog(
    WidgetTester tester, {
    required _RecordingIndicateNotifier notifier,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // Sem `async`: resolve no mesmo frame, sem passar pelo estado de
          // loading do AsyncStateBody (BrandLoader animado, que não é o alvo
          // deste teste).
          libraryCatalogProvider.overrideWith((ref, filter) => [work]),
          librarySchemasProvider.overrideWith((ref) => const []),
          patientIndicatedWorkIdsProvider
              .overrideWith((ref, id) => <String>{}),
          indicateWorkProvider.overrideWith(() => notifier),
        ],
        child: const MaterialApp(
          home: StaffLibraryCatalogPage(
            role: ProfileRole.psychologist,
            patientId: 'patient-1',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
      'card mostra a obra e a caixa de seleção; a barra só aparece com seleção',
      (tester) async {
    final notifier = _RecordingIndicateNotifier();
    await pumpCatalog(tester, notifier: notifier);

    expect(find.text('A viagem de Chihiro'), findsOneWidget);
    expect(find.byKey(const ValueKey('select-work-1')), findsOneWidget);
    expect(find.text('Indicar ao paciente'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('select-work-1')));
    await tester.pumpAndSettle();
    expect(find.text('Indicar ao paciente'), findsOneWidget);
    expect(find.byIcon(Icons.send_rounded), findsOneWidget);

    // Nenhuma indicação disparada ainda.
    expect(notifier.calls, isEmpty);
  });

  testWidgets('a barra abre o sheet e confirma sem sair do catálogo',
      (tester) async {
    final notifier = _RecordingIndicateNotifier();
    await pumpCatalog(tester, notifier: notifier);
    final catalogState = tester.state(find.byType(StaffLibraryCatalogPage));

    await tester.tap(find.byKey(const ValueKey('select-work-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Indicar ao paciente'));
    await tester.pumpAndSettle();

    expect(find.text('Indicar 1 obra'), findsOneWidget);

    await tester.tap(find.text('Confirmar indicação'));
    await tester.pumpAndSettle();

    expect(notifier.calls, hasLength(1));
    expect(notifier.calls.single.patientId, 'patient-1');
    expect(notifier.calls.single.workId, 'work-1');

    // O sheet fechou e o mesmo catálogo continua aberto no cabeçalho atual.
    expect(find.text('Indicar 1 obra'), findsNothing);
    expect(tester.state(find.byType(StaffLibraryCatalogPage)), same(catalogState));
    expect(find.text('Biblioteca clínica'), findsOneWidget);
    expect(find.text('A viagem de Chihiro'), findsOneWidget);
    expect(find.text('Obra indicada ao paciente.'), findsOneWidget);
  });

  testWidgets(
      'a caixa de seleção fica no mesmo offset da linha com esquema curto ou '
      'longo',
      (tester) async {
    const esquemaCurto = LibraryWorkFull(
      id: 'work-2',
      displayTitle: 'Esquema curto',
      workType: 'Filme',
      primarySchema: 'Fracasso',
    );
    const esquemaLongo = LibraryWorkFull(
      id: 'work-3',
      displayTitle: 'Esquema longo',
      workType: 'Filme',
      primarySchema: 'Subjugação',
    );

    final notifier = _RecordingIndicateNotifier();
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryCatalogProvider
              .overrideWith((ref, filter) => [esquemaCurto, esquemaLongo]),
          librarySchemasProvider.overrideWith((ref) => const []),
          patientIndicatedWorkIdsProvider
              .overrideWith((ref, id) => <String>{}),
          indicateWorkProvider.overrideWith(() => notifier),
        ],
        child: const MaterialApp(
          home: StaffLibraryCatalogPage(
            role: ProfileRole.psychologist,
            patientId: 'patient-1',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    double offsetOf(String title, String id) {
      final row = find.ancestor(
          of: find.text(title), matching: find.byType(Material)).first;
      return tester.getTopLeft(find.byKey(ValueKey('select-$id'))).dy -
          tester.getTopLeft(row).dy;
    }

    final offsetCurto = offsetOf('Esquema curto', 'work-2');
    final offsetLongo = offsetOf('Esquema longo', 'work-3');
    expect(offsetCurto, closeTo(offsetLongo, 1.0));
  });
}

class _IndicateCall {
  const _IndicateCall({required this.patientId, required this.workId});
  final String patientId;
  final String workId;
}

class _RecordingIndicateNotifier extends IndicateWorkNotifier {
  final calls = <_IndicateCall>[];

  @override
  Future<void> build() async {}

  @override
  Future<void> submit({
    required String patientId,
    required String workId,
    String? objective,
    String? scope,
  }) async {
    calls.add(_IndicateCall(patientId: patientId, workId: workId));
    state = const AsyncValue.data(null);
  }
}
