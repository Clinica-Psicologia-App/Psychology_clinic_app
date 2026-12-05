// Tema do Mapa mental, claro ou escuro à escolha: botão, cores por papel,
// escolha por conta no aparelho, carga, nível aberto e Síntese. Dados fictícios.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/core/theme/mental_map_theme_preference.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_data.dart';
import 'package:terapia_esquema/features/mental_map/presentation/mental_map_clinical_summary_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/patient_mental_map_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/constellation/tree_view.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/glass/map_night.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';

import 'mental_map_tree_stage_test.dart'
    show circle, expectNoSplitWords, settle, treeData;
import 'support_mapa_lab_fixture.dart';

const _ctx = StaffMentalMapContext(
  role: ProfileRole.psychologist,
  patientId: 'pac-1',
);

const _otherPsi = UserProfile(
  id: 'psi-2',
  clinicId: 'clinic-1',
  role: ProfileRole.psychologist,
  fullName: 'Outra Psicóloga Teste',
  email: 'psi2@example.com',
  isActive: true,
);

const _dark = 'Tema do mapa: escuro';
const _light = 'Tema do mapa: claro';

int _loads = 0;

enum _Screen { map, summary }

Widget _app({
  required bool patient,
  UserProfile? profile,
  bool appDark = false,
  double scale = 1.0,
  Completer<MentalMapData>? pending,
  _Screen screen = _Screen.map,
}) {
  final logged = profile ?? (patient ? mapPatientProfile : mapPsiProfile);
  Future<MentalMapData> load() {
    _loads++;
    return pending?.future ?? Future.value(treeData());
  }

  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      authControllerProvider.overrideWith((ref) => FakeMapAuth(logged)),
      patientDetailProvider('pac-1').overrideWith(
        (ref) => const Patient(id: 'pac-1', fullName: 'Marina Silveira'),
      ),
      if (patient) ...[
        myPatientIdProvider.overrideWith((ref) => 'pac-1'),
        myMentalMapProvider.overrideWith(() => _MyMap(load)),
      ] else
        staffMentalMapProvider(_ctx).overrideWith((ref) => load()),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: appDark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: switch (screen) {
        _Screen.summary => const MentalMapClinicalSummaryPage(
            role: ProfileRole.psychologist,
            patientId: 'pac-1',
          ),
        _Screen.map => patient
            ? const PatientMentalMapPage()
            : const StaffPatientMentalMapPage(
                role: ProfileRole.psychologist,
                patientId: 'pac-1',
              ),
      },
    ),
  );
}

class _MyMap extends MyMentalMapNotifier {
  _MyMap(this.load);
  final Future<MentalMapData> Function() load;
  @override
  Future<MentalMapData> build() => load();
}

void _phone(WidgetTester t, [Size size = const Size(412, 915)]) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.view.padding = const FakeViewPadding(top: 24);
  addTearDown(t.view.reset);
}

Future<void> _open(WidgetTester t, Widget app, [int frames = 22]) async {
  await t.pumpWidget(app);
  await settle(t, frames);
}

Future<void> _toggle(WidgetTester t, String current) async {
  await t.tap(find.bySemanticsLabel(current));
  await settle(t);
}

Color _page(WidgetTester t) =>
    t.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor!;

/// Aparência em uso no palco.
MapPalette _look(WidgetTester t) =>
    t.widget<MapLook>(find.byType(MapLook)).palette;

Brightness? _statusIcons(WidgetTester t) => t.binding.renderViews.first
    .debugLayer
    ?.find<SystemUiOverlayStyle>(const Offset(200, 0))
    ?.statusBarIconBrightness;

List<Color> _loadingColors(WidgetTester t) {
  final box = t.widget<DecoratedBox>(find
      .descendant(
          of: find.byKey(const ValueKey('map-overlay')),
          matching: find.byType(DecoratedBox))
      .first);
  return ((box.decoration as BoxDecoration).gradient! as LinearGradient).colors;
}

