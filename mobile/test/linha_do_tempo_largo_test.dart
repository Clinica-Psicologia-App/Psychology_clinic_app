// T4 item 8 · Linha do tempo (psicóloga) — só >= 1024 muda. Em 412 a árvore da
// página fica idêntica à linha de base
// (test/fixtures/linha_do_tempo_412_arvore.txt.gz). Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/patient_timeline/domain/patient_timeline_event.dart';
import 'package:terapia_esquema/features/patient_timeline/presentation/patient_timeline_page.dart';
import 'package:terapia_esquema/features/patient_timeline/providers/patient_timeline_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

const _pid = 'pac-1';
const _baseline = 'test/fixtures/linha_do_tempo_412_arvore.txt.gz';

PatientTimelineEvent _event(String id, String title,
        {String? stage, int? age, bool sensitive = false}) =>
    PatientTimelineEvent(
      id: id,
      clinicId: 'c1',
      patientId: _pid,
      title: title,
      periodLabel: stage,
      ageAtEvent: age,
      isSensitive: sensitive,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

List<PatientTimelineEvent> _eventos() => [
      _event('adu', 'Primeiro emprego', stage: 'Vida adulta', age: 22),
      _event('inf2', 'Mudança de cidade', stage: 'Infância', age: 8),
      _event('inf1', 'Nascimento da irmã', stage: 'Infância', age: 3),
      _event('sen', 'Perda do avô', stage: 'Adolescência', sensitive: true),
    ];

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

  visita(t.element(find.byType(StaffPatientTimelinePage)), 0);
  return b.toString();
}

