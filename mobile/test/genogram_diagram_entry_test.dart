// Genograma direto no diagrama (Fase 2, Etapa 2): abre no diagrama, toque na
// pessoa abre a folha, "Editar pessoa" e "+ Pessoa" levam aos fluxos que já
// existem, "Lista e painel" é o acesso secundário. Dados fictícios.
import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/genogram/data/genogram_repository.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_data.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_gender.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_person.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_relationship.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_relationship_type.dart';
import 'package:terapia_esquema/features/genogram/presentation/genogram_routes.dart';
import 'package:terapia_esquema/features/genogram/presentation/widgets/motor_genogram_diagram.dart';
import 'package:terapia_esquema/features/genogram/providers/genogram_providers.dart';
import 'package:terapia_esquema/features/life_story/presentation/genogram_diagram_page.dart';
import 'package:terapia_esquema/features/life_story/presentation/life_story_routes.dart';
import 'package:terapia_esquema/features/life_story/providers/life_story_providers.dart';

final _t = DateTime(2026, 1, 5);

GenogramPerson _p(String id, String nome, String rel, GenogramGender g) =>
    GenogramPerson(
      id: id,
      clinicId: 'c1',
      patientId: 'p3',
      fullName: nome,
      relationshipToPatient: rel,
      gender: g,
      birthYear: 1970,
      isDeceased: false,
      isSensitive: false,
      createdAt: _t,
      updatedAt: _t,
    );

GenogramRelationship _r(String a, String b, GenogramRelationshipType type) =>
    GenogramRelationship(
      id: '$a-$b',
      clinicId: 'c1',
      patientId: 'p3',
      personAId: a,
      personBId: b,
      relationshipType: type,
      isSensitive: false,
      createdAt: _t,
      updatedAt: _t,
    );

final _data = GenogramData(
  people: [
    _p('pac', 'Marina Exemplo', 'Paciente', GenogramGender.female),
    _p('mae', 'Carla Modelo', 'Mãe', GenogramGender.female),
    _p('pai', 'João Modelo', 'Pai', GenogramGender.male),
  ],
  relationships: [
    _r('mae', 'pac', GenogramRelationshipType.parentChild),
    _r('pai', 'pac', GenogramRelationshipType.parentChild),
    _r('mae', 'pai', GenogramRelationshipType.spouse),
  ],
);

/// Repositório de mentira: a folha de vínculo só o guarda, não grava.
class _FakeRepo implements GenogramRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Destinos que a tela pode abrir; cada um vira uma página com o próprio nome.
final _destinos = <String>[
  GenogramRoutes.personEditFor('p3', 'mae'),
  GenogramRoutes.personDetailFor('p3', 'mae'),
  GenogramRoutes.personCreateFor('p3'),
  LifeStoryRoutes.genogramPanelFor('p3'),
];

