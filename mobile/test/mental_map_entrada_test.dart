// Mapa mental (laboratório, etapa 11): a página nasce direto no fundo da
// constelação e o carregamento é a própria constelação acendendo. Sem layout
// antigo (cabeçalho do paciente, AppBar, loader do logo); mínimo de 350 ms;
// legenda só após 1,2 s; transição de saída em vez da entrada antiga; erro com
// "Tentar novamente"; reduzir movimento. Dados fictícios.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/errors/app_exception.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_data.dart';
import 'package:terapia_esquema/features/mental_map/presentation/patient_mental_map_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/constellation/constellation_loading.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/constellation/constellation_model.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/constellation/constellation_stage.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/map_entry_state.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/shared/widgets/brand_loading.dart';

import 'support_mapa_lab_fixture.dart';

const _ctx = StaffMentalMapContext(
  role: ProfileRole.psychologist,
  patientId: 'pac-1',
);

Object _offline() =>
    AppException(code: AppExceptionCodes.network, message: 'sem rede');

class _PendingMyMap extends MyMentalMapNotifier {
  _PendingMyMap(this.completer);
  final Completer<MentalMapData> completer;
  @override
  Future<MentalMapData> build() => completer.future;
}

class _FailingMyMap extends MyMentalMapNotifier {
  @override
  Future<MentalMapData> build() async => throw _offline();
}

/// Carga controlada: cada consulta espera o seu completer (ou falha).
class _Loader {
  _Loader({this.fail = false});
  bool fail;
  int calls = 0;
  Completer<MentalMapData> next = Completer<MentalMapData>();

  Future<MentalMapData> run() async {
    calls++;
    if (fail) throw _offline();
    return next.future;
  }
}

Widget _app({
  required bool patient,
  _Loader? loader,
  bool immediate = false,
  bool reduce = false,
  double scale = 1.0,
  Completer<MentalMapData>? pendingPatient,
  bool failPatient = false,
  ThemeData? theme,
}) {
  final profile = patient ? mapPatientProfile : mapPsiProfile;
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith((ref) => FakeMapAuth(profile)),
      patientDetailProvider('pac-1').overrideWith(
        (ref) => const Patient(id: 'pac-1', fullName: 'Marina Silveira'),
      ),
      if (patient) ...[
        myPatientIdProvider.overrideWith((ref) => 'pac-1'),
        myMentalMapProvider.overrideWith(() => failPatient
            ? _FailingMyMap()
            : pendingPatient != null
                ? _PendingMyMap(pendingPatient)
                : FakeMyMap(fullMapData())),
      ] else
        staffMentalMapProvider(_ctx).overrideWith((ref) async =>
            immediate ? fullMapData() : await loader!.run()),
    ],
    child: MaterialApp(
      theme: theme ?? AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduce,
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      ),
      home: patient
          ? const PatientMentalMapPage()
          : const StaffPatientMentalMapPage(
              role: ProfileRole.psychologist,
              patientId: 'pac-1',
            ),
    ),
  );
}

