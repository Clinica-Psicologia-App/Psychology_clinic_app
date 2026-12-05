// Início da psicóloga no celular, visual C2 (dados fictícios).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_colors.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/domain/psychologist_alert.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/home_patient_card.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/home_patients_section.dart';
import 'package:terapia_esquema/shared/widgets/app_header/app_header.dart';
import 'package:terapia_esquema/shared/widgets/psychologist_mobile/app_bottom_menu.dart';

import 'psychologist_desktop_fixtures.dart';

late GoRouter _router;

final _section = find.byType(HomePatientsSection);
final _cards = find.byType(HomePatientCard);
final _all = find.byKey(const ValueKey('home-filter-all'));
final _attention = find.byKey(const ValueKey('home-filter-attention'));
final _new = find.byKey(const ValueKey('app-bottom-menu-action'));
final _bar = find.byType(AppBottomMenu);
final _notifications = find.byKey(const ValueKey('home-notifications'));
final _scroll = find.byType(CustomScrollView);

Finder _in(String text) =>
    find.descendant(of: _section, matching: find.text(text));

Patient _p(String id, String name) => Patient(id: id, fullName: name);

PsychologistAlert _missing(String id, int days) => PsychologistAlert(
    kind: PsychologistAlertKind.missingCheckin,
    patientName: 'Paciente $id',
    daysCount: days,
    patientId: id);

/// Vinte fictícios; os pares múltiplos de 4 estão parados (atenção).
final _twenty = [
  for (var i = 1; i <= 20; i++)
    _p('x$i', 'Fictício ${i.toString().padLeft(2, '0')}'),
];
final _twentyAlerts = [
  for (var i = 4; i <= 20; i += 4) _missing('x$i', 10 + i),
];

const _fiveAlerts = [
  PsychologistAlert(
      kind: PsychologistAlertKind.pendingResultsRelease,
      patientName: 'Maria Eduarda Fictícia de Albuquerque',
      daysCount: 67,
      patientId: 'x1'),
  PsychologistAlert(
      kind: PsychologistAlertKind.staleQuestionnaire,
      patientName: 'Juliano Fictício',
      daysCount: 32,
      patientId: 'x2'),
  PsychologistAlert(
      kind: PsychologistAlertKind.missingCheckin,
      patientName: 'Juliano Fictício',
      daysCount: 66,
      patientId: 'x2'),
  PsychologistAlert(
      kind: PsychologistAlertKind.missingCheckin,
      patientName: 'Ana Fictícia',
      daysCount: 1,
      patientId: 'x3'),
  PsychologistAlert(
      kind: PsychologistAlertKind.expiringInvitation,
      patientName: 'Convidada Fictícia',
      daysCount: 1),
];

