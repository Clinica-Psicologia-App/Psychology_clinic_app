// Peças da tela do desenho do genograma: cabeçalho, botões de zoom e tema,
// legenda, vazio, folha/painel da pessoa e painel lateral da web.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_animations.dart';
import '../../../../features/patients/presentation/widgets/patient_context_header.dart';
import '../../../../features/profile/domain/profile_role.dart';
import '../../../../shared/widgets/app_header/app_header.dart';
import '../../domain/genogram_data.dart';
import '../../domain/genogram_layout.dart';
import '../../domain/genogram_layout_adapter.dart';
import '../../domain/genogram_person.dart';
import 'genogram_palette.dart';
import 'motor_genogram_diagram.dart';

/// Chaves dos botões do desenho (testes).
abstract final class GenogramChromeKeys {
  static const themeToggle = ValueKey('genograma-tema');
  static const zoomIn = ValueKey('genograma-aproximar');
  static const zoomOut = ValueKey('genograma-afastar');
  static const fit = ValueKey('genograma-ajustar');
  static const legend = ValueKey('genograma-legenda');
  static const emptyAdd = ValueKey('genograma-vazio-nova-pessoa');
  static const sidePanel = ValueKey('genograma-painel-lateral');
  static const panelClose = ValueKey('genograma-painel-fechar');
  static const personSheet = ValueKey('genograma-folha-pessoa');
}

/// Nome como aparece no desenho: apelido, senão o nome.
String genogramShortName(GenogramPerson p) {
  final nick = p.nickname?.trim();
  return nick != null && nick.isNotEmpty ? nick : p.fullName.trim();
}

/// "Mãe · 1964", "Pai · 1962 - 2019", "Paciente · 1990": o parentesco em
/// português (nunca a chave gravada) e os anos.
String genogramPersonSubtitle(GenogramPerson p) {
  final years = switch ((p.birthYear, p.deathYear)) {
    (final b?, final d?) => '$b - $d',
    (final b?, null) => '$b',
    (null, final d?) => 'Falec. $d',
    _ => null,
  };
  return [
    if (p.relationshipLabel != null) p.relationshipLabel!,
    if (years != null) years,
  ].join(' · ');
}

String genogramEmotionPhrase(GEmotion kind) => switch (kind) {
      GEmotion.close => 'tem relação próxima com',
      GEmotion.conflict => 'tem relação conflituosa com',
      GEmotion.distant => 'tem relação distante com',
      GEmotion.closeAndConflict => 'tem relação próxima e conflituosa com',
      GEmotion.broken => 'tem relação rompida com',
    };

/// Cabeçalho padrão do app, na barra (encolhida): o desenho não rola, então o
/// cabeçalho fica sempre na altura da barra.
class GenogramCompactHeader extends ConsumerWidget {
  const GenogramCompactHeader({
    super.key,
    required this.patientId,
    required this.role,
    required this.actions,
    this.title = 'Genograma',
  });

  final String patientId;
  final ProfileRole role;
  final List<PatientHeaderActionBtn> actions;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final header = PatientContextHeader(
      patientId: patientId,
      pageTitle: title,
      role: role,
      actions: actions,
    ).resolve(context, ref);
    return SizedBox(
      height: header.collapsedExtent(context),
      child: AppHeaderCollapse(t: 1, child: header),
    );
  }
}

