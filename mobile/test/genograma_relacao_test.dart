// Genograma — "Relação com o paciente" em mini árvore (clareza). Dados FICTÍCIOS.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_person.dart';
import 'package:terapia_esquema/features/genogram/presentation/genogram_person_form_page.dart';
import 'package:terapia_esquema/features/genogram/presentation/widgets/relation_tree_picker.dart';
import 'package:terapia_esquema/features/genogram/providers/genogram_providers.dart';
import 'package:terapia_esquema/features/life_story/domain/life_story_enums.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

GenogramPerson _person(String rel, {bool sensitive = false}) =>
    GenogramPerson.fromJson({
      'id': 'p1',
      'clinic_id': 'c1',
      'patient_id': 'pat-1',
      'created_by': 'psi',
      'full_name': 'Beatriz Amostra',
      'relationship_to_patient': rel,
      'is_deceased': false,
      'is_sensitive': sensitive,
      'created_at': '2026-12-06T00:00:00Z',
      'updated_at': '2026-12-06T00:00:00Z',
    });

Finder _node(RelationshipRole r) => find.byKey(Key('relation_node_${r.key}'));

class _Host extends StatefulWidget {
  const _Host({super.key, this.initial, this.scale = 1.0});
  final RelationshipRole? initial;
  final double scale;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late RelationshipRole? sel = widget.initial;
  @override
  Widget build(BuildContext context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(widget.scale)),
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'Poppins'),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: RelationTreePicker(
                selected: sel,
                patientName: 'Marina Exemplo',
                onChanged: (r) => setState(() => sel = r),
              ),
            ),
          ),
        ),
      );
}

