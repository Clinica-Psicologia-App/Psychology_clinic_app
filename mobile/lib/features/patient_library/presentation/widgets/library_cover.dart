import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Capa de uma obra: imagem de rede (coverUrl) ou gradiente de fallback.
///
/// Cache em disco (via [CachedNetworkImage]) — sem isso, cada aparição da
/// capa (card da lista, detalhe, tela do paciente) refaria o download da
/// rede. Com a capa agora também no card da lista — potencialmente dezenas
/// por tela —, cache em memória sozinho não bastava para não pesar o scroll.
class LibraryCover extends StatelessWidget {
  const LibraryCover({
    super.key,
    required this.gradient,
    this.url,
    this.art = false,
  });

  final List<Color> gradient;
  final String? url;

  /// Sem imagem, desenha uma arte cinematográfica (brilho e anel) em vez do
  /// gradiente liso. Usada em "Filmes e séries" da paciente.
  final bool art;

  @override
  Widget build(BuildContext context) {
    final a = gradient.first;
    final b = gradient.length >= 2 ? gradient[1] : gradient.first;
    final Widget fallback = art
        ? _CoverArt(a: a, b: b)
        : DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [a, b],
              ),
            ),
          );
    if (url == null || url!.isEmpty) return fallback;
    return CachedNetworkImage(
      imageUrl: url!,
      fit: BoxFit.cover,
      fadeInDuration: const Duration(milliseconds: 150),
      errorWidget: (_, __, ___) => fallback,
      placeholder: (_, __) => fallback,
    );
  }
}

/// Arte de reserva: duas cores com brilho no canto e um anel discreto.
class _CoverArt extends StatelessWidget {
  const _CoverArt({required this.a, required this.b});

  final Color a;
  final Color b;

  @override
  Widget build(BuildContext context) {
    final light = Color.lerp(a, Colors.white, 0.5)!;
    return LayoutBuilder(builder: (context, c) {
      final ring = c.maxWidth * 0.72;
      return Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.hardEdge,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [a, b],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.56, -0.48),
                radius: 0.9,
                colors: [light.withValues(alpha: 0.85), Colors.transparent],
                stops: const [0, 0.55],
              ),
            ),
          ),
          Positioned(
            right: -ring * 0.18,
            top: -ring * 0.12,
            width: ring,
            height: ring,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2), width: 2),
              ),
            ),
          ),
        ],
      );
    });
  }
}