Future<String?> _stored(String id) async =>
    (await SharedPreferences.getInstance()).getString(visualThemeKey(id));

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(
        File('assets/fonts/$f').readAsBytesSync(),
        fontFamily: 'Poppins',
      );
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _loads = 0;
  });

  group('padrão sem escolha', () {
    testWidgets('psicóloga no azul escuro, mesmo com o app claro', (t) async {
      _phone(t);
      await _open(t, _app(patient: false));
      expect(_look(t), MapPalette.blueDark);
      // a base sob o palco continua seguindo o tema do app, como antes
      expect(_page(t), MapPalette.blueLight.base);
      expect(find.bySemanticsLabel(_dark), findsOneWidget);
      expect(_statusIcons(t), Brightness.light);
      expect(await _stored('psi-1'), isNull, reason: 'abrir não grava nada');
    });

    for (final appDark in [false, true]) {
      testWidgets('paciente segue o app (${appDark ? 'escuro' : 'claro'})',
          (t) async {
        _phone(t);
        await _open(t, _app(patient: true, appDark: appDark));
        expect(_page(t), appDark ? kMapNavy : const Color(0xFFEFF6FF));
        expect(find.bySemanticsLabel(appDark ? _dark : _light), findsOneWidget);
      });
    }
  });

  group('escolha', () {
    testWidgets(
        'psicóloga: azul claro na hora, sem recarregar, volta ao reabrir',
        (t) async {
      _phone(t);
      await _open(t, _app(patient: false));
      expect(_loads, 1);

      await _toggle(t, _dark);
      expect(_page(t), MapPalette.blueLight.base);
      expect(find.bySemanticsLabel(_light), findsOneWidget);
      expect(_statusIcons(t), Brightness.dark);
      expect(_loads, 1, reason: 'trocar o tema não pede o mapa de novo');
      expect(await _stored('psi-1'), 'light');

      // app reaberto, mesma conta
      await _open(t, _app(patient: false));
      expect(_page(t), MapPalette.blueLight.base);

      await _toggle(t, _light);
      expect(_page(t), MapPalette.blueDark.base);
      expect(await _stored('psi-1'), 'dark');
    });

    testWidgets('paciente: os mesmos azuis da psicóloga', (t) async {
      _phone(t);
      await _open(t, _app(patient: true));
      await _toggle(t, _light);
      expect(_page(t), MapPalette.blueDark.base);
      expect(_statusIcons(t), Brightness.light);
      await _toggle(t, _dark);
      expect(_page(t), MapPalette.blueLight.base);
      expect(_statusIcons(t), Brightness.dark);
      expect(_loads, 1);
      expect(await _stored('pac-1'), 'light');
    });

    testWidgets('a escolha vale mais que o tema do app', (t) async {
      SharedPreferences.setMockInitialValues(
          {visualThemeKey('pac-1'): 'light'});
      _phone(t);
      await _open(t, _app(patient: true, appDark: true));
      expect(_page(t), MapPalette.blueLight.base);
    });

    testWidgets('outra conta no mesmo aparelho não herda; a dona reencontra',
        (t) async {
      _phone(t);
      await _open(t, _app(patient: false));
      await _toggle(t, _dark);

      await _open(t, _app(patient: false, profile: _otherPsi));
      expect(_look(t), MapPalette.blueDark);
      expect(await _stored('psi-2'), isNull);

      await _open(t, _app(patient: true, appDark: true));
      expect(_page(t), kMapNavy, reason: 'a escolha da outra conta não vale');

      await _open(t, _app(patient: false));
      expect(_page(t), MapPalette.blueLight.base);
      expect(await _stored('psi-1'), 'light');
    });

    testWidgets('valor estranho no disco é ignorado', (t) async {
      SharedPreferences.setMockInitialValues(
          {visualThemeKey('psi-1'): 'system'});
      _phone(t);
      await _open(t, _app(patient: false));
      expect(_look(t), MapPalette.blueDark);
    });

    for (final patient in [false, true]) {
      testWidgets(
          '${patient ? 'paciente' : 'psicóloga'}: com um nível aberto a árvore '
          'inteira muda e o nível continua', (t) async {
        _phone(t);
        await _open(t, _app(patient: patient));
        await t.tap(circle('Esquemas'));
        await settle(t, 12);
        bool levelDark() =>
            t.widget<TreeLevels>(find.byType(TreeLevels)).dark;
        bool trailDark() => t.widget<TreeTrail>(find.byType(TreeTrail)).dark;
        final before = levelDark();
        await _toggle(t, before ? _dark : _light);
        expect(levelDark(), !before);
        expect(trailDark(), !before);
        expect(find.byType(TreeTrail), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  });

  group('carga', () {
    for (final (patient, choice, palette) in const [
      (false, 'light', MapPalette.blueLight),
      (false, 'dark', MapPalette.blueDark),
      (true, 'light', MapPalette.blueLight),
      (true, 'dark', MapPalette.blueDark),
    ]) {
      testWidgets('${patient ? 'paciente' : 'psicóloga'} $choice', (t) async {
        SharedPreferences.setMockInitialValues(
            {visualThemeKey(patient ? 'pac-1' : 'psi-1'): choice});
        _phone(t);
        await _open(t, _app(patient: patient, pending: Completer()), 3);
        expect(_loadingColors(t), palette.gradient);
        expect(_page(t), palette.base);
        expect(_statusIcons(t),
            palette.dark ? Brightness.light : Brightness.dark);
        await t.pumpWidget(const SizedBox());
      });
    }
  });

  group('corrida: disco × toque', () {
    testWidgets('escolha antes do disco: disco não sobrescreve', (t) async {
      // Prefs isoladas para _load: cache com 'light', separado do choose.
      SharedPreferencesStorePlatform.instance =
          InMemorySharedPreferencesStore.withData(
              {'flutter.${visualThemeKey('pac-1')}': 'light'});
      SharedPreferences.resetStatic();
      final loadPrefs = await SharedPreferences.getInstance();

      // Singleton compartilhado (choose.getInstance): começa vazio.
      SharedPreferences.setMockInitialValues({});

      // Gate: _load só recebe loadPrefs quando o gate abrir.
      final gate = Completer<void>();
      VisualThemeController.prefsFactory = () async {
        await gate.future;
        return loadPrefs;
      };
      addTearDown(
          () => VisualThemeController.prefsFactory = SharedPreferences.getInstance);

      _phone(t);
      await _open(t, _app(patient: true), 5);
      expect(find.bySemanticsLabel(_light), findsOneWidget);

      // choose(dark): state = dark sincronamente; setString vai ao singleton vazio.
      final container = ProviderScope.containerOf(
          t.element(find.byType(MaterialApp)));
      // ignore: unawaited_futures
      container.read(visualThemeProvider.notifier).choose(Brightness.dark);
      await settle(t, 3);
      expect(_page(t), MapPalette.blueDark.base,
          reason: 'choose(dark) imediato');

      // Libera o gate: _load recebe loadPrefs com 'light' (isolado do choose).
      // _chosen: state != null → descarta → mantém dark.
      gate.complete();
      await settle(t);

      expect(container.read(visualThemeProvider), Brightness.dark,
          reason: 'guardião _chosen: estado mantém escolha dark');
      expect(_page(t), MapPalette.blueDark.base,
          reason: 'UI reflete dark após gate');
      expect(await _stored('pac-1'), 'dark',
          reason: 'choose gravou dark no disco');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('sem toque: disco é respeitado (caso inverso)', (t) async {
      final gate = Completer<void>();
      SharedPreferencesStorePlatform.instance = _GatedPrefsStore(
        gate: gate,
        data: {'flutter.${visualThemeKey('pac-1')}': 'dark'},
      );
      SharedPreferences.resetStatic();

      _phone(t);
      await _open(t, _app(patient: true), 5);
      // Prefs bloqueadas → estado nulo → padrão light.
      expect(find.bySemanticsLabel(_light), findsOneWidget);

      // Sem toque: libera o disco diretamente.
      gate.complete();
      await settle(t);

      // _load lê 'dark' do disco e aplica (state era null → _chosen() = false).
      expect(_page(t), MapPalette.blueDark.base,
          reason: 'disco aplicado ao estado');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  });

  group('Síntese clínica', () {
    ThemeData theme(WidgetTester t) =>
        Theme.of(t.element(find.byType(ListView).first));

    testWidgets('sem escolha segue o app, como antes', (t) async {
      _phone(t);
      await _open(t, _app(patient: false, screen: _Screen.summary));
      expect(theme(t).brightness, Brightness.light);
      expect(find.byType(MapNight), findsNothing);
    });

    for (final (choice, appDark, palette) in const [
      ('dark', false, MapPalette.blueDark),
      ('light', true, MapPalette.blueLight),
    ]) {
      testWidgets('escolha $choice', (t) async {
        SharedPreferences.setMockInitialValues(
            {visualThemeKey('psi-1'): choice});
        _phone(t);
        await _open(
            t,
            _app(
                patient: false,
                appDark: appDark,
                screen: _Screen.summary));
        expect(theme(t).brightness,
            palette.dark ? Brightness.dark : Brightness.light);
        expect(_page(t), palette.base);
        expect(MapNight.isDark(t.element(find.byType(ListView).first)),
            palette.dark);
        expect(t.takeException(), isNull);
      });
    }
  });

  group('360 px, texto 1,3', () {
    for (final patient in [false, true]) {
      for (final choice in ['light', 'dark']) {
        testWidgets('${patient ? 'paciente' : 'psicóloga'} $choice',
            (t) async {
          final handle = t.ensureSemantics();
          SharedPreferences.setMockInitialValues(
              {visualThemeKey(patient ? 'pac-1' : 'psi-1'): choice});
          _phone(t, const Size(360, 800));
          await _open(t, _app(patient: patient, scale: 1.3));
          expect(t.takeException(), isNull);
          final button =
              find.bySemanticsLabel(choice == 'dark' ? _dark : _light);
          final rect = t.getRect(button);
          expect(rect.width, greaterThanOrEqualTo(48));
          expect(rect.height, greaterThanOrEqualTo(48));
          expect(rect.right, lessThanOrEqualTo(360));
          expectNoSplitWords(t, 'tema');
          await t.tap(circle('Esquemas'));
          await settle(t, 12);
          expect(t.takeException(), isNull);
          handle.dispose();
        });
      }
    }
  });

  for (final palette in const [
    MapPalette.blueLight,
    MapPalette.blueDark,
  ]) {
    test('contraste AA do texto sobre o fundo ${palette.base}', () {
      double ratio(Color a, Color b) {
        final x = a.computeLuminance(), y = b.computeLuminance();
        return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
      }

      final inks = palette.dark
          ? [Colors.white, Colors.white.withValues(alpha: .76)]
          : const [kMapNavy, Color(0xFF4A5568)];
      for (final bg in [...palette.gradient, palette.panel]) {
        for (final ink in inks) {
          expect(ratio(Color.alphaBlend(ink, bg), bg),
              greaterThanOrEqualTo(4.5));
        }
      }
    });
  }
}

/// Loja de prefs que trava getAll até [gate] ser completado.
/// Permite interceptar _load em VisualThemeController para simular corrida
/// com choose() e verificar que _chosen() descarta a leitura atrasada.
class _GatedPrefsStore extends SharedPreferencesStorePlatform {
  _GatedPrefsStore({
    required Completer<void> gate,
    required Map<String, Object> data,
  })  : _gate = gate,
        _inner = InMemorySharedPreferencesStore.withData(data);

  final Completer<void> _gate;
  final InMemorySharedPreferencesStore _inner;

  @override
  bool get isMock => true;

  @override
  Future<Map<String, Object>> getAll() async {
    await _gate.future;
    return _inner.getAll();
  }

  @override
  Future<bool> clear() => _inner.clear();

  @override
  Future<bool> remove(String key) => _inner.remove(key);

  @override
  Future<bool> setValue(String valueType, String key, Object value) =>
      _inner.setValue(valueType, key, value);
}