void main() {
  // A fonte real do app: com a fonte de teste (largura fixa) os rótulos mentem.
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  group('árvore', () {
    testWidgets('escolher mostra "Irmã de Marina"; tocar de novo desmarca',
        (t) async {
      t.view.physicalSize = const Size(412, 1400);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(const _Host());
      expect(find.text('Toque num lugar da árvore para escolher o vínculo.'),
          findsOneWidget);
      await t.tap(_node(RelationshipRole.sister));
      await t.pumpAndSettle();
      expect(find.text('Irmã de Marina'), findsOneWidget);
      expect(find.text('Irmãos'), findsWidgets);
      await t.tap(_node(RelationshipRole.sister));
      await t.pumpAndSettle();
      expect(find.text('Irmã de Marina'), findsNothing);
      expect(find.text('Toque num lugar da árvore para escolher o vínculo.'),
          findsOneWidget);
    });

    testWidgets('trocar de vínculo e "Outra relação com Marina"', (t) async {
      t.view.physicalSize = const Size(412, 1400);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(const _Host(initial: RelationshipRole.mother));
      expect(find.text('Mãe de Marina'), findsOneWidget);
      await t.tap(_node(RelationshipRole.grandfather));
      await t.pumpAndSettle();
      expect(find.text('Avô de Marina'), findsOneWidget);
      await t.tap(_node(RelationshipRole.other));
      await t.pumpAndSettle();
      expect(find.text('Outra relação com Marina'), findsOneWidget);
    });

    testWidgets('os 18 vínculos de hoje existem na árvore e na lista',
        (t) async {
      t.view.physicalSize = const Size(412, 1800);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(const _Host());
      for (final r in RelationshipRole.values) {
        expect(_node(r), findsOneWidget, reason: r.key);
      }
      await t.tap(find.byKey(const Key('relation_list_toggle')));
      await t.pumpAndSettle();
      for (final r in RelationshipRole.values) {
        expect(find.byKey(Key('relation_list_${r.key}')), findsOneWidget,
            reason: r.key);
      }
    });

    testWidgets('a lista faz a mesma escolha (e desmarca)', (t) async {
      t.view.physicalSize = const Size(412, 1800);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(const _Host());
      await t.tap(find.byKey(const Key('relation_list_toggle')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('relation_list_aunt')));
      await t.pumpAndSettle();
      expect(find.text('Tia de Marina'), findsOneWidget);
      await t.tap(find.byKey(const Key('relation_list_aunt')));
      await t.pumpAndSettle();
      expect(find.text('Tia de Marina'), findsNothing);
    });

    testWidgets('reduzir movimento: escolhe sem animar', (t) async {
      t.view.physicalSize = const Size(412, 1400);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await t.pumpWidget(const _Host());
      await t.tap(_node(RelationshipRole.brother));
      await t.pump();
      expect(find.text('Irmão de Marina'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets(
          '360 com texto $scale: rótulos >= 12 px, sem encolher, sem encostar',
          (t) async {
        t.view.physicalSize = const Size(360, 1600);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);
        await t.pumpWidget(
            _Host(scale: scale, initial: RelationshipRole.stepmother));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        final tree = find.byKey(const Key('relation_tree'));
        // Nada de FittedBox encolhendo o texto da árvore.
        expect(find.descendant(of: tree, matching: find.byType(FittedBox)),
            findsNothing);
        // Todo rótulo: tamanho final (com a letra do aparelho) >= 12 px.
        final labels = find.descendant(
            of: tree,
            matching: find.byWidgetPredicate((w) =>
                w.key is ValueKey<String> &&
                (w.key as ValueKey<String>)
                    .value
                    .startsWith('relation_tree_label')));
        expect(labels, findsWidgets);
        for (final e in labels.evaluate()) {
          final text = e.widget as Text;
          final size = text.style!.fontSize! * scale;
          expect(size, greaterThanOrEqualTo(12), reason: '${text.data}');
          final box = e.renderObject as RenderBox;
          expect(box.size.height, greaterThanOrEqualTo(12));
        }
        // Madrasta e Padrasto: os rótulos não se encostam.
        final a = t.getRect(find.descendant(
            of: _node(RelationshipRole.stepmother),
            matching: find.text('Madrasta')));
        final b = t.getRect(find.descendant(
            of: _node(RelationshipRole.stepfather),
            matching: find.text('Padrasto')));
        expect(a.right, lessThan(b.left));
        // Todo nó tem alvo de toque de pelo menos 48 px.
        for (final r in RelationshipRole.values) {
          final size = t.getSize(_node(r));
          expect(size.width, greaterThanOrEqualTo(48), reason: r.key);
          expect(size.height, greaterThanOrEqualTo(48), reason: r.key);
        }
      });
    }

    testWidgets('360: a árvore rola; sem escolha abre com a paciente no meio',
        (t) async {
      t.view.physicalSize = const Size(360, 1600);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(const _Host());
      await t.pumpAndSettle();
      final scroll = find.byKey(const Key('relation_tree_scroll'));
      expect(scroll, findsOneWidget);
      final view = t.getRect(scroll);
      final patient = t.getCenter(find.text('ME'));
      expect((patient.dx - view.center.dx).abs(), lessThan(40));
      // E dá para chegar às bordas: arrastar muda a posição.
      final before = t.getTopLeft(_node(RelationshipRole.stepfather)).dx;
      await t.drag(scroll, const Offset(120, 0));
      await t.pumpAndSettle();
      expect(t.getTopLeft(_node(RelationshipRole.stepfather)).dx,
          greaterThan(before));
      expect(t.takeException(), isNull);
    });

    testWidgets('360: abre com a paciente INTEIRA à vista (círculo e nome)',
        (t) async {
      for (final initial in [
        null,
        RelationshipRole.sister,
        RelationshipRole.grandmother
      ]) {
        t.view.physicalSize = const Size(360, 1600);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);
        await t.pumpWidget(_Host(initial: initial));
        await t.pumpAndSettle();
        final view = t.getRect(find.byKey(const Key('relation_tree_scroll')));
        for (final f in [
          find.text('ME'),
          find.text('Marina'),
          find.text('paciente')
        ]) {
          final r = t.getRect(f);
          expect(r.left, greaterThanOrEqualTo(view.left), reason: '$initial');
          expect(r.right, lessThanOrEqualTo(view.right), reason: '$initial');
        }
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('dica de rolagem só aparece quando a árvore rola', (t) async {
      t.view.physicalSize = const Size(360, 1600);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(const _Host());
      await t.pumpAndSettle();
      expect(find.text('Deslize para os lados para ver toda a família.'),
          findsOneWidget);
      // Tela larga: cabe inteira, sem rolagem e sem dica.
      t.view.physicalSize = const Size(900, 1600);
      await t.pumpWidget(const _Host(key: ValueKey('largo')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('relation_tree_scroll')), findsNothing);
      expect(find.text('Deslize para os lados para ver toda a família.'),
          findsNothing);
    });

    testWidgets('bordas esmaecem onde há mais conteúdo e somem no fim',
        (t) async {
      t.view.physicalSize = const Size(360, 1600);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(const _Host());
      await t.pumpAndSettle();
      final left = find.byKey(const Key('relation_fade_left'));
      final right = find.byKey(const Key('relation_fade_right'));
      final scroll = find.byKey(const Key('relation_tree_scroll'));
      // Aberta no meio: tem conteúdo dos dois lados.
      expect(left, findsOneWidget);
      expect(right, findsOneWidget);
      // No começo: some a borda esquerda.
      await t.drag(scroll, const Offset(2000, 0));
      await t.pumpAndSettle();
      expect(left, findsNothing);
      expect(right, findsOneWidget);
      // No fim: some a direita.
      await t.drag(scroll, const Offset(-4000, 0));
      await t.pumpAndSettle();
      expect(right, findsNothing);
      expect(left, findsOneWidget);
    });

    testWidgets('chips da lista têm alvo de pelo menos 48 px', (t) async {
      t.view.physicalSize = const Size(360, 2400);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(const _Host(scale: 1.3));
      await t.tap(find.byKey(const Key('relation_list_toggle')));
      await t.pumpAndSettle();
      for (final r in RelationshipRole.values) {
        final size = t.getSize(find.byKey(Key('relation_list_${r.key}')));
        expect(size.height, greaterThanOrEqualTo(48), reason: r.key);
        expect(size.width, greaterThanOrEqualTo(48), reason: r.key);
      }
      expect(t.takeException(), isNull);
    });
  });

  group('formulário (psicóloga)', () {
    Future<void> abrir(WidgetTester t,
        {GenogramPerson? person, Size size = const Size(412, 2600)}) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
          if (person != null)
            genogramPersonDetailProvider
                .overrideWith((ref, id) async => person),
          patientDetailProvider.overrideWith((ref, id) async =>
              const Patient(id: 'pat-1', fullName: 'Marina Exemplo')),
        ],
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'Poppins'),
          home: GenogramPersonFormPage(
            role: ProfileRole.psychologist,
            patientId: 'pat-1',
            personId: person == null ? null : 'p1',
          ),
        ),
      ));
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('editar: abre com o vínculo atual aceso', (t) async {
      await abrir(t, person: _person('sister'));
      expect(find.text('Irmã de Marina'), findsOneWidget);
      expect(find.text('Relação com o paciente'), findsOneWidget);
      // Opcional: sem asterisco.
      expect(find.text('Relação com o paciente *'), findsNothing);
    });

    testWidgets('nova pessoa: escolher e desmarcar na tela real', (t) async {
      await abrir(t);
      expect(find.text('Quem é'), findsOneWidget);
      expect(find.text('Saúde'), findsOneWidget);
      await t.tap(_node(RelationshipRole.father));
      await t.pumpAndSettle();
      expect(find.text('Pai de Marina'), findsOneWidget);
      await t.tap(_node(RelationshipRole.father));
      await t.pumpAndSettle();
      expect(find.text('Pai de Marina'), findsNothing);
    });

    testWidgets('o selo do topo muda com "Conteúdo sensível"', (t) async {
      await abrir(t, person: _person('mother'));
      expect(find.text('A paciente vê'), findsOneWidget);
      expect(find.text('A paciente vê esta pessoa no genograma dela.'),
          findsOneWidget);
      await t.ensureVisible(find.text('Conteúdo sensível'));
      await t.tap(find.text('Conteúdo sensível'));
      await t.pumpAndSettle();
      expect(find.text('Só você vê esta pessoa.'), findsOneWidget);
      expect(find.text('A paciente vê'), findsNothing);
      // As observações clínicas seguem com o selo "Só você vê".
      expect(find.text('Só você vê'), findsWidgets);
    });

    testWidgets('web 1280: duas colunas, sem estouro', (t) async {
      await abrir(t, person: _person('sister'), size: const Size(1280, 1000));
      expect(t.takeException(), isNull);
      final tree = t.getTopLeft(_node(RelationshipRole.sister)).dx;
      final nome = t.getTopLeft(find.text('Nome completo *')).dx;
      expect(nome, greaterThan(tree));
    });
  });
}