// ── Botões sobre o desenho ─────────────────────────────────────────────────────

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.label,
    required this.palette,
    required this.onTap,
    required this.child,
    this.circle = false,
    this.wide = false,
  });

  final String label;
  final GenogramPalette palette;
  final VoidCallback onTap;
  final Widget child;
  final bool circle;

  /// Com texto: a largura acompanha o conteúdo.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final shape = circle
        ? CircleBorder(side: BorderSide(color: palette.barBorder))
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.barBorder));
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: label,
        child: Material(
          color: palette.bar,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: 48, minHeight: 48),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: wide ? 14 : 0),
                child: IconTheme(
                  data: IconThemeData(color: palette.barText, size: 21),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      color: palette.barText,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                    child: Center(widthFactor: 1, child: child),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tema (sol/lua), aproximar, afastar e ajustar à tela, numa fileira. No celular
/// só ícones (com o nome para o leitor de tela); no web "Ajustar à tela" com texto.
class GenogramZoomControls extends StatelessWidget {
  const GenogramZoomControls({
    super.key,
    required this.palette,
    required this.dark,
    required this.onToggleTheme,
    required this.onFit,
    required this.onZoomIn,
    required this.onZoomOut,
    this.wide = false,
    this.showZoom = true,
  });

  final GenogramPalette palette;
  final bool dark;
  final VoidCallback onToggleTheme;
  final VoidCallback onFit;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final bool wide;
  final bool showZoom;

  @override
  Widget build(BuildContext context) {
    final theme = _RoundButton(
      key: GenogramChromeKeys.themeToggle,
      label: dark ? 'Usar tema claro' : 'Usar tema escuro',
      palette: palette,
      circle: true,
      onTap: onToggleTheme,
      child: AnimatedSwitcher(
        duration: AppAnimations.resolve(
            context, const Duration(milliseconds: 250)),
        transitionBuilder: (child, anim) => RotationTransition(
          turns: Tween(begin: 0.75, end: 1.0).animate(anim),
          child: FadeTransition(opacity: anim, child: child),
        ),
        child: Icon(
          dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          key: ValueKey(dark),
        ),
      ),
    );
    final zoom = <Widget>[
      if (showZoom) ...[
        _RoundButton(
          key: GenogramChromeKeys.zoomIn,
          label: 'Aproximar',
          palette: palette,
          onTap: onZoomIn,
          child: const Icon(Icons.add_rounded),
        ),
        _RoundButton(
          key: GenogramChromeKeys.zoomOut,
          label: 'Afastar',
          palette: palette,
          onTap: onZoomOut,
          child: const Icon(Icons.remove_rounded),
        ),
        _RoundButton(
          key: GenogramChromeKeys.fit,
          label: 'Ajustar à tela',
          palette: palette,
          wide: wide,
          onTap: onFit,
          child: wide
              ? const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.fit_screen_outlined),
                    SizedBox(width: 8),
                    Text('Ajustar à tela'),
                  ],
                )
              : const Icon(Icons.fit_screen_outlined),
        ),
      ],
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        theme,
        for (final w in zoom) ...[const SizedBox(width: 6), w],
      ],
    );
  }
}

// ── Legenda ────────────────────────────────────────────────────────────────────

/// Legenda das linhas de relação e dos símbolos (textos de hoje).
class GenogramLegend extends StatelessWidget {
  const GenogramLegend({
    super.key,
    required this.palette,
    this.columns = 2,
    this.color,
  });

  final GenogramPalette palette;
  final int columns;
  final Color? color;

  static const _items = [
    (GEmotion.close, 'Próxima/afeto (linha dupla)'),
    (GEmotion.distant, 'Distante (tracejada)'),
    (GEmotion.conflict, 'Conflito (ziguezague)'),
    (GEmotion.broken, 'Rompimento (com traços)'),
  ];

  static const note =
      'Estrutura inferida do parentesco informado. Símbolos: ▢ masculino · '
      '○ feminino · ◇ outro · ✕ falecido. Arraste para mover, use dois dedos '
      'para aproximar.';

  @override
  Widget build(BuildContext context) {
    final c = color ?? palette.barText;
    final text = TextStyle(fontSize: 10.5, height: 1.3, color: c);
    Widget item((GEmotion, String) i) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GenogramLinePreview(kind: i.$1, palette: palette),
            const SizedBox(width: 6),
            Flexible(child: Text(i.$2, style: text)),
          ],
        );
    return Column(
      key: GenogramChromeKeys.legend,
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (columns == 2)
          for (var i = 0; i < _items.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: item(_items[i])),
                  const SizedBox(width: 8),
                  Expanded(child: item(_items[i + 1])),
                ],
              ),
            )
        else
          for (final i in _items)
            Padding(padding: const EdgeInsets.only(bottom: 7), child: item(i)),
        const SizedBox(height: 2),
        Text(note, style: text.copyWith(fontSize: 9.5, color: c.withValues(alpha: 0.82))),
      ],
    );
  }
}