Future<void> _abre(WidgetTester t, Size size,
    {List<PatientTimelineEvent>? eventos}) async {
  final erros = capturaErros();
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final dados = eventos ?? _eventos();
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffPatientTimelineProvider.overrideWith((ref, ctx) async => dados),
      patientDetailProvider(_pid).overrideWith((ref) async => Patient(
            id: _pid,
            fullName: 'Marina Exemplo',
            birthDate: DateTime(1994, 5, 10),
          )),
      patientsDataCompletionProvider.overrideWith((ref) async => const {}),
      myPatientIdProvider.overrideWith((ref) async => _pid),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const StaffPatientTimelinePage(
          role: ProfileRole.psychologist, patientId: _pid),
    ),
  ));
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 150));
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
    for (final (nome, ev) in [
      ('com eventos', _eventos()),
      ('vazia', <PatientTimelineEvent>[]),
    ]) {
      b.writeln('=== $nome');
      await _abre(t, const Size(412, 1400), eventos: ev);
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
    testWidgets(
        '${largura.toInt()}: a linha vai de ponta a ponta, bloco no meio e botão natural',
        (t) async {
      await _abre(t, Size(largura, 900));
      final scroll = t.getRect(find.byKey(const ValueKey('timeline-scroll')));
      final primeiro =
          t.getRect(find.byKey(const ValueKey('timeline-mark-Nascimento')));
      final ultimo =
          t.getRect(find.byKey(const ValueKey('timeline-mark-Hoje')));
      expect(primeiro.left - scroll.left, closeTo(20, 1));
      // Em 1024 a linha natural já passa da largura e rola; de 1280 em
      // diante ela se alarga e chega à outra ponta (não para em 78%).
      if (largura >= 1280) {
        expect(scroll.right - ultimo.right, closeTo(20, 2),
            reason: 'a linha chega à outra ponta');
      } else {
        expect(ultimo.right, greaterThan(scroll.right - 20),
            reason: 'rola para os lados');
      }
      // Todos os marcos e acontecimentos continuam, na mesma ordem.
      for (final id in ['inf1', 'inf2', 'sen', 'adu']) {
        expect(find.byKey(ValueKey('timeline-event-$id')), findsOneWidget,
            reason: id);
      }
      // Sem a metade de baixo vazia: o bloco desce para o meio da área.
      final titulo = t.getRect(find.text('Linha do tempo clínica'));
      expect(titulo.top, greaterThan(150));
      final botao = t.getRect(find.widgetWithText(FilledButton, 'Novo evento'));
      expect(botao.width, lessThan(240));
      expect(botao.bottom, lessThan(900));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('1280: tocar num ponto abre a folha do acontecimento', (t) async {
    await _abre(t, const Size(1280, 900));
    await t.tap(find.byKey(const ValueKey('timeline-event-inf2')));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
    expect(find.text('Mudança de cidade'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('1440: sem setas e sem "Arraste" quando a linha cabe na tela',
      (t) async {
    // A 1440px com 4 marcos a linha cabe (fits=true); setas e "Arraste" devem sumir.
    await _abre(t, const Size(1440, 900));
    expect(find.text('Anterior'), findsNothing,
        reason: 'seta esquerda oculta quando não há overflow');
    expect(find.text('Próximo'), findsNothing,
        reason: 'seta direita oculta quando não há overflow');
    expect(
        find.textContaining('Arraste'), findsNothing,
        reason: '"Arraste para os lados" não deve aparecer quando não há overflow');
    expect(
        find.textContaining('Toque num marco para registrar'), findsOneWidget,
        reason: 'dica simplificada visível');
    expect(t.takeException(), isNull);
  });

  testWidgets('1024: setas e dica completa quando a linha transborda', (t) async {
    // Para causar overflow em 1024px, usa muitos eventos em vários períodos.
    // Com ~12 eventos em 6 períodos, a soma natural dos marcos > 996px (free a 1024px).
    final muitosEventos = [
      for (var i = 0; i < 4; i++)
        _event('inf$i', 'Evento infância $i', stage: 'Infância', age: 4 + i),
      for (var i = 0; i < 4; i++)
        _event('ado$i', 'Evento adolescência $i',
            stage: 'Adolescência', age: 12 + i),
      for (var i = 0; i < 4; i++)
        _event('adu$i', 'Evento adulto $i', stage: 'Vida adulta', age: 22 + i),
    ];
    await _abre(t, const Size(1024, 900), eventos: muitosEventos);
    // TimelineSquareButton usa Semantics(label: ..., excludeSemantics: true):
    // o label não vira Text visível; buscar via semantics.
    expect(find.bySemanticsLabel('Anterior'), findsOneWidget,
        reason: 'seta esquerda visível quando há overflow em 1024');
    expect(find.bySemanticsLabel('Próximo'), findsOneWidget,
        reason: 'seta direita visível quando há overflow em 1024');
    expect(find.textContaining('Arraste'), findsOneWidget,
        reason: 'dica completa ("Arraste para os lados") visível em 1024');
    expect(t.takeException(), isNull);
  });

  testWidgets(
      '1174: sem setas quando free == sum (tolerância de arredondamento)',
      (t) async {
    // Largura calculada: sum=1106 (n=6 marcos, slim=true, k=1.0); free=W-28-40.
    // Em 1174px: free=1106==sum → com `free > sum` apareceriam setas (bug).
    // Com `free >= sum - 0.5` não aparecem (correção aplicada).
    await _abre(t, const Size(1174, 900));
    expect(find.text('Anterior'), findsNothing,
        reason: 'sem setas quando free == sum exato');
    expect(find.textContaining('Arraste'), findsNothing,
        reason: '"Arraste" não deve aparecer quando free == sum');
    expect(find.textContaining('Toque num marco para registrar'), findsOneWidget,
        reason: 'dica simplificada visível');
    expect(t.takeException(), isNull);
  });

  testWidgets('412: a linha continua do tamanho de sempre e rola', (t) async {
    await _abre(t, const Size(412, 1000));
    final scroll = t.getRect(find.byKey(const ValueKey('timeline-scroll')));
    final ultimo = find.byKey(const ValueKey('timeline-mark-Hoje'));
    expect(scroll.width, closeTo(412, 1));
    expect(ultimo.hitTestable(), findsNothing,
        reason: 'o último marco está fora da tela (rola para os lados)');
  });
}
