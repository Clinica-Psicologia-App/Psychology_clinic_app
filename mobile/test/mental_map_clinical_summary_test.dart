// Mapa em árvore, Etapa 2b: nada abaixo do mapa, Síntese clínica só da
// psicóloga (rota e página recusam outro papel), "i" da paciente, recorte que
// chega à tela dela e a visão inicial (selos, palavras inteiras, sem "+").
// Dados fictícios.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:terapia_esquema/core/errors/app_exception.dart';
import 'package:terapia_esquema/core/errors/error_mapper.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_data.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_problem_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_tree.dart';
import 'package:terapia_esquema/features/mental_map/presentation/mental_map_clinical_summary_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/mental_map_route_helpers.dart';
import 'package:terapia_esquema/features/mental_map/presentation/mental_map_routes.dart';
import 'package:terapia_esquema/features/mental_map/presentation/patient_mental_map_page.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/constellation/constellation_stage.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/map_entry_state.dart';
import 'package:terapia_esquema/features/mental_map/presentation/widgets/mental_map_widgets.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';

import 'mental_map_tree_stage_test.dart'
    show circle, expectNoSplitWords, node, pumpTree, settle, treeData;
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

const _disclaimer = 'Mapa mental em construção. Esta visão organiza informações '
    'registradas, mas não substitui avaliação clínica.';

/// Conta quantas vezes o dado completo foi pedido.
class _Spy {
  int staff = 0;
  int patient = 0;
}

class _SpyMyMap extends MyMentalMapNotifier {
  _SpyMyMap(this.spy);
  final _Spy spy;
  @override
  Future<MentalMapData> build() async {
    spy.patient++;
    return fullMapData();
  }
}

Future<void> _pumpSummary(
  WidgetTester t, {
  required ProfileRole role,
  required UserProfile profile,
  required _Spy spy,
}) async {
  t.view.physicalSize = const Size(412, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      authControllerProvider.overrideWith((ref) => FakeMapAuth(profile)),
      staffMentalMapProvider(_ctx).overrideWith((ref) async {
        spy.staff++;
        return fullMapData();
      }),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: MentalMapClinicalSummaryPage(role: role, patientId: 'pac-1'),
    ),
  ));
  await settle(t, 20);
}

