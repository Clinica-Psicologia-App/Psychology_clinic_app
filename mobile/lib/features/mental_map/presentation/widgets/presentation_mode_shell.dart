import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';

/// Invólucro de tela cheia para o modo apresentação.
///
/// Envolve [builder] em um [Scaffold] sem cabeçalho, escuta Esc para fechar
/// e exibe uma barra flutuante inferior com o interruptor 'Ocultar nome' e
/// o botão 'Sair da apresentação'.
class PresentationModeShell extends StatefulWidget {
  const PresentationModeShell({super.key, required this.builder});

  /// Recebe o contexto e o estado atual de ocultação do nome.
  final Widget Function(BuildContext context, bool hidePatientName) builder;

  @override
  State<PresentationModeShell> createState() => _PresentationModeShellState();
}

class _PresentationModeShellState extends State<PresentationModeShell> {
  bool _hide = false;
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardListener(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (e) {
        if (e is KeyDownEvent &&
            e.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        body: Stack(
          children: [
            Positioned.fill(child: widget.builder(context, _hide)),
            Positioned(
              bottom: MediaQuery.of(context).padding.bottom + 16,
              left: 16,
              right: 16,
              child: _ControlBar(
                hidePatientName: _hide,
                onToggle: (v) => setState(() => _hide = v),
                onExit: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ControlBar extends StatelessWidget {
  const _ControlBar({
    required this.hidePatientName,
    required this.onToggle,
    required this.onExit,
  });

  final bool hidePatientName;
  final ValueChanged<bool> onToggle;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.78),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tela cheia para mostrar na sessão. Esc para sair.',
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: Colors.white60),
            ),
            const SizedBox(height: 2),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch.adaptive(
                      value: hidePatientName,
                      onChanged: onToggle,
                      activeThumbColor: AppColors.blue,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Ocultar nome',
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: Colors.white),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: onExit,
                  style: TextButton.styleFrom(foregroundColor: Colors.white70),
                  child: const Text('Sair da apresentação'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
