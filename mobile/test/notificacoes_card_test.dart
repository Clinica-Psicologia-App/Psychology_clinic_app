// T4 fix · HomeNotificationsCard (mobile <1024) — respiro no topo do cabeçalho.
// Em 412 a árvore fica idêntica à linha de base após o fix
// (test/fixtures/notificacoes_card_412_arvore.txt.gz). Dados FICTÍCIOS.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_colors.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/auth/presentation/widgets/home_notifications_card.dart';
import 'package:terapia_esquema/features/patients/domain/psychologist_alert.dart';

import 'psychologist_desktop_fixtures.dart';

const _baseline = 'test/fixtures/notificacoes_card_412_arvore.txt.gz';

// Mais de 3 alertas para garantir hasMore = true e 'Ver todas' visível.
final _alertasHasMore = [
  ...psiAlerts,
  const PsychologistAlert(
      kind: PsychologistAlertKind.pendingResultsRelease,
      patientName: 'Extra Um',
      daysCount: 5),
  const PsychologistAlert(
      kind: PsychologistAlertKind.expiringInvitation,
      patientName: 'Extra Dois',
      daysCount: 2),
];

({IconData icon, Color accent}) _styleOf(PsychologistAlertKind kind) =>
    switch (kind) {
      PsychologistAlertKind.staleQuestionnaire =>
        (icon: Icons.assignment_late_outlined, accent: AppColors.warning),
      PsychologistAlertKind.missingCheckin =>
        (icon: Icons.event_busy_outlined, accent: AppColors.info),
      PsychologistAlertKind.expiringInvitation =>
        (icon: Icons.mark_email_unread_outlined, accent: AppColors.error),
      PsychologistAlertKind.pendingResultsRelease =>
        (icon: Icons.fact_check_outlined, accent: AppColors.success),
      PsychologistAlertKind.recentCheckin =>
        (icon: Icons.check_circle_outline, accent: AppColors.turquoise),
    };

