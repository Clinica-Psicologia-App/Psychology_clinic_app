import 'package:flutter/material.dart';

/// Cores do desenho do genograma e dos controles que ficam sobre ele.
/// Claro é o padrão; o escuro é escolhido pela pessoa (VisualThemeController).
@immutable
class GenogramPalette {
  const GenogramPalette({
    required this.bgTop,
    required this.bgMid,
    required this.bgBottom,
    required this.line,
    required this.fill,
    required this.patientFill,
    required this.stroke,
    required this.patientStroke,
    required this.name,
    required this.role,
    required this.outline,
    required this.stripe,
    required this.stripeLabel,
    required this.care,
    required this.close,
    required this.conflict,
    required this.distant,
    required this.broken,
    required this.bar,
    required this.barBorder,
    required this.barText,
    required this.primary,
    required this.onPrimary,
    required this.relOn,
    required this.relOnBorder,
    required this.relOnText,
    required this.page,
  });

  /// Fundo do desenho (degradê de cima para baixo).
  final Color bgTop;
  final Color bgMid;
  final Color bgBottom;

  /// Linhas de casal e filiação.
  final Color line;
  final Color fill;
  final Color patientFill;
  final Color stroke;
  final Color patientStroke;
  final Color name;
  final Color role;

  /// Cor do fundo atrás dos nomes: o contorno do texto, para as linhas não
  /// cortarem as letras.
  final Color outline;
  final Color stripe;
  final Color stripeLabel;
  final Color care;
  final Color close;
  final Color conflict;
  final Color distant;
  final Color broken;

  /// Superfície dos controles sobre o desenho.
  final Color bar;
  final Color barBorder;
  final Color barText;
  final Color primary;
  final Color onPrimary;
  final Color relOn;
  final Color relOnBorder;
  final Color relOnText;

  /// Fundo da página ao redor do desenho (web).
  final Color page;

  static const light = GenogramPalette(
    bgTop: Color(0xFFFFFFFF),
    bgMid: Color(0xFFF1F7FF),
    bgBottom: Color(0xFFEAF1FC),
    line: Color(0xFF5B6B86),
    fill: Color(0xFFFFFFFF),
    patientFill: Color(0xFFEAFAF7),
    stroke: Color(0xFF0D1B3D),
    patientStroke: Color(0xFF0F9C90),
    name: Color(0xFF0D1B3D),
    role: Color(0xFF5E6C8A),
    outline: Color(0xFFF1F7FF),
    stripe: Color(0x0F3166C6),
    stripeLabel: Color(0x800D1B3D),
    care: Color(0xFFE0A400),
    close: Color(0xFF2E7D6B),
    conflict: Color(0xFFB5651D),
    distant: Color(0xFF6B7A90),
    broken: Color(0xFFB03A3A),
    bar: Color(0xF0FFFFFF),
    barBorder: Color(0xFFD5DEEE),
    barText: Color(0xFF0D1B3D),
    primary: Color(0xFF0D1B3D),
    onPrimary: Color(0xFFFFFFFF),
    relOn: Color(0xFFD8F5F1),
    relOnBorder: Color(0xFF00B2A9),
    relOnText: Color(0xFF00665F),
    page: Color(0xFFE9EEF9),
  );

  static const dark = GenogramPalette(
    bgTop: Color(0xFF0D1B3D),
    bgMid: Color(0xFF1A2130),
    bgBottom: Color(0xFF0D1B3D),
    line: Color(0xFF8EA2CF),
    fill: Color(0xFF14224A),
    patientFill: Color(0xFF12484F),
    stroke: Color(0xFFE6EDFF),
    patientStroke: Color(0xFF22D3C5),
    name: Color(0xFFFFFFFF),
    role: Color(0xFFB4C1DD),
    outline: Color(0xFF162036),
    stripe: Color(0x0AFFFFFF),
    stripeLabel: Color(0x8CFFFFFF),
    care: Color(0xFFF2C14E),
    close: Color(0xFF34D3B4),
    conflict: Color(0xFFF5A524),
    distant: Color(0xFFB4C1DD),
    broken: Color(0xFFF58B8B),
    bar: Color(0xD10D1B3D),
    barBorder: Color(0x2EFFFFFF),
    barText: Color(0xFFEDF1FA),
    primary: Color(0xFF22D3C5),
    onPrimary: Color(0xFF0D1B3D),
    relOn: Color(0xFF12484F),
    relOnBorder: Color(0xFF22D3C5),
    relOnText: Color(0xFFB8F5EE),
    page: Color(0xFF0A1530),
  );

  /// 0 = claro, 1 = escuro (a troca de tema faz as cores se misturarem).
  static GenogramPalette of(double t) {
    if (t <= 0) return light;
    if (t >= 1) return dark;
    return lerp(light, dark, t);
  }

  static GenogramPalette lerp(GenogramPalette a, GenogramPalette b, double t) {
    Color c(Color x, Color y) => Color.lerp(x, y, t)!;
    return GenogramPalette(
      bgTop: c(a.bgTop, b.bgTop),
      bgMid: c(a.bgMid, b.bgMid),
      bgBottom: c(a.bgBottom, b.bgBottom),
      line: c(a.line, b.line),
      fill: c(a.fill, b.fill),
      patientFill: c(a.patientFill, b.patientFill),
      stroke: c(a.stroke, b.stroke),
      patientStroke: c(a.patientStroke, b.patientStroke),
      name: c(a.name, b.name),
      role: c(a.role, b.role),
      outline: c(a.outline, b.outline),
      stripe: c(a.stripe, b.stripe),
      stripeLabel: c(a.stripeLabel, b.stripeLabel),
      care: c(a.care, b.care),
      close: c(a.close, b.close),
      conflict: c(a.conflict, b.conflict),
      distant: c(a.distant, b.distant),
      broken: c(a.broken, b.broken),
      bar: c(a.bar, b.bar),
      barBorder: c(a.barBorder, b.barBorder),
      barText: c(a.barText, b.barText),
      primary: c(a.primary, b.primary),
      onPrimary: c(a.onPrimary, b.onPrimary),
      relOn: c(a.relOn, b.relOn),
      relOnBorder: c(a.relOnBorder, b.relOnBorder),
      relOnText: c(a.relOnText, b.relOnText),
      page: c(a.page, b.page),
    );
  }

  LinearGradient get backdrop => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [bgTop, bgMid, bgBottom],
        stops: const [0, 0.6, 1],
      );
}
