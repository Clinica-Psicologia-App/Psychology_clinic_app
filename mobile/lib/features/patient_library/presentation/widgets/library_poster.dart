import 'package:flutter/material.dart';

import '../../../../core/theme/app_animations.dart';
import '../../domain/library_content.dart';
import 'library_cine_bar.dart';
import 'library_cover.dart';

/// Pôster 2:3 de uma obra: etiqueta do tipo, "NOVO", título sobre a capa,
/// marca de "em andamento" e legenda embaixo. Afunda ao toque.
class LibraryPoster extends StatefulWidget {
  const LibraryPoster({
    super.key,
    required this.item,
    required this.width,
    this.onTap,
    this.heroTag,
    this.titleSize = 13.5,
  });

  final LibraryItem item;
  final double width;
  final VoidCallback? onTap;

  /// Quando informado, a capa voa até a página da obra (uma por obra na tela).
  final Object? heroTag;
  final double titleSize;

  @override
  State<LibraryPoster> createState() => _LibraryPosterState();
}

class _LibraryPosterState extends State<LibraryPoster> {
  bool _pressed = false;

  void _press(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    Widget cover = LibraryCover(
        gradient: item.coverGradient, url: item.coverUrl, art: true);
    if (widget.heroTag != null && AppAnimations.shouldAnimate(context)) {
      cover = Hero(tag: widget.heroTag!, child: cover);
    }
    final caption = item.subtitle;
    final poster = AspectRatio(
      aspectRatio: 2 / 3,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          fit: StackFit.expand,
          children: [
            cover,
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.38, 1.0],
                  colors: [Colors.transparent, Color(0xC7000000)],
                ),
              ),
            ),
            if (item.badge != null)
              Positioned(
                top: 7,
                left: 7,
                right: item.isNew ? 54 : 7,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _Tag(text: item.badge!.toUpperCase()),
                ),
              ),
            if (item.isNew)
              const Positioned(
                top: 7,
                right: 7,
                child: _Tag(text: 'NOVO', color: LibraryCine.red),
              ),
            Positioned(
              left: 9,
              right: 9,
              bottom: item.progress == null ? 9 : 14,
              child: Text(
                item.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: widget.titleSize,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
            ),
            if (item.progress != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _Progress(value: item.progress!),
              ),
          ],
        ),
      ),
    );

    return SizedBox(
      width: widget.width,
      child: Semantics(
        button: true,
        label: [item.title, if (caption != null) caption].join(', '),
        excludeSemantics: true,
        onTap: widget.onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: (_) => _press(true),
          onTapCancel: () => _press(false),
          onTapUp: (_) => _press(false),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedScale(
                scale: _pressed ? 0.96 : 1,
                duration: AppAnimations.resolve(context, AppAnimations.fast),
                child: poster,
              ),
              if (caption != null) ...[
                const SizedBox(height: 6),
                Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: LibraryCine.text2,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color ?? const Color(0x990A0A10),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 9,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
      );
}

/// Barra de "em andamento" na base do pôster (marca de status, sem percentual
/// real: o banco guarda só o status da indicação).
class _Progress extends StatelessWidget {
  const _Progress({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) => Container(
        height: 5,
        color: Colors.white30,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: value.clamp(0.0, 1.0),
          child: Container(color: LibraryCine.teal),
        ),
      );
}
