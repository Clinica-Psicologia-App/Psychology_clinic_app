// Mapa em árvore, Etapa 2c: falha ao atualizar o mapa, nas duas visões (aviso e
// "Tentar de novo"), dado novo com nível aberto, recusa de papel na página da
// equipe e a Síntese passando pelo redirect do roteador. Dados fictícios.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:terapia_esquema/core/errors/app_exception.dart';
import 'package:terapia_esquema/core/errors/error_mapper.dart';
import 'package:terapia_esquema/core/router/app_router.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/legal/providers/legal_consent_providers.dart';
import 'package:terapia_esquema/features/mental_map/data/mental_map_repository.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_data.dart';
import 'package:terapia_esquema/features/mental_map/presentation/mental_map_clinical_summary_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/mental_map_routes.dart';
import 'package:terapia_esquema/features/mental_map/presentation/patient_mental_map_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/constellation/constellation_stage.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/map_entry_state.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';

import 'mental_map_tree_stage_test.dart'
    show circle, expectNoSplitWords, focusOf, node, settle, treeData;
import 'support_mapa_lab_fixture.dart';

const _ctx = StaffMentalMapContext(
  role: ProfileRole.psychologist,
  patientId: 'pac-1',
);

const _adminProfile = UserProfile(
  id: 'adm-1',
  clinicId: 'clinic-1',
  role: ProfileRole.platformAdmin,
  fullName: 'Admin Teste',
  email: 'adm@example.com',
  isActive: true,
);

const _domain = 'schemas/domain/disconnection';
const _schema = 'schemas/YSQ_SCHEMA_DEFECTIVENESS_SHAME';
const _notice = 'Não foi possível atualizar o mapa';
const _again = 'Tentar de novo';

/// [treeData] sem o perfil compartilhado e/ou sem o questionário de esquemas.
MentalMapData _without({bool personality = false, bool schemas = false}) {
  final d = treeData();
  return MentalMapData(
    patientName: d.patientName,
    caseMap: d.caseMap,
    caseSummary: d.caseSummary,
    validationSummary: d.validationSummary,
    clinicalCore: d.clinicalCore,
    historyLinks: d.historyLinks,
    therapyPlan: d.therapyPlan,
    questionnaires:
        schemas ? d.questionnaires.skip(1).toList() : d.questionnaires,
    activeProblems: d.activeProblems,
    activeGoals: d.activeGoals,
    recentCheckIn: d.recentCheckIn,
    recentMonitors: d.recentMonitors,
    recentTimelineEvents: d.recentTimelineEvents,
    genogram: d.genogram,
    personalityAssessments: personality ? const [] : d.personalityAssessments,
  );
}

AppException _boom() =>
    AppException(code: AppExceptionCodes.unknown, message: 'falha fictícia');

/// Servidor fictício: devolve [data] ou falha.
class _Repo implements MentalMapRepository {
  MentalMapData data = treeData();
  bool fail = false;

  /// Erro da próxima falha (por padrão, um erro qualquer).
  Object? error;
  int loads = 0;

  @override
  Future<MentalMapData> loadForPatient(String patientId) => loadMyMentalMap();

  @override
  Future<MentalMapData> loadMyMentalMap() async {
    loads++;
    if (fail) throw error ?? _boom();
    return data;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Id {
  bool fail = false;
  Object? error;
}

void _view(WidgetTester t, Size size) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  t.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(t.view.reset);
}

Widget _host(List<Override> overrides, Widget page,
        {double scale = 1, bool dark = false}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: page,
      ),
    );

Future<void> _pumpPatient(
  WidgetTester t,
  _Repo repo, {
  _Id? id,
  Size size = const Size(412, 915),
  double scale = 1,
  bool dark = false,
}) async {
  _view(t, size);
  await t.pumpWidget(_host([
    authControllerProvider
        .overrideWith((ref) => FakeMapAuth(mapPatientProfile)),
    myPatientIdProvider.overrideWith((ref) async {
      if (id?.fail ?? false) {
        throw id?.error ?? _boom();
      }
      return 'pac-1';
    }),
    mentalMapRepositoryProvider.overrideWithValue(repo),
  ], const PatientMentalMapPage(), scale: scale, dark: dark));
  await settle(t, 22);
}

ProviderContainer _container(WidgetTester t, Type page) =>
    ProviderScope.containerOf(t.element(find.byType(page)));

Future<void> _refresh(WidgetTester t) async {
  await _container(t, PatientMentalMapPage)
      .read(myMentalMapProvider.notifier)
      .refresh();
  await settle(t);
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await settle(t);
}