// ── Vazio ──────────────────────────────────────────────────────────────────────

/// Esboço tracejado de uma família, no fundo do desenho vazio.
class GenogramGhostDrawing extends StatelessWidget {
  const GenogramGhostDrawing({super.key, required this.palette});

  final GenogramPalette palette;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: const Size(220, 230),
        painter: _GhostPainter(palette.line.withValues(alpha: 0.55)),
      ),
    );
  }
}

class _GhostPainter extends CustomPainter {
  _GhostPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    void dashed(Offset a, Offset b) {
      final total = (b - a).distance;
      final u = (b - a) / total;
      for (var d = 0.0; d < total; d += 8) {
        canvas.drawLine(a + u * d, a + u * (d + 4).clamp(0, total), p);
      }
    }

    final w = size.width;
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(w * 0.3, 30), width: 40, height: 40),
            const Radius.circular(3)),
        p);
    canvas.drawCircle(Offset(w * 0.7, 30), 20, p);
    dashed(Offset(w * 0.3 + 20, 30), Offset(w * 0.7 - 20, 30));
    dashed(Offset(w * 0.5, 30), Offset(w * 0.5, 175));
    canvas.drawCircle(Offset(w * 0.5, 195), 20, p);
  }

  @override
  bool shouldRepaint(_GhostPainter old) => old.color != color;
}

/// Cartão do desenho vazio: a frase de hoje e o botão "Nova pessoa".
class GenogramEmptyCard extends StatelessWidget {
  const GenogramEmptyCard({
    super.key,
    required this.palette,
    required this.onAdd,
  });