MentalMapData _withProblem(MentalMapData d, String title) => MentalMapData(
      patientName: d.patientName,
      caseMap: d.caseMap,
      caseSummary: d.caseSummary,
      validationSummary: d.validationSummary,
      clinicalCore: d.clinicalCore,
      historyLinks: d.historyLinks,
      therapyPlan: d.therapyPlan,
      questionnaires: d.questionnaires,
      activeProblems: [
        MentalMapProblemSummary(id: 'x', title: title, statusLabel: 'Ativo'),
      ],
      activeGoals: d.activeGoals,
      recentMonitors: d.recentMonitors,
      recentTimelineEvents: d.recentTimelineEvents,
      genogram: d.genogram,
    );

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(
        File('assets/fonts/$f').readAsBytesSync(),
        fontFamily: 'Poppins',
      );
    }
  });

  group('Síntese clínica', () {
    testWidgets('psicóloga: aviso, situação da revisão e síntese do caso',
        (t) async {
      final spy = _Spy();
      await _pumpSummary(t,
          role: ProfileRole.psychologist, profile: mapPsiProfile, spy: spy);
      expect(find.byType(MentalMapDisclaimerBanner), findsOneWidget);
      expect(find.text(_disclaimer), findsOneWidget);
      expect(find.byType(MentalMapValidationBanner), findsOneWidget);
      expect(find.byType(MentalMapCaseSummaryCard), findsOneWidget);
      expect(find.text('Padrão de autoexigência'), findsOneWidget);
      expect(spy.staff, 1);
      expect(t.takeException(), isNull);
    });

    final refused = <String, (ProfileRole, UserProfile)>{
      'rota de paciente': (ProfileRole.patient, mapPatientProfile),
      'rota de admin': (ProfileRole.platformAdmin, _adminProfile),
      'paciente logado': (ProfileRole.psychologist, mapPatientProfile),
      'admin logado': (ProfileRole.psychologist, _adminProfile),
    };
    for (final e in refused.entries) {
      testWidgets('recusa ${e.key} sem pedir o dado', (t) async {
        final spy = _Spy();
        await _pumpSummary(t, role: e.value.$1, profile: e.value.$2, spy: spy);
        expect(
            find.text(userMessageForCode(AppExceptionCodes.forbidden)),
            findsOneWidget);
        expect(find.byType(MentalMapCaseSummaryCard), findsNothing);
        expect(find.byType(MentalMapDisclaimerBanner), findsNothing);
        expect(find.text('Padrão de autoexigência'), findsNothing);
        expect(spy.staff, 0);
      });
    }

    test('a rota só existe no ramo da psicóloga', () {
      List<String> children(ProfileRole role) {
        final map = staffPatientMentalMapRoutes(role: role)
            .whereType<GoRoute>()
            .firstWhere((r) => r.path == 'mental-map');
        return [for (final r in map.routes.whereType<GoRoute>()) r.path];
      }

      expect(children(ProfileRole.psychologist), ['summary']);
      expect(children(ProfileRole.patient), isEmpty);
      expect(children(ProfileRole.platformAdmin), isEmpty);
      final patientPaths = [
        for (final r in patientMentalMapRoutes().whereType<GoRoute>())
          ...[r.path, ...r.routes.whereType<GoRoute>().map((c) => c.path)],
      ];
      expect(patientPaths, ['mental-map']);
      for (final role in [ProfileRole.patient, ProfileRole.platformAdmin]) {
        expect(
            () => MentalMapRoutes.staffClinicalSummary(
                role: role, patientId: 'pac-1'),
            throwsArgumentError);
      }
    });
  });

  group('botão do topo', () {
    testWidgets('psicóloga: abre a Síntese clínica', (t) async {
      final h = t.ensureSemantics();
      await pumpTree(t, patient: false);
      expect(find.bySemanticsLabel('Visão integrada'), findsNothing);
      final button = find.bySemanticsLabel('Síntese clínica');
      expect(t.getSize(button).shortestSide, greaterThanOrEqualTo(48));
      await t.tap(button);
      await settle(t);
      expect(
          find.text('destino /psychologist/patients/pac-1/mental-map/summary'),
          findsOneWidget);
      h.dispose();
    });

    testWidgets('paciente: o "i" mostra o mesmo aviso; sem Síntese',
        (t) async {
      final h = t.ensureSemantics();
      await pumpTree(t, patient: true);
      expect(find.bySemanticsLabel('Síntese clínica'), findsNothing);
      expect(find.text(_disclaimer), findsNothing);
      final button = find.bySemanticsLabel('Visão integrada');
      expect(t.getSize(button).shortestSide, greaterThanOrEqualTo(48));
      await t.tap(button);
      await settle(t);
      expect(find.byType(MentalMapDisclaimerBanner), findsOneWidget);
      expect(find.text(_disclaimer), findsOneWidget);
      h.dispose();
    });
  });

  group('recorte da paciente', () {
    test('a árvore não tem nota, observação ou sensível; o centro não tem '
        'demandas, objetivos ou check-in', () {
      final view = PatientMentalMapView.from(treeData());
      expect(view.center.activeProblemsLabel, isEmpty);
      expect(view.center.activeGoalsLabel, isEmpty);
      expect(view.center.lastCheckInLabel, isEmpty);
      void visit(MentalMapTreeNode n) {
        expect(n.rating, isNull, reason: n.id);
        expect(n.note, isNull, reason: n.id);
        expect(n.isSensitive, isFalse, reason: n.id);
        n.children.forEach(visit);
      }

      visit(view.tree);
    });

    testWidgets('a tela da paciente não recebe MentalMapData', (t) async {
      t.view.physicalSize = const Size(412, 915);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final spy = _Spy();
      final view = PatientMentalMapView.from(treeData());
      await t.pumpWidget(ProviderScope(
        overrides: [
          authControllerProvider
              .overrideWith((ref) => FakeMapAuth(mapPatientProfile)),
          myPatientIdProvider.overrideWith((ref) => 'pac-1'),
          // a tela funciona só com o recorte: o dado completo nem é pedido
          patientMentalMapViewProvider
              .overrideWithValue(AsyncValue.data(view)),
          myMentalMapProvider.overrideWith(() => _SpyMyMap(spy)),
        ],
        child: MaterialApp(
            theme: AppTheme.light, home: const PatientMentalMapPage()),
      ));
      await settle(t, 22);
      expect(spy.patient, 0);
      expect(find.byType(MentalMapConstellationStage), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is MapEntryGate<MentalMapData>),
          findsNothing);
      expect(
          find.byWidgetPredicate(
              (w) => w is MapEntryGate<PatientMentalMapView>),
          findsOneWidget);
      final stage = t.widget<MentalMapConstellationStage>(
          find.byType(MentalMapConstellationStage));
      expect(stage.badges, isEmpty);
      expect(stage.tree, same(view.tree));
      expect(stage.center, same(view.center));
    });

    testWidgets('a tela da psicóloga continua com o dado completo (controle)',
        (t) async {
      await pumpTree(t, patient: false);
      expect(find.byWidgetPredicate((w) => w is MapEntryGate<MentalMapData>),
          findsOneWidget);
    });

    testWidgets('paciente: sem selos, formulação, demandas, humor ou ansiedade',
        (t) async {
      await pumpTree(t, patient: true);
      for (final text in [
        'Em construção',
        'questionário(s)',
        'meta(s)',
        'Formulação visual do caso',
        'Núcleo clínico',
        'demandas ativas',
        'objetivos ativos',
        'Humor',
        'Ans.',
        'Paciente Marina',
        'Resumo por módulo',
        'Ver mais conteúdo',
      ]) {
        expect(find.textContaining(text), findsNothing, reason: text);
      }
      expect(find.textContaining('Marina Silveira · '), findsOneWidget);
      expect(find.byType(MentalMapSectionCard), findsNothing);
    });
  });

  group('visão inicial', () {
    for (final patient in [false, true]) {
      final quem = patient ? 'paciente' : 'psicóloga';
      testWidgets('$quem 360 com texto 1,3: título inteiro e sem palavra '
          'quebrada', (t) async {
        await pumpTree(t,
            patient: patient, size: const Size(360, 800), scale: 1.3);
        expectNoSplitWords(t, 'inicial $quem');
        final title = t.renderObject<RenderParagraph>(find.descendant(
            of: find.text('Marina Silveira').first,
            matching: find.byType(RichText)));
        expect(title.didExceedMaxLines, isFalse);
        expect(t.takeException(), isNull);
      });

      testWidgets('$quem: círculo Pendente sem "+"', (t) async {
        await pumpTree(t, patient: patient, data: emptyMapData());
        expect(find.text('+'), findsNothing);
      });
    }

    testWidgets('palavra maior que a caixa: a letra diminui, não quebra',
        (t) async {
      final h = t.ensureSemantics();
      final base = treeData();
      await pumpTree(t,
          patient: false,
          size: const Size(360, 800),
          scale: 1.3,
          data: _withProblem(base, 'Autorresponsabilização excessiva'));
      await t.tap(circle('Demandas'));
      await settle(t);
      expectNoSplitWords(t, 'palavra longa');
      expect(t.takeException(), isNull);
      h.dispose();
    });

    testWidgets('360 com texto 1,3: selos acima do título, sem sobreposição',
        (t) async {
      await pumpTree(t,
          patient: false, size: const Size(360, 800), scale: 1.3);
      final title = t.getRect(find.text('Formulação visual do caso'));
      for (final badge in ['Em construção', '4 questionário(s)', '2 meta(s)']) {
        expect(t.getRect(find.text(badge)).bottom, lessThanOrEqualTo(title.top),
            reason: badge);
      }
    });

    testWidgets('data da aplicação no foco: só para a psicóloga', (t) async {
      for (final patient in [false, true]) {
        final h = t.ensureSemantics();
        await pumpTree(t, patient: patient);
        await t.tap(circle('Esquemas'));
        await settle(t);
        expect(find.text('20/10/2026'),
            patient ? findsNothing : findsOneWidget);
        // só no círculo em foco, não nos ramos
        await t.tap(node('schemas/YSQ_SCHEMA_DEFECTIVENESS_SHAME'));
        await settle(t);
        expect(find.textContaining('20/10/2026'), findsNothing);
        expect(find.textContaining('Origem dos dados'), findsNothing);
        h.dispose();
        await t.pumpWidget(const SizedBox());
      }
    });
  });
}
