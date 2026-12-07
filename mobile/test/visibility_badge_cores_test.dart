// visibility_badge: cores por papel (R4). Dados fictícios.
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/shared/widgets/visibility_badge.dart';

void main() {
  group('Visibilidade.color', () {
    test('soEquipe usa azul da psicóloga no modo claro', () {
      expect(Visibilidade.soEquipe.light, const Color(0xFF3B82F6));
    });

    test('soEquipe usa azul claro no modo escuro', () {
      expect(Visibilidade.soEquipe.dark, const Color(0xFF93C5FD));
    });

    test('escritoPelaPaciente usa roxo da paciente no modo claro', () {
      expect(Visibilidade.escritoPelaPaciente.light, const Color(0xFF7B5CF6));
    });

    test('escritoPelaPaciente usa roxo claro no modo escuro', () {
      expect(Visibilidade.escritoPelaPaciente.dark, const Color(0xFFC4B5FD));
    });

    test('pacienteVe mantém verde-azulado no modo claro', () {
      expect(Visibilidade.pacienteVe.light, const Color(0xFF0B7A6B));
    });

    test('pacienteVe mantém verde-azulado claro no modo escuro', () {
      expect(Visibilidade.pacienteVe.dark, const Color(0xFF6EE7D6));
    });
  });
}
