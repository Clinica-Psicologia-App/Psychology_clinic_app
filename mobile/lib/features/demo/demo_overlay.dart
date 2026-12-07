import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'demo_mode.dart';

/// Tarja fina no alto enquanto o modo exemplo está ligado.
/// A estrutura (coluna com o app no índice 1) não muda ao ligar/desligar,
/// para não perder a navegação.
class DemoOverlay extends ConsumerWidget {
  const DemoOverlay({super.key, required this.router, required this.child});

  final GoRouter router;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(demoModeProvider);
    return Column(
      children: [
        if (on)
          _Strip(
            onExit: () {
              ref.read(demoModeProvider.notifier).exit();
              router.go('/psychologist/patients');
            },
          )
        else
          const SizedBox.shrink(),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: on,
            child: child,
          ),
        ),
      ],
    );
  }
}

class _Strip extends StatelessWidget {
  const _Strip({required this.onExit});
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF7B5CF6);
    return Material(
      key: const Key('demo_strip'),
      color: bg,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          child: Row(
            children: [
              const Icon(Icons.science_outlined, size: 16, color: Colors.white),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Exemplo · dados fictícios; $kDemoNoticeShort',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                key: const Key('demo_exit'),
                onPressed: onExit,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  minimumSize: const Size(48, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text('Sair do exemplo'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const kDemoNoticeShort = 'nada é salvo';

/// Selo "Exemplo" (cabeçalho da ficha).
class DemoBadge extends StatelessWidget {
  const DemoBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('demo_badge'),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF7B5CF6),
          borderRadius: BorderRadius.circular(999),
        ),
        child: const Text('Exemplo',
            style: TextStyle(
                color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
      );
}