  final GenogramPalette palette;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        color: palette.bar,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.barBorder),
        boxShadow: const [
          BoxShadow(
              color: Color(0x1A0D1B3D), blurRadius: 20, offset: Offset(0, 6)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Ainda não há pessoas registradas para desenhar o genograma.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.5, color: palette.barText),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              key: GenogramChromeKeys.emptyAdd,
              style: FilledButton.styleFrom(
                backgroundColor: palette.primary,
                foregroundColor: palette.onPrimary,
              ),
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Nova pessoa'),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Pessoa: folha (celular) e painel (web) ─────────────────────────────────────

/// Uma linha emocional da pessoa: o traço e a frase.
class GenogramPersonBond {
  const GenogramPersonBond({
    required this.kind,
    required this.from,
    required this.to,
  });

  final GEmotion kind;
  final String from;
  final String to;
}

List<GenogramPersonBond> genogramBondsOf(
  GenogramData data,
  String personId,
) {
  final byId = {for (final p in data.people) p.id: p};
  return [
    for (final e in emotionalRelations(data.relationships))
      if ((e.a == personId || e.b == personId) &&
          byId[e.a] != null &&
          byId[e.b] != null)
        GenogramPersonBond(
          kind: e.kind,
          from: genogramShortName(byId[e.a]!),
          to: genogramShortName(byId[e.b]!),
        ),
  ];
}

/// Conteúdo da pessoa: nome, parentesco em português, linhas emocionais e as
/// duas ações. [onClose] aparece só no painel da web.
class GenogramPersonCard extends StatelessWidget {
  const GenogramPersonCard({
    super.key,
    required this.person,
    required this.bonds,
    required this.palette,
    required this.showSensitiveNotice,
    required this.onEdit,
    required this.onDetails,
    required this.editKey,
    required this.detailsKey,
    this.onClose,
  });

  final GenogramPerson person;
  final List<GenogramPersonBond> bonds;
  final GenogramPalette palette;
  final bool showSensitiveNotice;
  final VoidCallback onEdit;
  final VoidCallback onDetails;
  final Key editKey;
  final Key detailsKey;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final subtitle = genogramPersonSubtitle(person);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            GenogramSymbolIcon(
              person: person,
              palette: GenogramPalette.of(
                  theme.brightness == Brightness.dark ? 1 : 0),
              size: 52,
              isPatient: person.relationshipToPatient == 'Paciente',
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(person.fullName.trim(),
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  if (subtitle.isNotEmpty)
                    Text(subtitle,
                        style: TextStyle(
                            fontSize: 13, color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
            if (onClose != null)
              IconButton(
                key: GenogramChromeKeys.panelClose,
                tooltip: 'Fechar',
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded),
              ),
          ],
        ),
        if (showSensitiveNotice && person.isSensitive) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.tertiaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_outline, size: 18, color: scheme.tertiary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Dados sensíveis',
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      Text(
                        'As informações foram ocultadas na visualização principal.',
                        style: TextStyle(
                            fontSize: 12.5, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        if (bonds.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final b in bonds)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: Row(
                children: [
                  GenogramLinePreview(
                      kind: b.kind, palette: palette, width: 44, height: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: scheme.onSurface),
                        children: [
                          TextSpan(
                              text: b.from,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700)),
                          TextSpan(text: ' ${genogramEmotionPhrase(b.kind)} '),
                          TextSpan(
                              text: b.to,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 12),
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            key: editKey,
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Editar pessoa'),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 48,
          child: OutlinedButton.icon(
            key: detailsKey,
            onPressed: onDetails,
            icon: const Icon(Icons.timeline_outlined),
            label: const Text('Ver vínculos e linha do tempo'),
          ),
        ),
      ],
    );
  }
}

// ── Painel lateral da web ──────────────────────────────────────────────────────

/// Visão geral: contagens, legenda e as pessoas por geração. Tocar numa pessoa
/// abre os dados dela no próprio painel.
class GenogramOverviewPanel extends StatelessWidget {
  const GenogramOverviewPanel({
    super.key,
    required this.data,
    required this.palette,
    required this.onSelect,
    this.showSensitiveCount = true,
  });

  /// O lado paciente não mostra a contagem de itens sensíveis.
  final bool showSensitiveCount;
  final GenogramData data;
  final GenogramPalette palette;
  final ValueChanged<String> onSelect;

  Widget _card(BuildContext context, {String? title, required Widget child}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0D0D1B3D), blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(title,
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
          ],
          child,
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, IconData icon, String label) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: scheme.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13),
          const SizedBox(width: 5),
          Text(label,
              style:
                  const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sensitive = data.people.where((p) => p.isSensitive).length +
        data.relationships.where((r) => r.isSensitive).length;
    final groups = genogramPeopleByGeneration(data);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _card(
          context,
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _chip(context, Icons.person_outline,
                  '${data.people.length} pessoa(s)'),
              _chip(context, Icons.link,
                  '${data.relationships.length} relação(ões)'),
              if (showSensitiveCount && sensitive > 0)
                _chip(context, Icons.lock_outline, '$sensitive sensível(is)'),
            ],
          ),
        ),
        _card(
          context,
          title: 'Legenda dos símbolos',
          child: GenogramLegend(
            palette: palette,
            columns: 1,
            color: scheme.onSurface,
          ),
        ),
        _card(
          context,
          title: 'Pessoas',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final entry in groups.entries) ...[
                if (genogramGenerationLabel(entry.key) != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 10, 0, 2),
                    child: Text(
                      genogramGenerationLabel(entry.key)!.toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                for (final p in entry.value)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => onSelect(p.id),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 4),
                        child: Row(
                          children: [
                            GenogramSymbolIcon(
                              person: p,
                              palette: GenogramPalette.of(
                                  scheme.brightness == Brightness.dark
                                      ? 1
                                      : 0),
                              size: 36,
                              isPatient: p.relationshipToPatient == 'Paciente',
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(genogramShortName(p),
                                      style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700)),
                                  Text(genogramPersonSubtitle(p),
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          color: scheme.onSurfaceVariant)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
