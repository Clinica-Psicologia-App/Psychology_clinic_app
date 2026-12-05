// Verifica contraste WCAG AA do título de acontecimento no tema escuro e cor
// inalterada no claro — garante o fix em my_timeline_page.dart (_EventCardNode).
//
// A cor do título vem de Theme.of(context).colorScheme.onSurface (fix),
// contra o fundo colorScheme.surface do cartão. Renderiza um Text com a mesma
// lógica, sem depender de provedores externos.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/core/theme/app_colors.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';

const _title = 'Separação dos meus pais';

double _contrast(Color fg, Color bg) {
  double lin(double c) {
    c /= 255;
    return c <= 0.04045
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  double lum(Color c) =>
      0.2126 * lin(c.red.toDouble()) +
      0.7152 * lin(c.green.toDouble()) +
      0.0722 * lin(c.blue.toDouble());

  final l1 = lum(fg), l2 = lum(bg);
  final hi = l1 > l2 ? l1 : l2;
  final lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

Future<Text> _renderTitle(WidgetTester t, ThemeData theme) async {
  t.view.physicalSize = const Size(412, 900);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: theme,
    home: Scaffold(
      body: Builder(
        builder: (ctx) => Text(
          _title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Theme.of(ctx).colorScheme.onSurface,
            height: 1.3,
          ),
        ),
      ),
    ),
  ));
  await t.pump();
  return t.widget<Text>(find.text(_title));
}

void main() {
  testWidgets('título visível no escuro: contraste >= 4,5', (t) async {
    final title = await _renderTitle(t, AppTheme.dark);
    final titleColor = title.style!.color!;
    final bgColor = AppTheme.dark.colorScheme.surface;
    expect(
      _contrast(titleColor, bgColor),
      greaterThanOrEqualTo(4.5),
      reason: 'contraste WCAG AA para texto normal',
    );
  });

  testWidgets('apoio visível no escuro: contraste >= 4,5', (t) async {
    // onSurfaceVariant é a cor usada para texto de apoio (ageLabel, categoria).
    final supportColor = AppTheme.dark.colorScheme.onSurfaceVariant;
    final bgColor = AppTheme.dark.colorScheme.surface;
    expect(
      _contrast(supportColor, bgColor),
      greaterThanOrEqualTo(4.5),
      reason: 'contraste WCAG AA para texto de apoio no escuro',
    );
  });

  testWidgets('cor do título inalterada no claro', (t) async {
    final title = await _renderTitle(t, AppTheme.light);
    expect(
      title.style!.color,
      AppColors.navy,
      reason: 'claro: onSurface = textPrimary = navy, igual ao hardcoded anterior',
    );
  });
}
