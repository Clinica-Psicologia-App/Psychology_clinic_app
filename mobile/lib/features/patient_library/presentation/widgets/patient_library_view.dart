import 'package:flutter/material.dart';

import '../../../../core/theme/app_animations.dart';
import '../../../../core/theme/app_breakpoints.dart';
import '../../domain/library_content.dart';
import 'library_cine_bar.dart';
import 'library_cover.dart';
import 'library_poster.dart';

export 'library_cine_bar.dart' show LibraryBackButton, LibraryCine;

/// Etiqueta do destaque ("Hero") que liga a capa da lista à página da obra.
Object libraryCoverHeroTag(String indicationId) => 'capa-$indicationId';

/// Biblioteca no estilo streaming: fundo escuro fixo, destaque em sangria,
/// prateleiras de pôsteres 2:3 e cabeçalho translúcido que fica sólido ao
/// rolar. É uma experiência de mídia imersiva, independente do tema do app.
class PatientLibraryView extends StatefulWidget {
  const PatientLibraryView({
    super.key,
    required this.content,
    this.onItemTap,
    this.onHeroTap,
    this.title = 'Filmes e séries',
  });

  final LibraryContent content;
  final void Function(LibraryItem item)? onItemTap;
  final VoidCallback? onHeroTap;
  final String title;

  @override
  State<PatientLibraryView> createState() => _PatientLibraryViewState();
}

class _PatientLibraryViewState extends State<PatientLibraryView> {
  static const _solidAfter = 120.0;

  final _scroll = ScrollController();
  bool _solid = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final solid = _scroll.offset > _solidAfter;
    if (solid != _solid) setState(() => _solid = solid);
  }

  @override
  Widget build(BuildContext context) {
    final wide = AppBreakpoints.isWide(context);
    final content = widget.content;
    // "Continue assistindo" (prateleira paisagem) vai à direita do destaque na
    // web; no celular é a primeira prateleira.
    final continueRow = wide
        ? content.rows
            .where((r) => r.layout == LibraryRowLayout.landscape)
            .firstOrNull
        : null;
    final rows = [
      for (final r in content.rows)
        if (r != continueRow) r,
    ];

    // Uma capa por obra voa até a página; o destaque tem a vez dela.
    final claimed = <String>{if (content.hero.id != null) content.hero.id!};
    final tagged = <LibraryItem>{};
    for (final r in [if (continueRow != null) continueRow, ...rows]) {
      for (final it in r.items) {
        if (claimed.add(it.id)) tagged.add(it);
      }
    }

    final pad = wide ? 48.0 : 16.0;
    return ColoredBox(
      color: LibraryCine.bg,
      child: Stack(
        children: [
          ListView(
            controller: _scroll,
            padding: EdgeInsets.zero,
            children: [
              _Hero(
                hero: content.hero,
                wide: wide,
                onTap: widget.onHeroTap,
                side: continueRow == null
                    ? null
                    : _HeroSide(
                        row: continueRow,
                        tagged: tagged,
                        onItemTap: widget.onItemTap,
                      ),
              ),
              const SizedBox(height: 22),
              for (final row in rows) ...[
                _Shelf(
                  row: row,
                  pad: pad,
                  wide: wide,
                  tagged: tagged,
                  onItemTap: widget.onItemTap,
                ),
                const SizedBox(height: 22),
              ],
              const SizedBox(height: 6),
            ],
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LibraryCineBar(title: widget.title, solid: _solid),
          ),
        ],
      ),
    );
  }
}

// ── Destaque ────────────────────────────────────────────────────────────────

class _Hero extends StatelessWidget {
  const _Hero({
    required this.hero,
    required this.wide,
    this.onTap,
    this.side,
  });

  final LibraryHero hero;
  final bool wide;
  final VoidCallback? onTap;
  final Widget? side;