/// Monta o cartão em isolamento (sem router) numa janela de [size].
Future<void> _bombaCartao(
  WidgetTester t,
  Size size, {
  double textScaler = 1.0,
  List<PsychologistAlert>? alerts,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  t.platformDispatcher.textScaleFactorTestValue = textScaler;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);

  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    home: Scaffold(
      body: SizedBox(
        width: size.width,
        height: size.height,
        child: SingleChildScrollView(
          child: HomeNotificationsCard(
            alerts: alerts ?? _alertasHasMore,
            styleOf: _styleOf,
            onOpen: (_) {},
          ),
        ),
      ),
    ),
  ));
  for (var i = 0; i < 15; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

String _arvore(WidgetTester t) {
  final b = StringBuffer();
  void visita(Element e, int nivel) {
    final w = e.widget;
    final texto = w is Text ? ' "${w.data ?? w.textSpan?.toPlainText()}"' : '';
    b.writeln('${'  ' * nivel}${w.runtimeType}$texto');
    e.visitChildren((c) => visita(c, nivel + 1));
  }

  visita(t.element(find.byType(HomeNotificationsCard).first), 0);
  return b.toString();
}

Future<void> _abre(WidgetTester t, Size size) async {
  SharedPreferences.setMockInitialValues({
    'coach_seen_tour_home_psicologo': true,
  });
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await t.pumpWidget(
      psiApp(psiRouter('/psychologist'), completion: psiCompletion));
  for (var i = 0; i < 25; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  testWidgets('412: árvore do cartão idêntica à linha de base', (t) async {
    await _abre(t, const Size(412, 915));
    final atual = _arvore(t);
    if (Platform.environment['GERAR_BASE'] == '1') {
      File(_baseline).writeAsBytesSync(gzip.encode(utf8.encode(atual)));
      return;
    }
    final base = utf8.decode(gzip.decode(File(_baseline).readAsBytesSync()));
    expect(atual, base);
  });

  for (final largura in const [360.0, 412.0]) {
    testWidgets(
        '${largura.toInt()}: distância topo do cartão ao título >= 12',
        (t) async {
      await _abre(t, Size(largura, 915));
      final card = t.getRect(find.byKey(const ValueKey('home-notifications')));
      final titulo = t.getRect(find.text('Notificações'));
      final gap = titulo.top - card.top;
      expect(gap, greaterThanOrEqualTo(12),
          reason: 'gap=$gap deve ser >= 12 em ${largura.toInt()}px');
      expect(t.takeException(), isNull);
    });

    testWidgets('${largura.toInt()}: vão título→primeiro aviso < 24',
        (t) async {
      await _abre(t, Size(largura, 915));
      final titulo = t.getRect(find.text('Notificações'));
      // psiAlerts tem 'Rafael Modelo' como primeiro alerta.
      final primAviso = t.getRect(find.text('Rafael Modelo'));
      final vao = primAviso.top - titulo.bottom;
      expect(vao, greaterThanOrEqualTo(0),
          reason: 'vao=$vao não pode ser negativo');
      expect(vao, lessThan(24),
          reason: 'vao=$vao deve ser < 24 (vão reduzido)');
    });
  }

  // --- Matriz: larguras × textScalers × hasMore ---
  for (final largura in const [360.0, 412.0, 1280.0]) {
    for (final escala in const [1.0, 1.3, 2.0]) {
      final tag = '${largura.toInt()}×${escala}x hasMore';

      testWidgets('$tag: sem overflow e "Ver todas" visível', (t) async {
        await _bombaCartao(t, Size(largura, 1200), textScaler: escala);
        expect(t.takeException(), isNull);
        expect(find.textContaining('Ver todas'), findsOneWidget);
      });

      testWidgets('$tag: "Ver todas" alvo ≥ 48×48', (t) async {
        await _bombaCartao(t, Size(largura, 1200), textScaler: escala);
        final btn = t.getRect(
            find.byKey(const ValueKey('home-alerts-toggle')));
        expect(btn.width, greaterThanOrEqualTo(48),
            reason: 'largura=${btn.width}');
        expect(btn.height, greaterThanOrEqualTo(48),
            reason: 'altura=${btn.height}');
      });

      testWidgets('$tag: vão cabeçalho→1º aviso entre 0 e 24', (t) async {
        await _bombaCartao(t, Size(largura, 1200), textScaler: escala);
        // fundo do cabeçalho = max(titulo.bottom, verTodas.bottom)
        final titulo = t.getRect(find.text('Notificações'));
        final verTodas =
            t.getRect(find.byKey(const ValueKey('home-alerts-toggle')));
        final cabecalhoBottom =
            titulo.bottom > verTodas.bottom ? titulo.bottom : verTodas.bottom;
        final primAviso = t.getRect(find.text('Rafael Modelo'));
        final vao = primAviso.top - cabecalhoBottom;
        expect(vao, greaterThanOrEqualTo(0),
            reason: 'vao=$vao não pode ser negativo ($tag)');
        expect(vao, lessThan(24),
            reason: 'vao=$vao deve ser < 24 ($tag)');
      });

      testWidgets('$tag: "Ver todas" expande e recolhe sem overflow',
          (t) async {
        await _bombaCartao(t, Size(largura, 1200), textScaler: escala);
        final toggle = find.byKey(const ValueKey('home-alerts-toggle'));
        // Expande.
        await t.tap(toggle);
        for (var i = 0; i < 10; i++) {
          await t.pump(const Duration(milliseconds: 50));
        }
        expect(t.takeException(), isNull);
        expect(find.textContaining('Mostrar menos'), findsOneWidget);
        // Recolhe.
        await t.tap(toggle);
        for (var i = 0; i < 10; i++) {
          await t.pump(const Duration(milliseconds: 50));
        }
        expect(t.takeException(), isNull);
        expect(find.textContaining('Ver todas'), findsOneWidget);
      });
    }
  }
}
