import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../features/auth/presentation/psychologist_library_page.dart';
import '../../../features/patient_invitations/presentation/patient_invitation_routes.dart';
import '../../../features/patient_invitations/providers/patient_invitations_providers.dart';
import '../../../features/patients/presentation/patient_routes.dart';
import '../../../features/profile/domain/profile_role.dart';
import '../../../core/theme/app_colors.dart';
import '../desktop_psychologist/desktop_psychologist_shell.dart';

const _role = ProfileRole.psychologist;

/// Os quatro destinos da barra de baixo (celular).
List<String> get _destinations => [
      kPsychologistHomeLocation,
      PatientRoutes.list(_role),
      PatientInvitationRoutes.list(_role),
      PsychologistLibraryPage.location,
    ];

/// Casca da psicóloga no celular (< 768 px): barra de baixo nas telas de
/// primeiro nível. Nas demais (ficha, formulários, escolha de paciente) ela
/// não aparece.
class PsychologistMobileShell extends StatefulWidget {
  const PsychologistMobileShell({super.key, required this.child});

  /// O navegador das telas dela.
  final Widget child;

  @override
  State<PsychologistMobileShell> createState() =>
      _PsychologistMobileShellState();
}

class _PsychologistMobileShellState extends State<PsychologistMobileShell> {
  /// Destino da tela aberta; nulo fora do primeiro nível.
  int? _selected;

  int? _destinationOf(RouteMatchList matches) {
    final top = matches.last;
    // Uma tela de fora (Perfil) por cima da casca não muda o que está atrás.
    if (!isPsychologistLocation(top.matchedLocation)) return _selected;
    final extra =
        top is ImperativeRouteMatch ? top.matches.extra : matches.extra;
    // A lista aberta por um atalho é a escolha de paciente, não a de gestão.
    if (extra is PatientSelectionIntent &&
        extra != PatientSelectionIntent.none) {
      return null;
    }
    final index = _destinations.indexOf(top.matchedLocation);
    return index < 0 ? null : index;
  }

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);
    return ListenableBuilder(
      listenable: router.routerDelegate,
      builder: (context, _) {
        final matches = router.routerDelegate.currentConfiguration;
        if (matches.isNotEmpty) _selected = _destinationOf(matches);
        final media = MediaQuery.of(context);
        // Com o teclado aberto a barra sai, como ficaria atrás dele.
        final selected = media.viewInsets.bottom > 0 ? null : _selected;
        // Sem um Scaffold por fora: avisos e botões flutuantes continuam
        // sendo os de cada tela.
        return ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Column(
            children: [
              Expanded(
                child: MediaQuery(
                  // A área de baixo do aparelho passa a ser da barra.
                  data: selected == null
                      ? media
                      : media.removePadding(removeBottom: true),
                  child: widget.child,
                ),
              ),
              if (selected != null)
                // A barra de status fica no topo: aqui só vale o recuo de
                // baixo (senão a barra cresce).
                MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: _BottomBar(
                    selected: selected,
                    onSelected: (index) {
                      if (index != selected) router.go(_destinations[index]);
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _BottomBar extends ConsumerWidget {
  const _BottomBar({required this.selected, required this.onSelected});

  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // O mesmo número de convites aguardando aceite do cabeçalho.
    final pending = ref
            .watch(patientInvitationsListProvider)
            .valueOrNull
            ?.where((invitation) => invitation.isPending)
            .length ??
        0;
    const radius = BorderRadius.vertical(top: Radius.circular(22));

    Widget badge(Widget icon) => Badge(
          isLabelVisible: pending > 0,
          label: Text('$pending'),
          backgroundColor: AppColors.warningContainer,
          textColor: AppColors.onWarningContainer,
          child: icon,
        );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: NavigationBarTheme(
          data: NavigationBarTheme.of(context).copyWith(
            backgroundColor: scheme.surface,
            indicatorColor: AppColors.blue.withValues(alpha: 0.18),
            iconTheme: WidgetStateProperty.resolveWith(
              (states) => IconThemeData(
                size: 24,
                color: states.contains(WidgetState.selected)
                    ? AppColors.blue
                    : scheme.onSurfaceVariant,
              ),
            ),
            labelTextStyle: WidgetStateProperty.resolveWith(
              (states) => theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: states.contains(WidgetState.selected)
                    ? scheme.onSurface
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
          // Rótulos param em 1,3 para caber nos quatro destinos.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: NavigationBar(
              selectedIndex: selected,
              onDestinationSelected: onSelected,
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: 'Início',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.people_outline),
                  selectedIcon: Icon(Icons.people),
                  label: 'Pacientes',
                ),
                NavigationDestination(
                  icon: badge(const Icon(Icons.mark_email_unread_outlined)),
                  selectedIcon: badge(const Icon(Icons.mark_email_unread)),
                  label: 'Convites',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.library_books_outlined),
                  selectedIcon: Icon(Icons.library_books),
                  label: 'Biblioteca',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
