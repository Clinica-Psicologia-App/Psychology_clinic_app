import 'package:flutter/material.dart';

/// Quem vê um campo ou item (proposta V0 da "visibilidade clara").
/// Cada tom tem cor, ícone e texto: nunca só cor.
enum Visibilidade {
  /// Só a equipe (psicóloga) vê.
  soEquipe(
    label: 'Só você vê',
    hint: 'A paciente não vê este conteúdo.',
    icon: Icons.lock_outline_rounded,
    light: Color(0xFF3B82F6),
    dark: Color(0xFF93C5FD),
  ),

  /// A psicóloga escreveu e a paciente também vê.
  pacienteVe(
    label: 'A paciente vê',
    hint: 'Compartilhado com a paciente.',
    icon: Icons.visibility_outlined,
    light: Color(0xFF0B7A6B),
    dark: Color(0xFF6EE7D6),
  ),

  /// A paciente escreveu (a equipe lê, mas não é texto da equipe).
  escritoPelaPaciente(
    label: 'Escrito pela paciente',
    hint: 'Veio da paciente; ela também vê.',
    icon: Icons.person_outline_rounded,
    light: Color(0xFF7B5CF6),
    dark: Color(0xFFC4B5FD),
  );

  const Visibilidade({
    required this.label,
    required this.hint,
    required this.icon,
    required this.light,
    required this.dark,
  });

  final String label;
  final String hint;
  final IconData icon;
  final Color light;
  final Color dark;

  /// O tom de um item que a psicóloga liga/desliga para a paciente.
  static Visibilidade compartilhado(bool shared) =>
      shared ? pacienteVe : soEquipe;

  Color color(Brightness b) => b == Brightness.dark ? dark : light;
}

/// Selo pequeno que diz quem vê o campo. Uma linha, sem quebrar.
class VisibilityBadge extends StatelessWidget {
  const VisibilityBadge(this.visibilidade, {super.key, this.compact = false});

  final Visibilidade visibilidade;

  /// Só ícone + texto, sem fundo (para ficar logo abaixo de um campo).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = visibilidade.color(Theme.of(context).brightness);
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(visibilidade.icon, size: compact ? 14 : 15, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            visibilidade.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 12 : 12,
              fontWeight: FontWeight.w700,
              height: 1.2,
              color: color,
            ),
          ),
        ),
      ],
    );
    return Semantics(
      label: '${visibilidade.label}. ${visibilidade.hint}',
      excludeSemantics: true,
      child: compact
          ? row
          : DecoratedBox(
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: color.withValues(alpha: 0.35)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                child: row,
              ),
            ),
    );
  }
}

/// Situação da paciente (ficha e lista).
enum SituacaoPaciente {
  appAtivo('App ativo', Icons.check_circle_outline_rounded, Color(0xFF0B7A6B),
      Color(0xFF6EE7D6)),
  convitePendente('Convite pendente', Icons.schedule_send_outlined,
      Color(0xFFB45309), Color(0xFFFCD34D)),
  semAcesso('Sem acesso', Icons.phonelink_erase_outlined, Color(0xFF475569),
      Color(0xFFCBD5E1)),
  inativa('Inativa', Icons.pause_circle_outline_rounded, Color(0xFF9F1239),
      Color(0xFFFDA4AF));

  const SituacaoPaciente(this.label, this.icon, this.light, this.dark);
  final String label;
  final IconData icon;
  final Color light;
  final Color dark;
}

/// Chip de situação da paciente: cor + ícone + texto.
class PatientStatusChip extends StatelessWidget {
  const PatientStatusChip(this.situacao,
      {super.key, this.onDark = false, this.dense = false});

  final SituacaoPaciente situacao;

  /// Sobre o cabeçalho colorido: texto branco, fundo translúcido.
  final bool onDark;

  /// Versão enxuta para barras apertadas (sem ícone, menos folga; o texto e a
  /// cor continuam dizendo a situação).
  final bool dense;

  @override
  Widget build(BuildContext context) => _Pill(
        dense: dense,
        icon: situacao.icon,
        label: situacao.label,
        light: situacao.light,
        dark: situacao.dark,
        onDark: onDark,
      );
}

/// "Liberados: N" — quanto já foi liberado à paciente.
class ReleasedCountChip extends StatelessWidget {
  const ReleasedCountChip(this.count, {super.key, this.onDark = false});

  final int count;
  final bool onDark;

  @override
  Widget build(BuildContext context) => _Pill(
        icon: Icons.lock_open_rounded,
        label: 'Liberados: $count',
        light: const Color(0xFF0B7A6B),
        dark: const Color(0xFF6EE7D6),
        onDark: onDark,
      );
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.icon,
    required this.label,
    required this.light,
    required this.dark,
    this.onDark = false,
    this.dense = false,
  });

  final bool dense;
  final IconData icon;
  final String label;
  final Color light;
  final Color dark;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final color = onDark
        ? Colors.white
        : (Theme.of(context).brightness == Brightness.dark ? dark : light);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: onDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: onDark ? 0.6 : 0.35)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
            horizontal: dense ? 6 : 9, vertical: dense ? 2 : 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!dense) ...[
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: dense ? 11 : 12,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