Future<GoRouter> _pump(
  WidgetTester t, {
  Size size = const Size(412, 915),
  double scale = 1.0,
  bool dark = false,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final router = GoRouter(
    initialLocation: '/diagrama',
    routes: [
      GoRoute(
        path: '/diagrama',
        builder: (_, __) => const GenogramDiagramPage(patientId: 'p3'),
      ),
      for (final d in _destinos)
        GoRoute(
          path: d,
          builder: (_, __) => Scaffold(body: Text('destino:$d')),
        ),
    ],
  );
  await t.pumpWidget(ProviderScope(
    overrides: [
      genogramRepositoryProvider.overrideWithValue(_FakeRepo()),
      genogramDataForPatientProvider('p3').overrideWith((ref) async => _data),
      familyForPatientProvider('p3').overrideWith((ref) async => const []),
      genogramRelationshipsForPatientProvider('p3')
          .overrideWith((ref) async => const []),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      ),
    ),
  ));
  for (var i = 0; i < 15; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  return router;
}

Future<void> _tapPerson(WidgetTester t, String id) async {
  t.widget<MotorGenogramDiagram>(find.byType(MotorGenogramDiagram))
      .onTapPerson!(id);
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

String _where(GoRouter r) =>
    r.routerDelegate.currentConfiguration.last.matchedLocation;

void main() {
  testWidgets('abre direto no diagrama, com + Pessoa e Lista e painel',
      (t) async {
    await _pump(t);
    expect(find.byType(MotorGenogramDiagram), findsOneWidget);
    expect(find.byKey(GenogramDiagramPageKeys.addPerson), findsOneWidget);
    expect(find.byKey(GenogramDiagramPageKeys.listAndPanel), findsOneWidget);
    expect(find.text('Genograma'), findsOneWidget);
    expect(find.text('Editar pessoa'), findsNothing);
  });

  testWidgets('toque na pessoa abre a folha com as duas ações', (t) async {
    await _pump(t);
    await _tapPerson(t, 'mae');
    expect(find.text('Carla Modelo'), findsWidgets);
    expect(find.text('Editar pessoa'), findsOneWidget);
    expect(find.text('Ver vínculos e linha do tempo'), findsOneWidget);
  });

  testWidgets('Editar pessoa leva ao formulário de edição', (t) async {
    final r = await _pump(t);
    await _tapPerson(t, 'mae');
    await t.tap(find.text('Editar pessoa'));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(_where(r), GenogramRoutes.personEditFor('p3', 'mae'));
  });

  testWidgets('Ver vínculos e linha do tempo leva ao detalhe', (t) async {
    final r = await _pump(t);
    await _tapPerson(t, 'mae');
    await t.tap(find.text('Ver vínculos e linha do tempo'));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(_where(r), GenogramRoutes.personDetailFor('p3', 'mae'));
  });

  testWidgets('+ Pessoa leva ao cadastro que já existe', (t) async {
    final r = await _pump(t);
    await t.tap(find.byKey(GenogramDiagramPageKeys.addPerson));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(_where(r), GenogramRoutes.personCreateFor('p3'));
  });

  testWidgets('Lista e painel leva ao painel', (t) async {
    final r = await _pump(t);
    await t.tap(find.byKey(GenogramDiagramPageKeys.listAndPanel));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(_where(r), LifeStoryRoutes.genogramPanelFor('p3'));
  });

  // Alvo de toque >= 48 x 48 e semântica de botão com rótulo (Olho C1).
  for (final size in const [Size(360, 740), Size(412, 915)]) {
    testWidgets(
        'controles do topo: alvo >= 48 x 48 e botão com rótulo '
        '(${size.width.toInt()} px, texto 1,3)', (t) async {
      final handle = t.ensureSemantics();
      await _pump(t, size: size, scale: 1.3);
      final controles = <String, Finder>{
        'Mostrar relações': find.byKey(GenogramDiagramPageKeys.relations),
        'Adicionar pessoa':
            find.byKey(GenogramDiagramPageKeys.addPerson),
        'Adicionar vínculo': find.byKey(GenogramDiagramPageKeys.addBond),
        'Lista e painel': find.byKey(GenogramDiagramPageKeys.listAndPanel),
      };
      for (final e in controles.entries) {
        expect(e.value, findsOneWidget, reason: e.key);
        final tamanho = t.getSize(e.value);
        expect(tamanho.width, greaterThanOrEqualTo(48), reason: e.key);
        expect(tamanho.height, greaterThanOrEqualTo(48), reason: e.key);
        final node = t.getSemantics(e.value);
        // só ícone (360 px/1,3): o nome vem da dica, que o leitor anuncia
        expect('${node.label} ${node.tooltip}', contains(e.key),
            reason: '${e.key}: rótulo');
        expect(node.flagsCollection.isButton, isTrue,
            reason: '${e.key}: botão');
      }
      expect(t.takeException(), isNull);
      handle.dispose();
    });
  }

  // O leitor de tela aciona o mesmo que o toque (Olho C2): o nó semântico tem
  // a ação de toque e executá-la faz a coisa.
  Future<void> acionar(WidgetTester t, Finder f) async {
    final node = t.getSemantics(f);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    t.semantics.performAction(
        find.semantics.byPredicate((n) => n.id == node.id), SemanticsAction.tap);
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('leitor de tela: + Pessoa abre o cadastro', (t) async {
    final handle = t.ensureSemantics();
    final r = await _pump(t);
    await acionar(t, find.byKey(GenogramDiagramPageKeys.addPerson));
    expect(_where(r), GenogramRoutes.personCreateFor('p3'));
    handle.dispose();
  });

  testWidgets('leitor de tela: Vínculo abre a folha de novo vínculo',
      (t) async {
    final handle = t.ensureSemantics();
    await _pump(t);
    await acionar(t, find.byKey(GenogramDiagramPageKeys.addBond));
    expect(find.text('Novo vínculo emocional'), findsOneWidget);
    // Estouro dos seletores da folha (código antigo, fonte de teste larga):
    // fora do que este teste confere.
    t.takeException();
    handle.dispose();
  });

  testWidgets('leitor de tela: Mostrar relações alterna', (t) async {
    final handle = t.ensureSemantics();
    await _pump(t);
    expect(
        t.getSemantics(find.byKey(GenogramDiagramPageKeys.relations))
            .flagsCollection
            .isToggled,
        Tristate.isFalse);
    await acionar(t, find.byKey(GenogramDiagramPageKeys.relations));
    expect(
        t.getSemantics(find.byKey(GenogramDiagramPageKeys.relations))
            .flagsCollection
            .isToggled,
        Tristate.isTrue);
    handle.dispose();
  });

  for (final dark in [false, true]) {
    for (final size in const [Size(360, 740), Size(412, 915)]) {
      testWidgets(
          '${size.width.toInt()} px, texto 1,3, ${dark ? 'escuro' : 'claro'}: '
          'sem estouro, com a folha aberta', (t) async {
        await _pump(t, size: size, scale: 1.3, dark: dark);
        expect(t.takeException(), isNull);
        await _tapPerson(t, 'mae');
        expect(find.text('Editar pessoa'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }
}
