// T4 item 12 · Infográfico (psicóloga) — só >= 1024 muda. Em 412 a árvore da
// página fica idêntica à linha de base
// (test/fixtures/infografico_412_arvore.txt.gz). Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/patient_infographic/domain/patient_infographic_data.dart';
import 'package:terapia_esquema/features/patient_infographic/presentation/patient_infographic_page.dart';
import 'package:terapia_esquema/features/patient_infographic/presentation/widgets/patient_infographic_poster.dart';
import 'package:terapia_esquema/features/patient_infographic/providers/patient_infographic_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

const _pid = 'pat';
const _baseline = 'test/fixtures/infografico_412_arvore.txt.gz';

const _dados = PatientInfographicData(
  header: InfographicHeader(
    name: 'Marina Exemplo',
    avatarInitials: 'ME',
    facts: [InfographicFact(Icons.person_outline, '34 anos')],
  ),
  timeline: [
    InfographicTimelineEntry(
        periodLabel: '2010', description: 'Mudou-se de cidade.'),
  ],
  closingLine: 'Material de apoio.',
);

const _vazio = PatientInfographicData(
  header: InfographicHeader(
      name: 'Marina Exemplo', avatarInitials: 'ME', facts: []),
);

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

  visita(t.element(find.byType(PatientInfographicPage)), 0);
  return b.toString();
}

Future<void> _abre(WidgetTester t, Size size,
    {PatientInfographicData dados = _dados}) async {
  final erros = capturaErros();
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      patientInfographicProvider.overrideWith((ref, ctx) => dados),
      patientDetailProvider(_pid).overrideWith(
          (ref) async => const Patient(id: _pid, fullName: 'Marina Exemplo')),
      patientsDataCompletionProvider.overrideWith((ref) async => const {}),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const PatientInfographicPage(
          role: ProfileRole.psychologist, patientId: _pid),
    ),
  ));
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 250));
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
    for (final d in [_dados, _vazio]) {
      b.writeln('=== ${identical(d, _dados) ? 'com dados' : 'vazio'}');
      await _abre(t, const Size(412, 860), dados: d);
      b.write(_arvore(t));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    }
    final atual = b.toString();
    if (Platform.environment['GERAR_BASE'] == '1') {
      File(_baseline).writeAsBytesSync(gzip.encode(utf8.encode(atual)));
      return;
    }
    final base = utf8.decode(gzip.decode(File(_baseline).readAsBytesSync()));
    expect(atual, base);
  });

  for (final largura in const [1024.0, 1280.0, 1440.0]) {
    testWidgets('${largura.toInt()}: pôster centrado, painel e botões naturais',
        (t) async {
      await _abre(t, Size(largura, 800));
      expect(find.byKey(const Key('infografico_wide_layout')), findsOneWidget);
      final painel = t.getRect(find.byKey(const Key('infografico_painel')));
      expect(painel.width, 300);
      final area = t.getRect(find.byType(InteractiveViewer));
      expect(area.right, lessThanOrEqualTo(painel.left + 0.5));
      // Pôster centrado na área (folga igual dos dois lados, ±2 px).
      final poster = t.getRect(find.byType(PatientInfographicPoster));
      final esquerda = poster.left - area.left;
      final direita = area.right - poster.right;
      expect((esquerda - direita).abs(), lessThan(4),
          reason: 'documento centrado: $esquerda × $direita');
      // Botões com largura natural, não esticados.
      for (final rotulo in ['Imagem', 'PDF']) {
        final b = find.ancestor(
            of: find.text(rotulo),
            matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
        expect(t.getRect(b).width, lessThan(160), reason: rotulo);
      }
      expect(find.text('Material de apoio'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('1280: sem dados mostra só o aviso de vazio', (t) async {
    await _abre(t, const Size(1280, 800), dados: _vazio);
    expect(find.byKey(const Key('infografico_wide_layout')), findsNothing);
    expect(find.text('Ainda sem material para o infográfico'), findsOneWidget);
  });

  testWidgets('412: continua a barra de exportar no pé', (t) async {
    await _abre(t, const Size(412, 860));
    expect(find.byKey(const Key('infografico_wide_layout')), findsNothing);
    final pdf = t.getRect(find.text('PDF'));
    expect(pdf.bottom, greaterThan(760));
  });
}
