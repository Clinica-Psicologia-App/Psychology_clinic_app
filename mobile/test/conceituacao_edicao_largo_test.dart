// T4 item 1 · Conceitualização (edição) — só >= 1024 muda. Em 412 a árvore da
// página fica idêntica à linha de base
// (test/fixtures/conceituacao_edicao_412_arvore.txt.gz). Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:terapia_esquema/features/mental_map/data/case_conceptualization_repository.dart';
import 'package:terapia_esquema/features/mental_map/domain/case_conceptualization.dart';
import 'package:terapia_esquema/features/mental_map/presentation/case_conceptualization_edit_page.dart';
import 'package:terapia_esquema/features/mental_map/providers/case_conceptualization_providers.dart';
import 'package:terapia_esquema/features/personality_assessment/providers/personality_assessment_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

const _id = 'p1';
const _baseline = 'test/fixtures/conceituacao_edicao_412_arvore.txt.gz';

/// Só o aviso conhecido e anterior a esta tarefa ("ListTile dentro de
/// DecoratedBox", casado pela mensagem) é tolerado; qualquer outro erro do
/// framework (RenderFlex overflow etc.) faz o teste falhar.
void Function(FlutterErrorDetails)? _onErrorOriginal;

List<FlutterErrorDetails> capturaErros() {
  final erros = <FlutterErrorDetails>[];
  _onErrorOriginal = FlutterError.onError;
  FlutterError.onError = erros.add;
  addTearDown(() => FlutterError.onError = _onErrorOriginal);
  return erros;
}

void verificaErros(List<FlutterErrorDetails> erros) {
  // Volta o tratador do framework: erros posteriores falham o teste normal.
  FlutterError.onError = _onErrorOriginal;
  for (final e in erros) {
    expect(e.exceptionAsString(),
        contains('ListTile background color or ink splashes may be invisible'),
        reason: 'erro inesperado no render: ${e.exceptionAsString()}');
  }
  erros.clear();
}

String _arvore(WidgetTester t) {
  final b = StringBuffer();
  void visita(Element e, int nivel) {
    final w = e.widget;
    final texto = w is Text ? ' "${w.data ?? w.textSpan?.toPlainText()}"' : '';
    b.writeln('${'  ' * nivel}${w.runtimeType}$texto');
    e.visitChildren((c) => visita(c, nivel + 1));
  }

  visita(t.element(find.byType(CaseConceptualizationEditPage)), 0);
  return b.toString();
}

class _Repo implements CaseConceptualizationRepository {
  final salvos = <CaseConceptualization>[];