bool _canPop(WidgetTester t) => t
    .widget<PopScope>(find.descendant(
        of: find.byType(MentalMapConstellationStage),
        matching: find.byWidgetPredicate((w) => w is PopScope)))
    .canPop;

/// Visão geral de verdade: sem nível, câmera inicial e voltar livre.
void _expectHome(WidgetTester t) {
  expect(find.byKey(const ValueKey('tree-trail-current')), findsNothing);
  expect(
      find.byWidgetPredicate((w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('tree-')),
      findsNothing);
  expect(circle('Esquemas'), findsOneWidget);
  final probe = MentalMapConstellationStage.debugProbe!;
  expect(probe.cameraScale, closeTo(1, .001));
  expect(probe.keptAlive, isFalse);
  expect(_canPop(t), isTrue);
}

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(
        File('assets/fonts/$f').readAsBytesSync(),
        fontFamily: 'Poppins',
      );
    }
  });

  group('paciente: falha ao atualizar com o mapa na tela', () {
    testWidgets('aviso aparece; "Tentar de novo" atualiza e o aviso sai',
        (t) async {
      final h = t.ensureSemantics();
      final repo = _Repo();
      await _pumpPatient(t, repo);
      expect(find.text(_notice), findsNothing);

      repo.fail = true;
      await _refresh(t);
      expect(find.text(_notice), findsOneWidget);
      expect(circle('Esquemas'), findsOneWidget, reason: 'o mapa continua');
      expect(find.byKey(MapEntryGate.errorKey), findsNothing);
      final button = find.bySemanticsLabel(_again);
      expect(t.getSize(button).shortestSide, greaterThanOrEqualTo(48));

      // tentou e falhou de novo: o aviso volta
      var before = repo.loads;
      await _tap(t, button);
      expect(repo.loads, before + 1);
      expect(find.text(_notice), findsOneWidget);

      repo.fail = false;
      before = repo.loads;
      await _tap(t, button);
      expect(repo.loads, before + 1);
      expect(find.text(_notice), findsNothing);
      expect(t.takeException(), isNull);
      h.dispose();
    });

    testWidgets('recálculo do provider que falha também avisa', (t) async {
      final repo = _Repo();
      await _pumpPatient(t, repo);
      repo.fail = true;
      _container(t, PatientMentalMapPage).invalidate(myMentalMapProvider);
      await settle(t);
      expect(find.text(_notice), findsOneWidget);
      expect(find.byType(MentalMapConstellationStage), findsOneWidget);
    });

    testWidgets('falha ao reidentificar a paciente também avisa', (t) async {
      final repo = _Repo();
      final id = _Id();
      await _pumpPatient(t, repo, id: id);
      id.fail = true;
      _container(t, PatientMentalMapPage).invalidate(myPatientIdProvider);
      await settle(t);
      expect(find.text(_notice), findsOneWidget);
      expect(find.byType(MentalMapConstellationStage), findsOneWidget);
    });

    for (final dark in [false, true]) {
      testWidgets(
          '360x800 texto 1,3 ${dark ? 'escuro' : 'claro'}: aviso não cobre '
          'nada e não parte palavra', (t) async {
        final h = t.ensureSemantics();
        final repo = _Repo();
        await _pumpPatient(t, repo,
            size: const Size(360, 800), scale: 1.3, dark: dark);
        repo.fail = true;
        await _refresh(t);
        final bar = t
            .getRect(find.byKey(ConstellationNotice.messageKey))
            .expandToInclude(t.getRect(find.bySemanticsLabel(_again)));
        for (final title in ['Esquemas', 'História / Vínculos', 'Estilos parentais']) {
          expect(t.getRect(circle(title)).overlaps(bar), isFalse,
              reason: title);
        }
        expect(
            t.getRect(find.bySemanticsLabel('Voltar')).overlaps(bar), isFalse);
        expectNoSplitWords(t, 'aviso');
        expect(t.takeException(), isNull);

        // com nível aberto o aviso continua, acima da trilha
        await _tap(t, circle('Esquemas'));
        final msg = t.getRect(find.byKey(ConstellationNotice.messageKey));
        final trail =
            t.getRect(find.byKey(const ValueKey('tree-trail-current')));
        expect(trail.top, greaterThanOrEqualTo(msg.bottom));
        expect(t.getRect(node(_domain)).top, greaterThan(trail.bottom));
        expect(t.takeException(), isNull);
        h.dispose();
      });
    }
  });

  group('psicóloga: falha ao atualizar com o mapa na tela', () {
    Future<_Repo> pumpStaff(
      WidgetTester t, {
      Size size = const Size(412, 915),
      double scale = 1,
      bool dark = false,
    }) async {
      final repo = _Repo();
      _view(t, size);
      await t.pumpWidget(_host([
        authControllerProvider
            .overrideWith((ref) => FakeMapAuth(mapPsiProfile)),
        patientDetailProvider('pac-1').overrideWith(
            (ref) => const Patient(id: 'pac-1', fullName: 'Marina Silveira')),
        mentalMapRepositoryProvider.overrideWithValue(repo),
      ], const StaffPatientMentalMapPage(
          role: ProfileRole.psychologist, patientId: 'pac-1'),
          scale: scale, dark: dark));
      await settle(t, 22);
      return repo;
    }

    Future<void> refresh(WidgetTester t) async {
      _container(t, StaffPatientMentalMapPage)
          .invalidate(staffMentalMapProvider(_ctx));
      await settle(t);
    }

    testWidgets('aviso aparece; "Tentar de novo" atualiza e o aviso sai',
        (t) async {
      final h = t.ensureSemantics();
      final repo = await pumpStaff(t);
      expect(find.text(_notice), findsNothing);

      repo.fail = true;
      await refresh(t);
      expect(find.text(_notice), findsOneWidget);
      expect(circle('Esquemas'), findsOneWidget, reason: 'o mapa continua');
      expect(find.byKey(MapEntryGate.errorKey), findsNothing);
      final button = find.bySemanticsLabel(_again);
      expect(t.getSize(button).shortestSide, greaterThanOrEqualTo(48));

      var before = repo.loads;
      await _tap(t, button);
      expect(repo.loads, before + 1);
      expect(find.text(_notice), findsOneWidget);

      repo.fail = false;
      before = repo.loads;
      await _tap(t, button);
      expect(repo.loads, before + 1);
      expect(find.text(_notice), findsNothing);
      expect(t.takeException(), isNull);
      h.dispose();
    });

    testWidgets('puxar para atualizar que falha: aviso, sem exceção solta',
        (t) async {
      final repo = await pumpStaff(t);
      repo.fail = true;
      final before = repo.loads;
      final done = t
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await settle(t);
      await expectLater(done, completes);
      expect(repo.loads, before + 1);
      expect(find.text(_notice), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    for (final dark in [false, true]) {
      testWidgets(
          '360x800 texto 1,3, tema ${dark ? 'escuro' : 'claro'}: aviso não '
          'cobre nada e não parte palavra', (t) async {
        final h = t.ensureSemantics();
        final repo = await pumpStaff(t,
            size: const Size(360, 800), scale: 1.3, dark: dark);
        repo.fail = true;
        await refresh(t);
        final bar = t
            .getRect(find.byKey(ConstellationNotice.messageKey))
            .expandToInclude(t.getRect(find.bySemanticsLabel(_again)));
        for (final other in [
          circle('Esquemas'),
          circle('História / Vínculos'),
          circle('Estilos parentais'),
          find.bySemanticsLabel('Voltar'),
          find.bySemanticsLabel('Aproximar'),
          find.text('Formulação visual do caso'),
          find.text('Em construção'),
        ]) {
          expect(t.getRect(other).overlaps(bar), isFalse, reason: '$other');
        }
        expectNoSplitWords(t, 'aviso da psicóloga');
        expect(t.takeException(), isNull);

        await _tap(t, circle('Esquemas'));
        final msg = t.getRect(find.byKey(ConstellationNotice.messageKey));
        final trail =
            t.getRect(find.byKey(const ValueKey('tree-trail-current')));
        expect(trail.top, greaterThanOrEqualTo(msg.bottom));
        expect(t.getRect(node(_domain)).top, greaterThan(trail.bottom));
        expect(t.takeException(), isNull);
        h.dispose();
      });
    }
  });

  group('acesso negado numa atualização: o mapa anterior sai', () {
    final denied = <String, Object>{
      'forbidden': AppException(
          code: AppExceptionCodes.forbidden, message: 'interno do servidor'),
      'unauthorized': AppException(
          code: AppExceptionCodes.unauthorized, message: 'interno do servidor'),
      'sessão expirada': AppException(
          code: AppExceptionCodes.sessionExpired,
          message: 'interno do servidor'),
      'Postgres 42501 sem mapear':
          const PostgrestException(message: 'permission denied', code: '42501'),
    };

    Future<_Repo> pumpStaff(WidgetTester t) async {
      final repo = _Repo();
      _view(t, const Size(412, 915));
      await t.pumpWidget(_host([
        authControllerProvider
            .overrideWith((ref) => FakeMapAuth(mapPsiProfile)),
        patientDetailProvider('pac-1').overrideWith(
            (ref) => const Patient(id: 'pac-1', fullName: 'Marina Silveira')),
        mentalMapRepositoryProvider.overrideWithValue(repo),
      ], const StaffPatientMentalMapPage(
          role: ProfileRole.psychologist, patientId: 'pac-1')));
      await settle(t, 22);
      return repo;
    }

    void expectGone(WidgetTester t, String message) {
      expect(find.byType(MentalMapConstellationStage), findsNothing);
      expect(find.text(_notice), findsNothing);
      expect(find.textContaining('Marina'), findsNothing);
      expect(find.textContaining('interno'), findsNothing);
      expect(find.text(message), findsOneWidget);
      expect(t.takeException(), isNull);
    }

    for (final patient in [true, false]) {
      final who = patient ? 'paciente' : 'psicóloga';
      for (final e in denied.entries) {
        testWidgets(
            '$who, ${e.key}: some; outra falha não traz de volta; sucesso sim',
            (t) async {
          final repo = patient ? _Repo() : await pumpStaff(t);
          if (patient) await _pumpPatient(t, repo);
          expect(find.byType(MentalMapConstellationStage), findsOneWidget);

          Future<void> update() async {
            if (patient) {
              await _refresh(t);
            } else {
              _container(t, StaffPatientMentalMapPage)
                  .invalidate(staffMentalMapProvider(_ctx));
              await settle(t);
            }
          }

          final message = userMessageForCode(mapToAppException(e.value).code);
          repo
            ..fail = true
            ..error = e.value;
          await update();
          expectGone(t, message);

          // sem internet na tentativa seguinte: o mapa antigo não volta
          repo.error = null;
          await _tap(t, find.text(_again));
          expectGone(t, message);

          repo.fail = false;
          await _tap(t, find.text(_again));
          expect(find.byType(MentalMapConstellationStage), findsOneWidget);
          expect(find.text(message), findsNothing);
          expect(find.text(_notice), findsNothing);
          expect(t.takeException(), isNull);
        });
      }
    }

    testWidgets('paciente: sem permissão ao reidentificar também tira o mapa',
        (t) async {
      final repo = _Repo();
      final id = _Id();
      await _pumpPatient(t, repo, id: id);
      id
        ..fail = true
        ..error = denied['unauthorized'];
      _container(t, PatientMentalMapPage).invalidate(myPatientIdProvider);
      await settle(t);
      expect(find.byType(MentalMapConstellationStage), findsNothing);
      expect(find.text(userMessageForCode(AppExceptionCodes.unauthorized)),
          findsOneWidget);
    });
  });

  group('dado novo com nível aberto', () {
    testWidgets('perfil deixa de ser compartilhado: volta à visão geral',
        (t) async {
      final h = t.ensureSemantics();
      final repo = _Repo();
      await _pumpPatient(t, repo);
      await _tap(t, circle('Personalidade'));
      expect(focusOf('personality'), findsOneWidget);
      expect(_canPop(t), isFalse);

      repo.data = _without(personality: true);
      await _refresh(t);
      _expectHome(t);
      expect(find.bySemanticsLabel('Personalidade: Pendente'), findsOneWidget);

      // o dado volta: o nível antigo não reaparece sozinho
      repo.data = treeData();
      await _refresh(t);
      _expectHome(t);
      await _tap(t, circle('Personalidade'));
      expect(focusOf('personality'), findsOneWidget);
      expect(t.takeException(), isNull);
      h.dispose();
    });

    testWidgets('ramo fundo some (psicóloga): volta à visão geral', (t) async {
      final h = t.ensureSemantics();
      final data = StateProvider<MentalMapData>((_) => treeData());
      _view(t, const Size(412, 915));
      await t.pumpWidget(_host([
        authControllerProvider
            .overrideWith((ref) => FakeMapAuth(mapPsiProfile)),
        patientDetailProvider('pac-1').overrideWith(
            (ref) => const Patient(id: 'pac-1', fullName: 'Marina Silveira')),
        staffMentalMapProvider(_ctx)
            .overrideWith((ref) async => ref.watch(data)),
      ], const StaffPatientMentalMapPage(
          role: ProfileRole.psychologist, patientId: 'pac-1')));
      await settle(t, 22);
      await _tap(t, circle('Esquemas'));
      await _tap(t, node(_domain));
      await _tap(t, node(_schema));
      expect(focusOf(_schema), findsOneWidget);

      // dado novo com o ramo de pé: o nível fica
      final notifier = _container(t, StaffPatientMentalMapPage)
          .read(data.notifier);
      notifier.state = _without(personality: true);
      await settle(t);
      expect(focusOf(_schema), findsOneWidget);
      expect(_canPop(t), isFalse);

      notifier.state = _without(schemas: true);
      await settle(t);
      _expectHome(t);
      expect(t.takeException(), isNull);
      h.dispose();
    });
  });

  group('página da equipe: o papel da rota não basta', () {
    final cases = <String, (ProfileRole, UserProfile, bool)>{
      'paciente logado na rota da psicóloga': (
        ProfileRole.psychologist,
        mapPatientProfile,
        false
      ),
      'rota com papel de paciente': (ProfileRole.patient, mapPsiProfile, false),
      'psicóloga': (ProfileRole.psychologist, mapPsiProfile, true),
      'admin na rota da psicóloga': (
        ProfileRole.psychologist,
        _adminProfile,
        false
      ),
      'psicóloga na rota de admin': (
        ProfileRole.platformAdmin,
        mapPsiProfile,
        false
      ),
      'admin na rota de admin': (
        ProfileRole.platformAdmin,
        _adminProfile,
        true
      ),
    };
    for (final e in cases.entries) {
      final (role, profile, allowed) = e.value;
      testWidgets('${e.key}: ${allowed ? 'abre' : 'recusa sem pedir o dado'}',
          (t) async {
        var loads = 0;
        _view(t, const Size(412, 915));
        await t.pumpWidget(_host([
          authControllerProvider.overrideWith((ref) => FakeMapAuth(profile)),
          patientDetailProvider('pac-1').overrideWith(
              (ref) => const Patient(id: 'pac-1', fullName: 'Marina Silveira')),
          staffMentalMapProvider(
                  StaffMentalMapContext(role: role, patientId: 'pac-1'))
              .overrideWith((ref) async {
            loads++;
            return treeData();
          }),
        ], StaffPatientMentalMapPage(role: role, patientId: 'pac-1')));
        await settle(t, 22);
        expect(find.byType(MentalMapConstellationStage),
            allowed ? findsOneWidget : findsNothing);
        expect(find.text(userMessageForCode(AppExceptionCodes.forbidden)),
            allowed ? findsNothing : findsOneWidget);
        expect(loads, allowed ? 1 : 0);
        expect(t.takeException(), isNull);
      });
    }
  });

  group('Síntese pelo roteador do app', () {
    Future<(GoRouter, List<int>)> pumpApp(
        WidgetTester t, UserProfile profile) async {
      _view(t, const Size(412, 915));
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      SharedPreferences.setMockInitialValues({
        'coach_seen_tour_home_psicologo': true,
        'coach_seen_tour_home_paciente': true,
      });
      final loads = <int>[];
      late GoRouter router;
      await t.pumpWidget(ProviderScope(
        overrides: [
          authControllerProvider.overrideWith((ref) => FakeMapAuth(profile)),
          legalConsentProvider.overrideWith((ref, id) => true),
          staffMentalMapProvider(_ctx).overrideWith((ref) async {
            loads.add(1);
            return treeData();
          }),
        ],
        child: Consumer(builder: (context, ref, _) {
          router = ref.watch(appRouterProvider);
          return MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
            locale: const Locale('pt', 'BR'),
            supportedLocales: const [Locale('pt', 'BR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
          );
        }),
      ));
      await settle(t, 10);
      router.go(MentalMapRoutes.staffClinicalSummary(
          role: ProfileRole.psychologist, patientId: 'pac-1'));
      await settle(t, 10);
      return (router, loads);
    }

    Future<void> leave(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
      // a Home atrás do redirect não tem servidor neste teste
      while (t.takeException() != null) {}
    }

    testWidgets('paciente é mandada para a Home e o dado não é pedido',
        (t) async {
      final (router, loads) = await pumpApp(t, mapPatientProfile);
      expect(router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.patientHome);
      expect(find.byType(MentalMapClinicalSummaryPage), findsNothing);
      expect(loads, isEmpty);
      await leave(t);
    });

    testWidgets('psicóloga chega à Síntese pela mesma rota', (t) async {
      final (router, loads) = await pumpApp(t, mapPsiProfile);
      expect(router.routerDelegate.currentConfiguration.uri.path,
          '/psychologist/patients/pac-1/mental-map/summary');
      expect(find.byType(MentalMapClinicalSummaryPage), findsOneWidget);
      expect(loads, hasLength(1));
      await leave(t);
    });
  });
}