void _phone(WidgetTester t, {double w = 412, double h = 832}) {
  t.view.physicalSize = Size(w, h);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Future<void> _ms(WidgetTester t, int ms) async {
  var left = ms;
  while (left > 0) {
    final d = left > 50 ? 50 : left;
    await t.pump(Duration(milliseconds: d));
    left -= d;
  }
}

/// Nada do layout antigo na árvore.
void _expectNoOldLayout(WidgetTester t) {
  expect(find.byType(AppBar), findsNothing, reason: 'sem barra de título');
  expect(find.byType(BrandLoader), findsNothing, reason: 'sem loader genérico');
  expect(find.byType(CircularProgressIndicator), findsNothing);
  expect(find.text('Marina Silveira'), findsNothing,
      reason: 'sem avatar/nome do cabeçalho antigo');
}

Color _gradientFirst(WidgetTester t) {
  final box = t.widget<DecoratedBox>(find
      .descendant(
          of: find.byKey(const ValueKey('map-overlay')),
          matching: find.byType(DecoratedBox))
      .first);
  return ((box.decoration as BoxDecoration).gradient! as LinearGradient)
      .colors
      .first;
}

double _overlayOpacity(WidgetTester t) => t
    .widget<Opacity>(find
        .descendant(
            of: find.byKey(const ValueKey('map-overlay')),
            matching: find.byType(Opacity))
        .first)
    .opacity;

void main() {
  group('carregando', () {
    testWidgets('psicóloga: fundo noturno, laço, sem layout antigo',
        (t) async {
      _phone(t);
      final l = _Loader();
      await t.pumpWidget(_app(patient: false, loader: l));
      await _ms(t, 100);
      expect(find.byKey(MapEntryGate.loadingKey), findsOneWidget);
      expect(_gradientFirst(t), const Color(0xFF0D1B3D));
      expect(find.text('MAPA MENTAL'), findsOneWidget,
          reason: 'sobretítulo desde o 1º quadro');
      expect(find.bySemanticsLabel('Voltar'), findsOneWidget,
          reason: 'Voltar desde o 1º quadro');
      expect(find.byType(MentalMapConstellationStage), findsNothing,
          reason: 'o palco real ainda não foi montado');
      _expectNoOldLayout(t);
      await _ms(t, 2500);
      _expectNoOldLayout(t);
      expect(find.byKey(MapEntryGate.loadingKey), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('paciente: mesma coreografia no fundo claro', (t) async {
      _phone(t);
      final c = Completer<MentalMapData>();
      await t.pumpWidget(_app(patient: true, pendingPatient: c));
      await _ms(t, 100);
      expect(_gradientFirst(t), const Color(0xFFFFFFFF));
      _expectNoOldLayout(t);
      expect(find.byType(MentalMapConstellationStage), findsNothing);
    });

    testWidgets('paciente com tema escuro do app: fundo noturno', (t) async {
      _phone(t);
      final c = Completer<MentalMapData>();
      await t.pumpWidget(
          _app(patient: true, pendingPatient: c, theme: AppTheme.dark));
      await _ms(t, 100);
      expect(_gradientFirst(t), const Color(0xFF0D1B3D));
    });

    testWidgets('legenda só depois de 1,2 s; carga rápida nunca mostra',
        (t) async {
      _phone(t);
      final l = _Loader();
      await t.pumpWidget(_app(patient: false, loader: l));
      double cap() => t
          .widget<AnimatedOpacity>(find
              .ancestor(
                  of: find.byKey(MapEntryGate.captionKey),
                  matching: find.byType(AnimatedOpacity))
              .first)
          .opacity;
      await _ms(t, 1000);
      expect(cap(), 0);
      await _ms(t, 400); // 1,4 s
      expect(cap(), greaterThan(0));
      expect(find.text('Carregando o Mapa mental…'), findsOneWidget);
    });

    testWidgets('semântica: Carregando o mapa mental (liveRegion)', (t) async {
      _phone(t);
      final h = t.ensureSemantics();
      final l = _Loader();
      await t.pumpWidget(_app(patient: false, loader: l));
      await _ms(t, 100);
      expect(find.bySemanticsLabel('Carregando o mapa mental'), findsOneWidget);
      h.dispose();
    });

    testWidgets('360 px com texto 1.3: sem estouro', (t) async {
      _phone(t, w: 360, h: 640);
      final l = _Loader();
      await t.pumpWidget(_app(patient: false, loader: l, scale: 1.3));
      await _ms(t, 1500);
      expect(t.takeException(), isNull);
    });
  });

  group('laço (funções puras)', () {
    test('ordem horária a partir do topo: Esquemas primeiro, História por último',
        () {
      expect(kConstellationOrder['schemas'], 0);
      expect(kConstellationOrder['history'], 8);
      expect(kConstellationOrder.values.toSet().length, 9);
    });

    test('pulso viaja em 35% do ciclo e a estrela acesa apaga depois', () {
      // nó 0 começa em t=0: pulso em curso
      final a = ConstellationLoadingPainter.loop(0, 100, false);
      expect(a.k, inInclusiveRange(0.0, 1.0));
      final b = ConstellationLoadingPainter.loop(0, 2400 * .35 + 1, false);
      expect(b.k, -1);
      expect(b.f, closeTo(1, .02));
      final c = ConstellationLoadingPainter.loop(0, 2400 * .35 + 800, false);
      expect(c.f, lessThan(b.f));
      // o nó 8 só acende quase no fim do primeiro ciclo
      expect(ConstellationLoadingPainter.loop(8, 100, false).f, 0);
    });

    test('reduzir movimento: sem pulso, respiração só de opacidade .3–.7', () {
      for (var ms = 0; ms < 4000; ms += 100) {
        final r = ConstellationLoadingPainter.loop(3, ms.toDouble(), true);
        expect(r.k, -1);
        expect(r.f, inInclusiveRange(.299, .701));
      }
    });
  });

  group('dado chega', () {
    testWidgets('espera o mínimo de 350 ms; entrada antiga NÃO roda junto',
        (t) async {
      _phone(t);
      final l = _Loader();
      await t.pumpWidget(_app(patient: false, loader: l));
      await _ms(t, 100);
      l.next.complete(fullMapData());
      await _ms(t, 100); // 200 ms de carga: ainda no laço
      expect(find.byType(MentalMapConstellationStage), findsNothing);
      expect(find.byKey(MapEntryGate.loadingKey), findsOneWidget);
      await _ms(t, 200); // passou de 350 ms: o palco nasce
      expect(find.byType(MentalMapConstellationStage), findsOneWidget);
      expect(MentalMapConstellationStage.debugProbe!.entranceAnimating, isTrue);
      expect(_overlayOpacity(t), lessThan(1.0), reason: 'laço saindo');
      expect(find.byType(AppBar), findsNothing);
      expect(find.byType(BrandLoader), findsNothing);
      // laço sai em 350 ms; então só o mapa
      await _ms(t, 450);
      expect(find.byKey(MapEntryGate.loadingKey), findsNothing);
      // a entrada do palco (0,9 s) é a única: termina e nada fica animando
      await _ms(t, 700);
      expect(MentalMapConstellationStage.debugProbe!.entranceAnimating, isFalse);
      expect(t.takeException(), isNull);
    });

    testWidgets('carga longa: transita assim que o dado chega', (t) async {
      _phone(t);
      final l = _Loader();
      await t.pumpWidget(_app(patient: false, loader: l));
      await _ms(t, 3000);
      expect(find.byType(MentalMapConstellationStage), findsNothing);
      l.next.complete(fullMapData());
      await _ms(t, 60);
      expect(find.byType(MentalMapConstellationStage), findsOneWidget);
      await _ms(t, 400);
      expect(find.byKey(MapEntryGate.loadingKey), findsNothing);
    });

    testWidgets('provider que resolve na hora: ainda respeita os 350 ms',
        (t) async {
      _phone(t);
      await t.pumpWidget(_app(patient: false, immediate: true));
      await _ms(t, 200);
      expect(find.byType(MentalMapConstellationStage), findsNothing);
      await _ms(t, 200);
      expect(find.byType(MentalMapConstellationStage), findsOneWidget);
      await _ms(t, 500);
      expect(find.byKey(MapEntryGate.loadingKey), findsNothing);
    });

    testWidgets('paciente: transita no tema claro', (t) async {
      _phone(t);
      final c = Completer<MentalMapData>();
      await t.pumpWidget(_app(patient: true, pendingPatient: c));
      await _ms(t, 400);
      c.complete(fullMapData());
      await _ms(t, 100);
      expect(find.byType(MentalMapConstellationStage), findsOneWidget);
      await _ms(t, 500);
      expect(find.byKey(MapEntryGate.loadingKey), findsNothing);
      expect(t.takeException(), isNull);
    });
  });

  group('erro', () {
    testWidgets('mensagem + Tentar novamente no mesmo visual, sem vermelho',
        (t) async {
      _phone(t);
      final l = _Loader(fail: true);
      await t.pumpWidget(_app(patient: false, loader: l));
      await _ms(t, 700);
      expect(find.byKey(MapEntryGate.errorKey), findsOneWidget);
      expect(find.text('Não foi possível carregar o Mapa mental.'),
          findsOneWidget);
      expect(find.text('Tentar novamente'), findsOneWidget);
      expect(find.text('Tentar de novo'), findsNothing);
      expect(_gradientFirst(t), const Color(0xFF0D1B3D));
      expect(find.byKey(MapEntryGate.captionKey), findsNothing);
      _expectNoOldLayout(t);
      final txt = t.widget<Text>(
          find.text('Não foi possível carregar o Mapa mental.'));
      final c = txt.style!.color!;
      expect(c.r > .8 && c.g < .4 && c.b < .4, isFalse, reason: 'sem vermelho');
      expect(t.getSize(find.byKey(MapEntryGate.retryKey)).height,
          greaterThanOrEqualTo(48));
      // constelação fraca parada: nada animando depois do laço sair
      await _ms(t, 400);
      expect(t.hasRunningAnimations, isFalse);
      expect(t.takeException(), isNull);
    });

    testWidgets('tentar novamente volta a carregar e recupera', (t) async {
      _phone(t);
      final l = _Loader(fail: true);
      await t.pumpWidget(_app(patient: false, loader: l));
      await _ms(t, 700);
      expect(find.byKey(MapEntryGate.errorKey), findsOneWidget);
      final before = l.calls;
      l.fail = false;
      await t.tap(find.byKey(MapEntryGate.retryKey));
      await _ms(t, 100);
      expect(l.calls, greaterThan(before), reason: 'refez a consulta');
      expect(find.byKey(MapEntryGate.errorKey), findsNothing);
      expect(find.byKey(MapEntryGate.loadingKey), findsOneWidget);
      l.next.complete(fullMapData());
      await _ms(t, 500);
      expect(find.byType(MentalMapConstellationStage), findsOneWidget);
      await _ms(t, 500);
      expect(find.byKey(MapEntryGate.loadingKey), findsNothing);
    });

    testWidgets('paciente: mesmo visual, tema claro', (t) async {
      _phone(t);
      await t.pumpWidget(_app(patient: true, failPatient: true));
      await _ms(t, 700);
      expect(find.byKey(MapEntryGate.errorKey), findsOneWidget);
      expect(_gradientFirst(t), const Color(0xFFFFFFFF));
      _expectNoOldLayout(t);
    });
  });

  group('reduzir movimento', () {
    testWidgets('carregando: estrelas só respiram; sem legenda animada fora',
        (t) async {
      _phone(t);
      final l = _Loader();
      await t.pumpWidget(_app(patient: false, loader: l, reduce: true));
      await _ms(t, 300);
      expect(find.byKey(MapEntryGate.loadingKey), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('pronto = cruzamento de 0,2 s, sem entrada animada',
        (t) async {
      _phone(t);
      final l = _Loader();
      await t.pumpWidget(_app(patient: false, loader: l, reduce: true));
      await _ms(t, 400);
      l.next.complete(fullMapData());
      await _ms(t, 60);
      expect(find.byType(MentalMapConstellationStage), findsOneWidget);
      expect(MentalMapConstellationStage.debugProbe!.entranceAnimating, isFalse);
      await _ms(t, 250);
      expect(find.byKey(MapEntryGate.loadingKey), findsNothing);
      await t.pumpAndSettle();
      expect(t.hasRunningAnimations, isFalse);
    });

    testWidgets('erro: cartão aparece sem deslize', (t) async {
      _phone(t);
      final l = _Loader(fail: true);
      await t.pumpWidget(_app(patient: false, loader: l, reduce: true));
      await _ms(t, 400);
      expect(find.byKey(MapEntryGate.errorKey), findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(MapEntryGate.errorKey),
              matching: find.byType(SlideTransition)),
          findsNothing);
    });
  });

  group('corridas (ciclo 2)', () {
    // O gate sozinho, com o AsyncValue controlado pelo teste.
    final host = ValueNotifier<AsyncValue<MentalMapData>>(
        const AsyncValue<MentalMapData>.loading());
    var retries = 0;
    var disposed = false;

    Future<void> mount(WidgetTester t, AsyncValue<MentalMapData> first) async {
      _phone(t);
      host.value = first;
      retries = 0;
      disposed = false;
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ValueListenableBuilder<AsyncValue<MentalMapData>>(
            valueListenable: host,
            builder: (_, a, __) => disposed
                ? const SizedBox()
                : MapEntryGate(
                    async: a,
                    patientView: false,
                    onRetry: () => retries++,
                    builder: (_, d) => const SizedBox(
                        key: ValueKey('mapa-real'), child: Text('MAPA')),
                  ),
          ),
        ),
      ));
    }

    AsyncValue<MentalMapData> data() => AsyncValue.data(fullMapData());
    AsyncValue<MentalMapData> failed() =>
        AsyncValue.error(_offline(), StackTrace.empty);

    testWidgets('dado chega durante o erro: vai direto à transição',
        (t) async {
      await mount(t, failed());
      await _ms(t, 700);
      expect(find.byKey(MapEntryGate.errorKey), findsOneWidget);
      host.value = data();
      await _ms(t, 60);
      expect(find.byKey(const ValueKey('mapa-real')), findsOneWidget);
      expect(find.byKey(MapEntryGate.errorKey), findsNothing);
      await _ms(t, 500);
      expect(find.byKey(MapEntryGate.loadingKey), findsNothing);
      expect(find.byKey(const ValueKey('mapa-real')), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('retry tocado e dado chega durante a saída', (t) async {
      await mount(t, failed());
      await _ms(t, 700);
      await t.tap(find.byKey(MapEntryGate.retryKey));
      expect(retries, 1);
      host.value = const AsyncValue<MentalMapData>.loading();
      await _ms(t, 400);
      host.value = data();
      await _ms(t, 100); // saída em curso
      expect(find.byKey(const ValueKey('mapa-real')), findsOneWidget);
      expect(find.byKey(MapEntryGate.retryKey), findsNothing,
          reason: 'sem cartão de erro durante a saída');
      expect(retries, 1);
      await _ms(t, 500);
      expect(find.byKey(MapEntryGate.loadingKey), findsNothing);
      expect(find.byKey(const ValueKey('mapa-real')), findsOneWidget);
    });

    testWidgets('valor limpo durante a saída: palco mantém o snapshot',
        (t) async {
      await mount(t, const AsyncValue<MentalMapData>.loading());
      await _ms(t, 400);
      host.value = data();
      await _ms(t, 100);
      expect(find.byKey(const ValueKey('mapa-real')), findsOneWidget);
      // some o valor no meio da saída, mas ainda como carregando: cancela
      host.value = const AsyncValue<MentalMapData>.loading();
      await _ms(t, 50);
      expect(find.byKey(const ValueKey('mapa-real')), findsNothing);
      expect(find.byKey(MapEntryGate.loadingKey), findsOneWidget,
          reason: 'volta ao laço, nunca um overlay sem conteúdo');
      expect(_overlayOpacity(t), 1.0);
      // e dá para concluir depois
      host.value = data();
      await _ms(t, 900);
      expect(find.byKey(MapEntryGate.loadingKey), findsNothing);
      expect(find.byKey(const ValueKey('mapa-real')), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('valor some e vira erro durante a saída: vai ao erro',
        (t) async {
      await mount(t, const AsyncValue<MentalMapData>.loading());
      await _ms(t, 400);
      host.value = data();
      await _ms(t, 100);
      host.value = failed();
      await _ms(t, 400);
      expect(find.byKey(const ValueKey('mapa-real')), findsNothing);
      expect(find.byKey(MapEntryGate.errorKey), findsOneWidget);
      expect(find.text('Tentar novamente'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('atualização do dado durante a saída não esvazia o palco',
        (t) async {
      await mount(t, const AsyncValue<MentalMapData>.loading());
      await _ms(t, 400);
      host.value = data();
      await _ms(t, 100);
      // atualização (refresh): carregando com valor anterior
      host.value = const AsyncValue<MentalMapData>.loading()
          .copyWithPrevious(data());
      await _ms(t, 600);
      expect(find.byKey(const ValueKey('mapa-real')), findsOneWidget);
      expect(find.byKey(MapEntryGate.loadingKey), findsNothing);
    });

    testWidgets('dispose no meio da saída: sem exceção nem ticker pendente',
        (t) async {
      await mount(t, const AsyncValue<MentalMapData>.loading());
      await _ms(t, 400);
      host.value = data();
      await _ms(t, 100);
      disposed = true;
      host.value = data(); // reconstrói sem o gate
      await _ms(t, 50);
      // genérico: byType exigiria o tipo exato e passaria sempre
      expect(find.byWidgetPredicate((w) => w is MapEntryGate), findsNothing);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(t.hasRunningAnimations, isFalse);
    });
  });
}
