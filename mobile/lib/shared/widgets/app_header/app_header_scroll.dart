import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_breakpoints.dart';
import 'app_header.dart';

export 'app_header.dart';

/// Encolhe o cabeçalho de aberto até a barra, preso no topo.
class _AppHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _AppHeaderDelegate({
    required this.header,
    required this.minExtent,
    required this.maxExtent,
  });

  final AppHeader header;

  @override
  final double minExtent;

  @override
  final double maxExtent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final range = maxExtent - minExtent;
    final t = range <= 0 ? 0.0 : (shrinkOffset / range).clamp(0.0, 1.0);
    return AppHeaderCollapse(
      t: t,
      child: SizedBox.expand(child: header),
    );
  }

  @override
  bool shouldRebuild(_AppHeaderDelegate old) =>
      old.header != header ||
      old.minExtent != minExtent ||
      old.maxExtent != maxExtent;
}

SliverPersistentHeader _pinned(
  BuildContext context,
  AppHeader header,
  double width,
) {
  final min = header.collapsedExtent(context);
  return SliverPersistentHeader(
    pinned: true,
    delegate: _AppHeaderDelegate(
      header: header,
      minExtent: min,
      maxExtent: math.max(min, header.expandedExtent(context, width)),
    ),
  );
}

/// Cabeçalho dentro de um `CustomScrollView`.
///
/// No celular fica preso no topo e encolhe com a rolagem. Em telas largas (e
/// com um widget que não é um [AppHeaderSource]) rola junto, como antes.
class SliverAppHeader extends StatelessWidget {
  const SliverAppHeader({super.key, required this.header});

  final Widget header;

  @override
  Widget build(BuildContext context) {
    final source = header;
    if (source is! AppHeaderSource || AppBreakpoints.isWide(context)) {
      return SliverToBoxAdapter(child: header);
    }
    return SliverLayoutBuilder(
      builder: (context, constraints) => Consumer(
        builder: (context, ref, _) => _pinned(
          context,
          (source as AppHeaderSource).resolve(context, ref),
          constraints.crossAxisExtent,
        ),
      ),
    );
  }
}

/// Cabeçalho sobre um corpo com rolagem própria: rolar o corpo encolhe o
/// cabeçalho primeiro (o corpo ocupa sempre o resto da tela).
class AppHeaderScroll extends StatelessWidget {
  const AppHeaderScroll({super.key, required this.header, required this.body});

  final Widget header;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final source = header;
    if (source is! AppHeaderSource || AppBreakpoints.isWide(context)) {
      return CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: header),
          SliverFillRemaining(hasScrollBody: true, child: body),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) => Consumer(
        builder: (context, ref, _) {
          final resolved = (source as AppHeaderSource).resolve(context, ref);
          return NestedScrollView(
            headerSliverBuilder: (context, _) => [
              SliverOverlapAbsorber(
                handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                  context,
                ),
                sliver: _pinned(context, resolved, constraints.maxWidth),
              ),
            ],
            // O corpo começa logo abaixo da barra encolhida.
            body: Padding(
              padding: EdgeInsets.only(
                top: resolved.collapsedExtent(context),
              ),
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: body,
              ),
            ),
          );
        },
      ),
    );
  }
}