/// O que a barra está pintando: constelações (um traçado cada) e halos.
({int icons, int halos}) _drawn(WidgetTester t) {
  final paint = find.descendant(
      of: _bar,
      matching:
          find.byWidgetPredicate((w) => w is CustomPaint && w.painter != null));
  final canvas = TestRecordingCanvas();
  t.widget<CustomPaint>(paint).painter!.paint(canvas, t.getSize(paint));
  final calls = canvas.invocations.map((r) => r.invocation);
  return (
    icons: calls.where((c) => c.memberName == #drawPath).length,
    halos: calls
        .where((c) =>
            c.memberName == #drawCircle &&
            (c.positionalArguments[2] as Paint).shader != null)
        .length,
  );
}

Future<void> _settle(WidgetTester t, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester t, {
  Size size = const Size(412, 915),
  double scale = 1,
  bool dark = false,
  bool still = false,
  List<Patient>? patients,
  List<PsychologistAlert>? alerts,
}) async {
  SharedPreferences.setMockInitialValues(
      {'coach_seen_tour_home_psicologo': true});
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  if (still) {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  _router = psiRouter('/psychologist');
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(psiApp(
    _router,
    dark: dark,
    completion: psiCompletion,
    pendingRelease: const {},
    patients: patients == null ? null : () async => patients,
    alerts: alerts == null ? null : () async => alerts,
  ));
  if (still) {
    await t.pump();
    await t.pump();
  } else {
    await _settle(t);
  }
}

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      final file = File('assets/fonts/$f');
      if (file.existsSync()) {
        await ui.loadFontFromList(file.readAsBytesSync(),
            fontFamily: 'Poppins');
      }
    }
  });

  testWidgets('2 pacientes: os dois, contagem e Atenção primeiro',
      (t) async {
    await _pump(t,
        patients: [_p('a', 'Ana Fictícia'), _p('b', 'Bia Fictícia')],
        alerts: [_missing('b', 13)]);
    expect(_cards, findsNWidgets(2));
    expect(_in('Todos  2'), findsOneWidget);
    expect(_in('Atenção  1'), findsOneWidget);
    expect(_in('13 dias sem check-in'), findsOneWidget);
    expect(_in('Atenção'), findsOneWidget);
    expect(t.getTopLeft(_in('Bia Fictícia')).dy,
        lessThan(t.getTopLeft(_in('Ana Fictícia')).dy));
    await t.tap(_in('Bia Fictícia'));
    await _settle(t);
    expect(_router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/psychologist/patients/b');
  });

  testWidgets('20 pacientes: todos na lista e o seletor preso ao rolar',
      (t) async {
    await _pump(t, patients: _twenty, alerts: _twentyAlerts);
    expect(_in('Todos  20'), findsOneWidget);
    expect(_in('Atenção  5'), findsOneWidget);
    final before = t.getTopLeft(_all).dy;
    await t.drag(_scroll, const Offset(0, -700));
    await _settle(t);
    final pinned = t.getTopLeft(_all).dy;
    expect(pinned, lessThan(before));
    // Abaixo do cabeçalho encolhido, e não sai mais do lugar.
    expect(pinned,
        greaterThanOrEqualTo(t.getBottomLeft(find.byType(AppHeader)).dy));
    await t.drag(_scroll, const Offset(0, -5000));
    await _settle(t);
    expect(t.getTopLeft(_all).dy, pinned);
    // O último por nome sem atenção fecha a lista, acima do botão.
    expect(t.getRect(_in('Fictício 19')).bottom, lessThan(t.getRect(_new).top));
    expect(t.takeException(), isNull);
  });

  testWidgets('filtro Atenção mostra só quem precisa; Todos volta',
      (t) async {
    await _pump(t,
        size: const Size(412, 2600),
        patients: _twenty,
        alerts: _twentyAlerts);
    expect(_cards, findsNWidgets(20));
    await t.tap(_attention);
    await _settle(t);
    expect(_cards, findsNWidgets(5));
    expect(_in('Atenção'), findsNWidgets(5));
    expect(_in('Fictício 01'), findsNothing);
    await t.tap(_all);
    await _settle(t);
    expect(_cards, findsNWidgets(20));
    // Os cinco com atenção vêm antes de qualquer outro.
    expect(t.getTopLeft(_in('Fictício 20')).dy,
        lessThan(t.getTopLeft(_in('Fictício 01')).dy));
  });

  testWidgets('textos de dias: "1 dia", "Check-in hoje" e as frases do app',
      (t) async {
    await _pump(t, size: const Size(412, 1800), patients: [
      _p('a', 'Ana Fictícia'),
      _p('b', 'Bia Fictícia'),
      _p('c', 'Caio Fictício'),
      _p('d', 'Duda Fictícia'),
    ], alerts: const [
      PsychologistAlert(
          kind: PsychologistAlertKind.missingCheckin,
          patientName: 'Ana',
          daysCount: 1,
          patientId: 'a'),
      PsychologistAlert(
          kind: PsychologistAlertKind.recentCheckin,
          patientName: 'Bia',
          daysCount: 2,
          patientId: 'b'),
      PsychologistAlert(
          kind: PsychologistAlertKind.missingCheckin,
          patientName: 'Caio',
          daysCount: 999,
          patientId: 'c'),
    ]);
    expect(_in('1 dia sem check-in'), findsOneWidget);
    expect(_in('Check-in hoje'), findsOneWidget);
    expect(_in('Nunca fez check-in'), findsOneWidget);
    expect(_in('Sem check-ins ainda'), findsOneWidget);
    // Só quem a regra do app marca.
    expect(_in('Atenção'), findsOneWidget);
  });

  testWidgets('notificações: 3 itens, "Ver todas (5)" no título e de volta',
      (t) async {
    await _pump(t, alerts: _fiveAlerts);
    final inCard = find.descendant(
        of: _notifications, matching: find.text('Convidada Fictícia'));
    expect(inCard, findsNothing);
    final seeAll = find.text('Ver todas (5)');
    expect((t.getCenter(seeAll).dy - t.getCenter(find.text('Notificações')).dy)
        .abs(), lessThan(6));
    await t.tap(seeAll);
    await _settle(t);
    expect(inCard, findsOneWidget);
    await t.tap(find.text('Mostrar menos'));
    await _settle(t);
    expect(inCard, findsNothing);
  });

  for (final dark in [false, true]) {
    testWidgets(
        '360 px e texto 1,3 sem estouro; notificação em 2 linhas '
        '(${dark ? 'escuro' : 'claro'})', (t) async {
      await _pump(t,
          size: const Size(360, 800),
          scale: 1.3,
          dark: dark,
          patients: [
            _p('x1', 'Maria Eduarda Fictícia de Albuquerque Vasconcelos'),
            ..._twenty.skip(1),
          ],
          alerts: [..._fiveAlerts, ..._twentyAlerts]);
      expect(t.takeException(), isNull);
      // Sem largura, "Ver todas" desce e fica à direita.
      final card = t.getRect(_notifications);
      final seeAll =
          t.getRect(find.byKey(const ValueKey('home-alerts-toggle')));
      expect(card.right - seeAll.right, lessThan(12));
      expect(seeAll.top, greaterThan(t.getRect(find.text('Notificações')).top));
      for (final text in ['Resultado pendente de liberação', 'Check-in']) {
        final paragraph = t.renderObject<RenderParagraph>(find
            .descendant(of: _notifications, matching: find.text(text))
            .first);
        expect(paragraph.didExceedMaxLines, isFalse, reason: text);
        expect(paragraph.size.height, lessThan(11.5 * 1.3 * 1.3 + 4),
            reason: text);
      }
      for (var i = 0; i < 6; i++) {
        await t.drag(_scroll, const Offset(0, -600));
        await _settle(t, 8);
        expect(t.takeException(), isNull, reason: 'rolado $i');
      }
      await t.tap(_attention);
      await _settle(t);
      expect(t.takeException(), isNull);
      expect(t.getSize(_new).height, greaterThanOrEqualTo(48));
    });
  }

  testWidgets('tamanho compacto, com toque de pelo menos 48', (t) async {
    for (final (size, scale) in const [
      (Size(412, 915), 1.0),
      (Size(360, 800), 1.3),
    ]) {
      await _pump(t,
          size: Size(size.width, 1800),
          scale: scale,
          patients: [_p('x1', 'Ana Fictícia'), _p('x2', 'Bia Fictícia')],
          alerts: _fiveAlerts);
      final targets = {
        'Todos': _all,
        'Atenção': _attention,
        'Novo paciente': _new,
        'Ver todas': find.byKey(const ValueKey('home-alerts-toggle')),
        'Ver todos': find.widgetWithText(TextButton, 'Ver todos'),
        'cartão': _cards.first,
        'notificação': find.descendant(
            of: _notifications, matching: find.byType(InkWell)).last,
      };
      targets.forEach((name, finder) => expect(
          t.getSize(finder).height, greaterThanOrEqualTo(48),
          reason: '$name $scale'));
      if (scale == 1) {
        expect(t.getSize(_cards.first).height, lessThanOrEqualTo(70));
      }
      expect(t.takeException(), isNull);
    }
  });

  for (final (width, scale) in const [(412.0, 1.0), (360.0, 1.3)]) {
    testWidgets('Novo paciente no meio do menu ($width, texto $scale)',
        (t) async {
      await _pump(t,
          size: Size(width, 800),
          scale: scale,
          patients: _twenty,
          alerts: _twentyAlerts);
      final label =
          find.descendant(of: _new, matching: find.text('Novo paciente'));
      final circle =
          find.byKey(const ValueKey('app-bottom-menu-action-circle'));
      Rect inBar(String text) =>
          t.getRect(find.descendant(of: _bar, matching: find.text(text)));
      final bar = t.getRect(_bar);
      // No meio, entre Início e Convites.
      expect(t.getCenter(circle).dx, width / 2);
      expect(inBar('Início').center.dx, lessThan(t.getRect(_new).left));
      expect(inBar('Convites').center.dx, greaterThan(t.getRect(_new).right));
      // Círculo de 60 (turquesa 52 e anel), meio encaixado na borda.
      expect(t.getSize(circle), const Size(60, 60));
      expect(t.getRect(circle).top, bar.top - 23);
      expect(t.getRect(circle).bottom, bar.top + 37);
      expect(
          find.descendant(
              of: circle,
              matching: find.byWidgetPredicate((w) =>
                  w is DecoratedBox &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).color ==
                      AppColors.turquoise)),
          findsOneWidget);
      // O rótulo é o dos outros itens, inteiro, na mesma linha.
      TextStyle style(Finder f) => t.widget<Text>(f).style!;
      final other =
          find.descendant(of: _bar, matching: find.text('Convites'));
      expect(style(label), style(other));
      expect(t.getRect(label).bottom, closeTo(inBar('Convites').bottom, .01));
      expect(t.renderObject<RenderParagraph>(label).didExceedMaxLines, isFalse);
      // A barra desenha só as duas constelações.
      expect(_drawn(t).icons, 2);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(t.takeException(), isNull);

      // Abre pelo alto do círculo (fora da barra), pelo nome e pelo lugar
      // dele na barra; nunca vira a aba marcada.
      for (final point in [
        t.getRect(circle).topCenter + const Offset(0, 6),
        t.getCenter(label),
        Offset(t.getRect(_new).left + 3, bar.bottom - 20),
      ]) {
        await t.tapAt(point);
        await _settle(t);
        expect(_router.routerDelegate.currentConfiguration.last.matchedLocation,
            '/psychologist/patients/new',
            reason: '$point');
        expect(_bar, findsNothing);
        _router.pop();
        await _settle(t);
        expect(t.widget<AppBottomMenu>(_bar).selected, 0);
        expect(_drawn(t).halos, 0);
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a faixa ao lado do botão deixa o toque passar', (t) async {
    await _pump(t, patients: _twenty, alerts: _twentyAlerts);
    final point = Offset(40, t.getRect(_bar).top - 10);
    final hit = t.hitTestOnBinding(point);
    final menu = t.renderObject(find.byType(AppBottomActionMenu));
    expect(hit.path.map((e) => e.target), isNot(contains(menu)));
  });

  testWidgets('toque encolhe um pouco o botão; com reduzir movimento, não',
      (t) async {
    for (final still in [false, true]) {
      var taps = 0;
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Scaffold(
            bottomNavigationBar: AppBottomActionMenu(
              selected: 0,
              onSelected: (_) {},
              action: AppBottomMenuAction(
                  label: 'Novo paciente', onTap: () => taps++),
              items: const [
                AppBottomMenuItem(
                    label: 'Início', constellation: AppConstellation.home),
                AppBottomMenuItem(
                    label: 'Convites', constellation: AppConstellation.mail),
              ],
            ),
          ),
        ),
      ));
      double scale() => t
          .widget<AnimatedScale>(find.descendant(
              of: _new, matching: find.byType(AnimatedScale)))
          .scale;
      final press = await t.startGesture(t.getCenter(
          find.byKey(const ValueKey('app-bottom-menu-action-circle'))));
      await t.pump(const Duration(milliseconds: 200));
      expect(scale(), still ? 1 : .94);
      await press.up();
      await t.pump(const Duration(milliseconds: 200));
      expect(scale(), 1);
      expect(taps, 1);
    }
  });

  testWidgets('desktop sem o menu de baixo', (t) async {
    await _pump(t, size: const Size(1366, 768));
    expect(_bar, findsNothing);
    expect(_new, findsNothing);
  });

  testWidgets('leitor de tela: Ajuda, seletor, cartão e Novo paciente',
      (t) async {
    final semantics = t.ensureSemantics();
    await _pump(t,
        patients: [_p('p2', 'Clara Teste'), _p('b', 'Bia Fictícia')],
        alerts: [_missing('p2', 13)]);
    expect(find.byTooltip('Ajuda'), findsOneWidget);
    expect(find.byTooltip('Rever tutorial'), findsNothing);
    SemanticsData data(Finder f) => t.getSemantics(f).getSemanticsData();
    final all = data(find.bySemanticsLabel('Todos 2'));
    expect(all.flagsCollection.isButton, isTrue);
    expect(all.flagsCollection.isSelected, ui.Tristate.isTrue);
    final attention = data(find.bySemanticsLabel('Atenção 1'));
    expect(attention.flagsCollection.isSelected, ui.Tristate.isFalse);
    expect(attention.hasAction(SemanticsAction.tap), isTrue);
    final card = data(find.bySemanticsLabel(RegExp('Clara Teste')).last);
    expect(card.label, contains('13 dias sem check-in'));
    expect(card.label, contains('Atenção'));
    expect(card.label, contains('Avaliação inicial: 17% preenchida'));
    expect(card.hasAction(SemanticsAction.tap), isTrue);
    expect(data(_new).label, 'Novo paciente');
    expect(data(_new).flagsCollection.isButton, isTrue);
    semantics.dispose();
  });

  testWidgets('reduzir movimento: tudo pronto no primeiro quadro', (t) async {
    await _pump(t,
        still: true,
        patients: [_p('b', 'Bia Fictícia')],
        alerts: [_missing('b', 13), ..._fiveAlerts]);
    expect(_in('13 dias sem check-in'), findsOneWidget);
    // Abrir e fechar a lista sem movimento não quebra o layout.
    await t.tap(find.text('Ver todas (6)'));
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.text('Convidada Fictícia'), findsOneWidget);
    await t.tap(find.text('Mostrar menos'));
    await t.pump();
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });
}
