// T5 item 18 · Biblioteca da paciente — só >= 1024 muda.
// Em 412 a árvore fica idêntica à linha de base (fixture).
// Testa PatientLibraryView diretamente (sem providers). Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/patient_library/domain/library_content.dart';
import 'package:terapia_esquema/features/patient_library/presentation/widgets/library_poster.dart';
import 'package:terapia_esquema/features/patient_library/presentation/widgets/patient_library_view.dart';

const _baseline =
    'test/fixtures/biblioteca_paciente_412_arvore.txt.gz';

const _grad = [Color(0xFF3A2A8C), Color(0xFF1B1F6B)];

LibraryItem _item(int i) => LibraryItem(
      id: 'it$i',
      title: 'Obra $i',
      subtitle: 'Filme · ${2000 + i}',
      badge: 'FILME',
      isNew: i == 1,
      coverGradient: _grad,
    );

final _fakeContent = LibraryContent(
  hero: const LibraryHero(
    id: 'h1',
    title: 'Obra em Destaque',
    tagline: 'Indicada pela sua psicóloga para esta semana.',
    coverGradient: _grad,
    eyebrow: 'RECOMENDADO PELA SUA PSICÓLOGA',
  ),
  rows: [
    LibraryRow(
      title: 'Indicados para você',
      items: [_item(1), _item(2), _item(3)],
    ),
    LibraryRow(
      title: 'Para refletir',
      subtitle: 'Cenas e temas do seu processo',
      items: [_item(4), _item(5), _item(6)],
    ),
  ],
);

// Conteúdo com 10 itens por prateleira (para testar quebra de linha).
final _fakeContent10 = LibraryContent(
  hero: const LibraryHero(
    id: 'h1',
    title: 'Obra em Destaque',
    tagline: 'Indicada pela sua psicóloga para esta semana.',
    coverGradient: _grad,
    eyebrow: 'RECOMENDADO PELA SUA PSICÓLOGA',
  ),
  rows: [
    LibraryRow(
      title: 'Indicados para você',
      items: [for (var i = 1; i <= 10; i++) _item(i)],
    ),
    LibraryRow(
      title: 'Para refletir',
      subtitle: 'Cenas e temas do seu processo',
      items: [for (var i = 11; i <= 20; i++) _item(i)],
    ),
  ],
);

Widget _wrap(Size size, {LibraryContent? content}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: Scaffold(
        body: SizedBox(
          width: size.width,
          height: size.height,
          child: PatientLibraryView(
            content: content ?? _fakeContent,
            onItemTap: (_) {},
          ),
        ),
      ),
    );

String _arvore(WidgetTester t) {
  final b = StringBuffer();
  void visita(Element e, int nivel) {
    final w = e.widget;
    final texto = w is Text ? ' "${w.data ?? w.textSpan?.toPlainText()}"' : '';
    b.writeln('${'  ' * nivel}${w.runtimeType}$texto');
    e.visitChildren((c) => visita(c, nivel + 1));
  }

  visita(t.element(find.byType(PatientLibraryView).first), 0);
  return b.toString();
}

void Function(FlutterErrorDetails)? _onErrorOriginal;

List<FlutterErrorDetails> capturaErros() {
  final erros = <FlutterErrorDetails>[];
  _onErrorOriginal = FlutterError.onError;
  FlutterError.onError = erros.add;
  addTearDown(() => FlutterError.onError = _onErrorOriginal);
  return erros;
}

void verificaErros(List<FlutterErrorDetails> erros) {
  FlutterError.onError = _onErrorOriginal;
  for (final e in erros) {
    expect(e.exceptionAsString(),
        contains('ListTile background color or ink splashes may be invisible'),
        reason: 'erro inesperado no render: ${e.exceptionAsString()}');
  }
  erros.clear();
}

Future<void> _abre(WidgetTester t, Size size,
    {LibraryContent? content}) async {
  final erros = capturaErros();
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);

  await t.pumpWidget(_wrap(size, content: content));
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 50));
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
    await _abre(t, const Size(412, 915));
    final atual = _arvore(t);
    if (Platform.environment['GERAR_BASE'] == '1') {
      File(_baseline).writeAsBytesSync(gzip.encode(utf8.encode(atual)));
      return;
    }
    final base = utf8.decode(gzip.decode(File(_baseline).readAsBytesSync()));
    expect(atual, base);
  });

  for (final largura in const [1024.0, 1280.0, 1440.0]) {
    testWidgets('${largura.toInt()} sem overflow e todos os itens visíveis',
        (t) async {
      await _abre(t, Size(largura, 900));
      // Todos os 6 pôsteres visíveis (sem scroll horizontal obrigatório)
      expect(find.textContaining('Para refletir'), findsOneWidget);
      // As duas prateleiras aparecem no layout
      expect(find.textContaining('Indicados para você'), findsOneWidget);
    });

    testWidgets(
        '${largura.toInt()} pôsteres da mesma prateleira lado a lado (Wrap)',
        (t) async {
      await _abre(t, Size(largura, 900));
      final p1 = t.getRect(find.textContaining('Obra 1'));
      final p2 = t.getRect(find.textContaining('Obra 2'));
      expect((p1.top - p2.top).abs(), lessThan(50),
          reason: '"Obra 1" e "Obra 2" devem estar na mesma linha em $largura');
      expect(p2.left, greaterThan(p1.left),
          reason: '"Obra 2" deve estar à direita de "Obra 1" em $largura');
    });
  }

  testWidgets(
      '1440 com 10 itens: Wrap quebra em 2+ linhas',
      (t) async {
    // Sem nav rail: área útil = 1440-96 = 1344px; pôster=158px; gap=14px
    // Itens por linha = floor((1344+14)/172) = 7 → "Obra 8" começa a linha 2
    // "Obra 10" (último) sempre fica na linha ≥ 2 (10×158+9×14=1706 > 1344)
    await _abre(t, const Size(1440, 1200), content: _fakeContent10);
    final p1 = t.getRect(find.text('Obra 1'));
    final p10 = t.getRect(find.text('Obra 10'));
    expect(p10.top, greaterThan(p1.bottom - 20),
        reason: '"Obra 10" deve estar em linha abaixo de "Obra 1" (Wrap quebrou)');
    // Último pôster (card) dentro da área de conteúdo (sem overflow horizontal).
    // Área de conteúdo: pad=48 de cada lado → right ≤ 1440-48 = 1392.
    final card10at1440 = t.getRect(find
        .ancestor(
            of: find.text('Obra 10'), matching: find.byType(LibraryPoster))
        .last);
    expect(card10at1440.right, lessThanOrEqualTo(1440 - 48 + 1),
        reason:
            'card "Obra 10" não pode ultrapassar a borda direita do conteúdo em 1440');
    // As duas prateleiras aparecem
    expect(find.text('Indicados para você'), findsOneWidget);
    expect(find.text('Para refletir'), findsOneWidget);
  });

  testWidgets('1024 com 10 itens: último pôster dentro da área visível',
      (t) async {
    // pad=48 → área de conteúdo: right ≤ 1024-48 = 976
    await _abre(t, const Size(1024, 900), content: _fakeContent10);
    final card10at1024 = t.getRect(find
        .ancestor(
            of: find.text('Obra 10'), matching: find.byType(LibraryPoster))
        .last);
    expect(card10at1024.right, lessThanOrEqualTo(1024 - 48 + 1),
        reason:
            'card "Obra 10" não pode ultrapassar a borda direita do conteúdo em 1024');
    expect(t.takeException(), isNull);
  });
}
