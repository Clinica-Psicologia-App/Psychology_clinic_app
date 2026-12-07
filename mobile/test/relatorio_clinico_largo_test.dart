// T4 item 9 · Relatório clínico — só >= 1024 muda. Em 412 a árvore da página
// fica idêntica à linha de base
// (test/fixtures/relatorio_clinico_412_arvore.txt.gz). Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_filex/open_filex.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/clinical_reports/data/clinical_report_repository.dart';
import 'package:terapia_esquema/features/clinical_reports/domain/clinical_report_include_options.dart';
import 'package:terapia_esquema/features/clinical_reports/presentation/clinical_report_options_page.dart';
import 'package:terapia_esquema/features/clinical_reports/providers/clinical_report_providers.dart';
import 'package:terapia_esquema/features/demo/demo_mode.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/shared/widgets/app_scaffold.dart';

import 'psychologist_desktop_fixtures.dart';

class _On extends DemoModeNotifier {
  @override
  bool build() => true;
}

const _id = kDemoPatientId;
const _baseline = 'test/fixtures/relatorio_clinico_412_arvore.txt.gz';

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

/// Repositório falso: registra as opções com que o PDF foi pedido.
class _Repo implements ClinicalReportRepository {
  final pedidos = <ClinicalReportIncludeOptions>[];

  @override
  Future<Uint8List> generatePdf({
    required String patientId,
    required ClinicalReportIncludeOptions include,
  }) async {
    pedidos.add(include);
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<File> savePdfToTemp(
          {required Uint8List bytes, required String patientId}) async =>
      File('relatorio-ficticio.pdf');

  @override
  Future<OpenResult> openPdfFile(File file) async =>
      OpenResult(type: ResultType.done);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

String _arvore(WidgetTester t) {
  final b = StringBuffer();
  void visita(Element e, int nivel) {
    final w = e.widget;
    final texto = w is Text ? ' "${w.data ?? w.textSpan?.toPlainText()}"' : '';
    b.writeln('${'  ' * nivel}${w.runtimeType}$texto');
    e.visitChildren((c) => visita(c, nivel + 1));
  }

  visita(t.element(find.byType(AppCanopyScaffold).first), 0);
  return b.toString();
}

Future<void> _abre(WidgetTester t, Size size, {_Repo? repo}) async {
  final erros = capturaErros();
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_home_psicologo': true,
  });
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await t.pumpWidget(psiApp(
    psiRouter('/psychologist/patients/$_id',
        ficha: (_, s) => const ClinicalReportOptionsPage(
            role: ProfileRole.psychologist, patientId: _id)),
    completion: {_id: psiCompletion['p3']!},
    overrides: [
      demoModeProvider.overrideWith(_On.new),
      if (repo != null)
        clinicalReportRepositoryProvider.overrideWithValue(repo),
    ],
  ));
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
    final b = StringBuffer();
    await _abre(t, const Size(412, 1800));
    b.writeln('=== padrão');
    b.write(_arvore(t));
    await t.tap(find.text('Genograma'));
    await t.pump(const Duration(milliseconds: 300));
    b.writeln('=== sem genograma');
    b.write(_arvore(t));
    final atual = b.toString();
    if (Platform.environment['GERAR_BASE'] == '1') {
      File(_baseline).writeAsBytesSync(gzip.encode(utf8.encode(atual)));
      return;
    }
    final base = utf8.decode(gzip.decode(File(_baseline).readAsBytesSync()));
    expect(atual, base);
  });

  for (final largura in const [1024.0, 1280.0, 1440.0]) {
    testWidgets(
        '${largura.toInt()}: 2 colunas, chave junto do nome, painel com Gerar PDF',
        (t) async {
      await _abre(t, Size(largura, 700));
      expect(find.byKey(const Key('relatorio_wide_layout')), findsOneWidget);
      final titulos = [
        'Questionários (YSQ / YAMI)',
        'Mapa mental resumido',
        'Objetivos da terapia',
        'Problemas',
        'Check-ins',
        'Monitor diário',
        'Linha do tempo',
        'Genograma',
      ];
      final esquerdas = <double>{};
      for (final nome in titulos) {
        final tile = find.ancestor(
            of: find.text(nome), matching: find.byType(SwitchListTile));
        expect(tile, findsOneWidget, reason: nome);
        final chave = find.descendant(of: tile, matching: find.byType(Switch));
        // A chave fica no mesmo cartão do nome (nunca numa coluna à parte).
        final cartao = t.getRect(tile);
        expect(cartao.contains(t.getCenter(chave)), isTrue, reason: nome);
        expect(cartao.contains(t.getCenter(find.text(nome))), isTrue,
            reason: nome);
        expect(cartao.width, lessThan(560), reason: 'cartão estreito: $nome');
        esquerdas.add(t.getRect(tile).left);
      }
      expect(esquerdas.length, 2, reason: 'duas colunas');
      final painel = t.getRect(find.byKey(const Key('relatorio_painel')));
      final modulos = t.getRect(find.byKey(const Key('relatorio_modulos')));
      expect(painel.left, greaterThan(modulos.right));
      expect(find.text('Gerar PDF'), findsOneWidget);
      expect(t.getRect(find.byKey(const Key('relatorio_gerar'))).bottom,
          lessThan(700));
    });
  }

  testWidgets('1280: Gerar PDF continua à vista depois de rolar ao fim',
      (t) async {
    await _abre(t, const Size(1280, 420));
    final antes = t.getRect(find.byKey(const Key('relatorio_gerar')));
    await t.drag(
        find.byKey(const Key('relatorio_modulos')), const Offset(0, -2000));
    await t.pump(const Duration(milliseconds: 300));
    final depois = t.getRect(find.byKey(const Key('relatorio_gerar')));
    expect(depois, antes);
    expect(depois.bottom, lessThanOrEqualTo(420));
    expect(find.text('Gerar PDF'), findsOneWidget);
  });

  testWidgets('1280: a chave alterna o mesmo estado e o PDF sai com ele',
      (t) async {
    final repo = _Repo();
    await _abre(t, const Size(1280, 900), repo: repo);
    expect(find.text('8 de 8 seções'), findsOneWidget);
    await t.tap(find.byType(Switch).last);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('7 de 8 seções'), findsOneWidget);
    expect(find.text('7 de 8 seções selecionadas'), findsOneWidget);
    await t.tap(find.text('Gerar PDF'));
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 300));
    expect(repo.pedidos, hasLength(1));
    expect(repo.pedidos.single.genogram, isFalse);
    expect(repo.pedidos.single.questionnaires, isTrue);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets(
      '412: continua uma coluna só, com Gerar PDF no cabeçalho da página',
      (t) async {
    await _abre(t, const Size(412, 1800));
    expect(find.byKey(const Key('relatorio_wide_layout')), findsNothing);
    expect(find.text('Gerar PDF'), findsOneWidget);
  });
}