  @override
  Widget build(BuildContext context) {
    final tall = MediaQuery.sizeOf(context).height >= 800;
    final height = wide ? 430.0 : (tall ? 560.0 : 480.0);
    final sidePad = wide ? 48.0 : 20.0;

    Widget cover = LibraryCover(
        gradient: hero.coverGradient, url: hero.coverUrl, art: true);
    if (hero.id != null && AppAnimations.shouldAnimate(context)) {
      cover = Hero(tag: libraryCoverHeroTag(hero.id!), child: cover);
    }

    final text = Column(
      crossAxisAlignment:
          wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hero.eyebrow != null) ...[
          _Eyebrow(text: hero.eyebrow!),
          const SizedBox(height: 12),
        ],
        Text(
          hero.title,
          textAlign: wide ? TextAlign.start : TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: wide ? 46 : (tall ? 34 : 29),
            fontWeight: FontWeight.w800,
            height: 1.08,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          hero.tagline,
          textAlign: wide ? TextAlign.start : TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Color(0xFFE4E6EE),
            fontSize: 14.5,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 18),
        _HeroButtons(wide: wide, onTap: onTap),
      ],
    );

    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          cover,
          if (wide)
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: [0.0, 0.32, 0.7],
                  colors: [
                    LibraryCine.bg,
                    Color(0xD10A0A10),
                    Color(0x1A0A0A10),
                  ],
                ),
              ),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.28, 0.66, 0.97],
                colors: [
                  Color(0x0D0A0A10),
                  Color(0xB80A0A10),
                  LibraryCine.bg,
                ],
              ),
            ),
          ),
          Positioned(
            left: sidePad,
            right: wide ? null : sidePad,
            bottom: wide ? 22 : 8,
            child: wide
                ? ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: text,
                  )
                : text,
          ),
          if (side != null)
            Positioned(right: sidePad, bottom: 18, child: side!),
        ],
      ),
    );
  }
}

class _HeroButtons extends StatelessWidget {
  const _HeroButtons({required this.wide, this.onTap});

  final bool wide;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final avail = wide ? 380.0 : c.maxWidth;
      final half = ((avail - 10) / 2).clamp(0.0, 400.0);
      return SizedBox(
        width: wide ? 380 : double.infinity,
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            _HeroButton(
              icon: Icons.play_arrow_rounded,
              label: 'Assistir',
              filled: true,
              minWidth: half,
              onTap: onTap,
            ),
            _HeroButton(
              icon: Icons.info_outline_rounded,
              label: 'Detalhes',
              filled: false,
              minWidth: half,
              onTap: onTap,
            ),
          ],
        ),
      );
    });
  }
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0x990A0A10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: LibraryCine.teal.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lightbulb_outline,
              size: 13, color: LibraryCine.tealText),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text.toUpperCase(),
              style: const TextStyle(
                color: LibraryCine.tealText,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroButton extends StatelessWidget {
  const _HeroButton({
    required this.icon,
    required this.label,
    required this.filled,
    required this.minWidth,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool filled;
  final double minWidth;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? LibraryCine.bg : Colors.white;
    return Material(
      color: filled ? LibraryCine.teal : const Color(0x29FFFFFF),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: filled
            ? BorderSide.none
            : const BorderSide(color: Color(0x38FFFFFF)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: minWidth, minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 22, color: fg),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    color: fg,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Continue assistindo" à direita do destaque (web).
class _HeroSide extends StatelessWidget {
  const _HeroSide({required this.row, required this.tagged, this.onItemTap});

  final LibraryRow row;
  final Set<LibraryItem> tagged;
  final void Function(LibraryItem item)? onItemTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          row.title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final it in row.items.take(3)) ...[
              LibraryPoster(
                item: it,
                width: 124,
                titleSize: 12.5,
                heroTag:
                    tagged.contains(it) ? libraryCoverHeroTag(it.id) : null,
                onTap: onItemTap == null ? null : () => onItemTap!(it),
              ),
              const SizedBox(width: 10),
            ],
          ],
        ),
      ],
    );
  }
}

// ── Prateleira ──────────────────────────────────────────────────────────────

class _Shelf extends StatelessWidget {
  const _Shelf({
    required this.row,
    required this.pad,
    required this.wide,
    required this.tagged,
    this.onItemTap,
  });

  final LibraryRow row;
  final double pad;
  final bool wide;
  final Set<LibraryItem> tagged;
  final void Function(LibraryItem item)? onItemTap;

  @override
  Widget build(BuildContext context) {
    final posterW = wide ? 158.0 : 122.0;
    // Altura: pôster 2:3 + legenda (cresce com o texto grande).
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final height = posterW * 1.5 + 6 + 18 * scale + 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                row.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (row.subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(
                    row.subtitle!,
                    style: const TextStyle(
                      color: LibraryCine.text2,
                      fontSize: 12.5,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (wide)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final it in row.items)
                  LibraryPoster(
                    item: it,
                    width: posterW,
                    titleSize: 15,
                    heroTag:
                        tagged.contains(it) ? libraryCoverHeroTag(it.id) : null,
                    onTap: onItemTap == null ? null : () => onItemTap!(it),
                  ),
              ],
            ),
          )
        else
          SizedBox(
            height: height,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: pad),
              itemCount: row.items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final it = row.items[i];
                return LibraryPoster(
                  item: it,
                  width: posterW,
                  titleSize: 13.5,
                  heroTag:
                      tagged.contains(it) ? libraryCoverHeroTag(it.id) : null,
                  onTap: onItemTap == null ? null : () => onItemTap!(it),
                );
              },
            ),
          ),
      ],
    );
  }
}
