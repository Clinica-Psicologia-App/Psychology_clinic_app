import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/app_header/app_header.dart';
import '../../../profile/domain/profile_role.dart';

/// Componentes visuais compartilhados pelos fluxos em etapas da Linha do Tempo
/// (registrar e aprofundar). Mantêm as duas telas visualmente idênticas.

Widget flowQuestion(String text) => Text(
      text,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: AppColors.navy,
        height: 1.3,
      ),
    );

Widget flowLabel(String text) => Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      ),
    );

Widget flowHint(String text) => Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 14),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12.5,
          color: AppColors.textMuted,
          height: 1.4,
        ),
      ),
    );

/// Grade de 2 colunas para listas longas de FlowChip.
///
/// Cada chip ocupa exatamente metade da largura disponível e a altura de cada
/// linha se ajusta ao chip mais alto da linha — sem gaps verticais irregulares.
/// Use em lugar do Wrap sempre que os labels forem frases longas ou a lista
/// tiver mais de ~6 itens.
/// Grade de 2 colunas para listas longas de FlowChip.
///
/// Cada chip ocupa exatamente metade da largura disponível e a altura de cada
/// linha se ajusta ao chip mais alto da linha — sem gaps verticais irregulares.
/// Use em lugar do Wrap sempre que os labels forem frases longas ou a lista
/// tiver mais de ~6 itens.
Widget flowChipGrid<T>({
  required List<T> items,
  required String Function(T) labelOf,
  required bool Function(T) isSelected,
  required void Function(T) onTap,
  bool Function(T)? dimmedOf,
}) {
  FlowChip chip(T item) => FlowChip(
        label: labelOf(item),
        selected: isSelected(item),
        dimmed: dimmedOf?.call(item) ?? false,
        onTap: () => onTap(item),
      );

  final rows = <Widget>[];
  for (var i = 0; i < items.length; i += 2) {
    final a = items[i];
    final b = i + 1 < items.length ? items[i + 1] : null;
    rows.add(
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: chip(a)),
            const SizedBox(width: 8),
            Expanded(child: b != null ? chip(b) : const SizedBox()),
          ],
        ),
      ),
    );
    if (i + 2 < items.length) rows.add(const SizedBox(height: 8));
  }
  return Column(children: rows);
}

/// Chip selecionável (single ou multi). `dimmed` desabilita visualmente
/// (ex.: já atingiu o limite de seleção).
class FlowChip extends StatelessWidget {
  const FlowChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.dimmed = false,
  });

  final String label;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: dimmed ? 0.4 : 1,
      child: InkWell(
        onTap: dimmed ? null : onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFE0F2F1) : Colors.white,
            border: Border.all(
                color: selected ? AppColors.turquoise : AppColors.border),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color:
                  selected ? const Color(0xFF0F766E) : AppColors.textPrimary,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

InputDecoration flowFieldDecoration(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.turquoise, width: 1.5),
      ),
    );

/// Cabeçalho em gradiente com título e barra de progresso das etapas.
class FlowHeader extends StatelessWidget {
  const FlowHeader({
    super.key,
    required this.title,
    required this.step,
    required this.stepCount,
    required this.onBack,
  });

  final String title;
  final int step;
  final int stepCount;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    // São fluxos do paciente: o ambiente é o dele.
    final ambient = AppHeaderTheme.of(context, ProfileRole.patient);
    return Container(
      padding: EdgeInsets.only(top: topInset, bottom: 16),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
        gradient: LinearGradient(
          begin: const Alignment(-0.8, -1),
          end: const Alignment(0.8, 1),
          colors: [ambient.start, ambient.end],
          stops: const [0.0, 0.75],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: AppHeader.barHeight,
            // A barra não cresce: o texto dela para em 1,3.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Row(
                children: [
                  const SizedBox(width: 14),
                  AppBackButton(role: ProfileRole.patient, onPressed: onBack),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 18,
                                ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                for (var i = 0; i < stepCount; i++) ...[
                  Expanded(
                    child: Container(
                      height: 3,
                      decoration: BoxDecoration(
                        color: i <= step
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  if (i < stepCount - 1) const SizedBox(width: 4),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