  @override
  Future<void> save(String patientId, CaseConceptualization data) async {
    salvos.add(data);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _abre(WidgetTester t, Size size,
    {String? focus, _Repo? repo}) async {
  final erros = capturaErros();
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => const SizedBox()),
    GoRoute(
        path: '/edit',
        builder: (_, __) => CaseConceptualizationEditPage(
            role: ProfileRole.psychologist, patientId: _id, focus: focus)),
  ]);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await t.pumpWidget(ProviderScope(
    overrides: [
      caseConceptualizationProvider(_id)
          .overrideWith((ref) async => CaseConceptualization.empty()),
      personalityAssessmentsProvider(_id).overrideWith((ref) async => []),
      if (repo != null)
        caseConceptualizationRepositoryProvider.overrideWithValue(repo),
    ],
    child: MaterialApp.router(
      routerConfig: router,
    ),
  ));
  router.push('/edit');
  for (var i = 0; i < 25; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  verificaErros(erros);
}

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  testWidgets('412: árvore da página idêntica à linha de base', (t) async {
    await _abre(t, const Size(412, 30000));
    final atual = _arvore(t);
    if (Platform.environment['GERAR_BASE'] == '1') {
      File(_baseline).writeAsBytesSync(gzip.encode(utf8.encode(atual)));
      return;
    }
    final base = utf8.decode(gzip.decode(File(_baseline).readAsBytesSync()));
    expect(atual, base);
  });

  for (final largura in const [1024.0, 1280.0, 1440.0]) {
    testWidgets(
        '${largura.toInt()}: índice, formulário e barra Salvar sem estouro',
        (t) async {
      await _abre(t, Size(largura, 900));
      expect(find.byKey(const Key('conceituacao_edicao_wide')), findsOneWidget);
      // Índice com as 19 seções (cabeçalho + itens 1 a 13).
      expect(find.byKey(const Key('conceituacao_indice')), findsOneWidget);
      for (final id in [
        'Cabeçalho do formulário',
        '1',
        '5',
        '7.2',
        '9.4',
        '13'
      ]) {
        expect(
            find.byKey(Key('indice_$id'), skipOffstage: false), findsOneWidget,
            reason: id);
      }
      // Salvar fixo embaixo, fora da área do formulário (não cobre texto).
      final barra =
          t.getRect(find.byKey(const Key('conceituacao_barra_salvar')));
      final form = t.getRect(find.byKey(const Key('conceituacao_formulario')));
      expect(barra.top, greaterThanOrEqualTo(form.bottom - 0.5));
      expect(barra.bottom, closeTo(900, 1));
      expect(find.text('Salvar conceitualização'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('1280: o índice rola até a seção e marca onde está', (t) async {
    await _abre(t, const Size(1280, 900));
    final form = t.getRect(find.byKey(const Key('conceituacao_formulario')));
    await t.tap(find.byKey(const Key('indice_9.4')));
    await t.pumpAndSettle();
    final titulo =
        t.getRect(find.textContaining('9.4 · Modos de enfrentamento').last);
    expect(titulo.top, inInclusiveRange(form.top - 20, form.top + 120));
    final item = t.widget<Semantics>(find
        .descendant(
            of: find.byKey(const Key('indice_9.4')),
            matching: find.byType(Semantics))
        .first);
    expect(item.properties.selected, isTrue);
    final outro = t.widget<Semantics>(find
        .descendant(
            of: find.byKey(const Key('indice_5')),
            matching: find.byType(Semantics))
        .first);
    expect(outro.properties.selected, isFalse);
    // Fim do formulário: marca a última seção.
    await t.ensureVisible(find.byKey(const Key('indice_13'), skipOffstage: false));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('indice_13')));
    await t.pumpAndSettle();
    final ultimo = t.widget<Semantics>(find
        .descendant(
            of: find.byKey(const Key('indice_13')),
            matching: find.byType(Semantics))
        .first);
    expect(ultimo.properties.selected, isTrue);
  });

  testWidgets(
      '1280: rolar sem trocar de seção não reconstrói o índice; trocar atualiza o destaque',
      (t) async {
    await _abre(t, const Size(1280, 900));
    Finder sel(String id) => find.descendant(
        of: find.byKey(Key('indice_$id')), matching: find.byType(Semantics));
    bool marcada(String id) =>
        t.widget<Semantics>(sel(id).first).properties.selected == true;
    final item = find.byKey(const Key('indice_Cabeçalho do formulário'), skipOffstage: false);
    final lista = find.byKey(const Key('conceituacao_formulario'));
    expect(marcada('Cabeçalho do formulário'), isTrue);
    final antes = t.widget(item);
    // Rolagem curta: continua na seção 1 → o índice não é reconstruído.
    await t.drag(lista, const Offset(0, -20));
    await t.pumpAndSettle();
    expect(marcada('Cabeçalho do formulário'), isTrue);
    expect(identical(t.widget(item), antes), isTrue,
        reason: 'índice reconstruído sem troca de seção');
    // Troca de seção: o destaque muda.
    await t.tap(find.byKey(const Key('indice_9.4')));
    await t.pumpAndSettle();
    expect(marcada('9.4'), isTrue);
    expect(marcada('Cabeçalho do formulário'), isFalse);
    expect(identical(t.widget(item), antes), isFalse);
  });

  testWidgets('1280: Salvar usa o mesmo caminho e grava o formulário',
      (t) async {
    final repo = _Repo();
    await _abre(t, const Size(1280, 900), repo: repo);
    await t.tap(find.byKey(const Key('edit_save_wide')));
    await t.pumpAndSettle();
    expect(repo.salvos, hasLength(1));
    expect(repo.salvos.single.unmetNeeds, hasLength(9));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('412: continua sem índice e com o Salvar flutuante', (t) async {
    await _abre(t, const Size(412, 915));
    expect(find.byKey(const Key('conceituacao_edicao_wide')), findsNothing);
    expect(find.byKey(const Key('conceituacao_indice')), findsNothing);
    expect(find.text('Salvar conceitualização'), findsOneWidget);
  });
}
