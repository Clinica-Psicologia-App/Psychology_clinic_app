import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_animations.dart';
import '../../../features/patient_invitations/presentation/patient_invitation_routes.dart';
import '../../../features/patient_invitations/providers/patient_invitations_providers.dart';
import '../../../features/patients/presentation/patient_routes.dart';
import '../../../features/profile/domain/profile_role.dart';
import '../desktop_psychologist/desktop_psychologist_shell.dart';
import 'app_bottom_menu.dart';

const _role = ProfileRole.psychologist;

/// Os dois destinos do menu inferior (celular); no meio, a ação "Novo
/// paciente". Pacientes abre por "Ver todos".
List<String> get _destinations => [
      kPsychologistHomeLocation,
      PatientInvitationRoutes.list(_role),
    ];

/// O mesmo tempo da troca de tela do tema.
const _transition = Duration(milliseconds: 300);

/// Casca da psicóloga no celular (< 768 px): menu inferior nas telas de
/// primeiro nível. Nas demais (ficha, formulários, escolha de paciente) ele
/// não aparece.
///
/// As telas ocupam sempre a altura toda e as de primeiro nível reservam o
/// espaço do menu ([PsychologistMenuSpace]); por isso nenhuma muda de tamanho
/// no meio de uma troca. O menu fica por cima e sai ou volta junto com a
/// tela, como se fosse parte dela.
class PsychologistMobileShell extends StatefulWidget {
  const PsychologistMobileShell({super.key, required this.child});

  /// O navegador das telas dela.
  final Widget child;

  @override
  State<PsychologistMobileShell> createState() =>
      _PsychologistMobileShellState();
}

class _PsychologistMobileShellState extends State<PsychologistMobileShell>
    with SingleTickerProviderStateMixin {
  /// Destino da tela aberta; nulo fora do primeiro nível.
  int? _selected;

  /// Último destino: é o que o menu mostra enquanto sai.
  int _shown = 0;

  /// 0 = menu no lugar; 1 = fora da tela.
  late final AnimationController _leave =
      AnimationController(vsync: this, duration: _transition);

  /// Quanto a tela que entra já cobriu o menu (as curvas da troca de tela).
  late final Animation<double> _opacity = Tween<double>(begin: 1, end: 0)
      .animate(CurvedAnimation(
    parent: _leave,
    curve: AppAnimations.enterCurve,
    reverseCurve: AppAnimations.exitCurve,
  ));

  /// O recuo da tela que fica embaixo, o mesmo da troca de tela.
  late final Animation<Offset> _offset =
      Tween<Offset>(begin: Offset.zero, end: const Offset(-0.04, 0)).animate(
    CurvedAnimation(parent: _leave, curve: AppAnimations.standardCurve),
  );

  GoRouterDelegate? _delegate;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final delegate = GoRouter.of(context).routerDelegate;
    if (delegate == _delegate) return;
    _delegate?.removeListener(_onRoute);
    _delegate = delegate..addListener(_onRoute);
    // A primeira tela já nasce com o menu no lugar (ou sem ele).
    _read();
    _leave.value = _selected == null ? 1 : 0;
  }

  @override
  void dispose() {
    _delegate?.removeListener(_onRoute);
    _leave.dispose();
    super.dispose();
  }

  void _read() {
    final matches = _delegate!.currentConfiguration;
    if (matches.isEmpty) return;
    _selected = _destinationOf(matches);
    _shown = _selected ?? _shown;
  }

  void _onRoute() {
    if (!mounted) return;
    setState(_read);
    final hide = _selected == null;
    if (!AppAnimations.shouldAnimate(context)) {
      _leave.value = hide ? 1 : 0;
    } else if (hide) {
      _leave.forward();
    } else {
      _leave.reverse();
    }
  }

  int? _destinationOf(RouteMatchList matches) {
    final top = matches.last;
    // Uma tela de fora (Perfil) por cima da casca não muda o que está atrás.
    if (!isPsychologistLocation(top.matchedLocation)) return _selected;
    final index = _destinations.indexOf(top.matchedLocation);
    return index < 0 ? null : index;
  }

  @override
  Widget build(BuildContext context) {
    // Com o teclado aberto o menu sai na hora, como ficaria atrás dele.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    // Sem um Scaffold por fora: avisos e botões flutuantes continuam
    // sendo os de cada tela.
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Stack(
        children: [
          // Cada um na sua camada: mover o menu não repinta a tela.
          Positioned.fill(
            child: RepaintBoundary(
              child: _MenuScope(
                height: keyboard ? 0 : AppBottomMenu.heightOf(context),
                child: widget.child,
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _leave,
                // A barra de status fica no topo: aqui só vale o recuo de
                // baixo (senão a barra cresce).
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: _Menu(
                    selected: _shown,
                    onSelected: (index) {
                      if (index != _selected) {
                        GoRouter.of(context).go(_destinations[index]);
                      }
                    },
                  ),
                ),
                builder: (context, menu) {
                  final leaving = _selected == null;
                  if (keyboard || (leaving && _leave.value == 1)) {
                    return const SizedBox.shrink();
                  }
                  // Saindo, não recebe toque nem é lido.
                  return IgnorePointer(
                    ignoring: leaving,
                    child: ExcludeSemantics(
                      excluding: leaving,
                      child: SlideTransition(
                        position: _offset,
                        child: FadeTransition(opacity: _opacity, child: menu),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Quanto o menu inferior ocupa nas telas da casca.
class _MenuScope extends InheritedWidget {
  const _MenuScope({required this.height, required super.child});

  final double height;

  @override
  bool updateShouldNotify(_MenuScope old) => old.height != height;
}

/// Reserva, numa tela de primeiro nível, o espaço do menu inferior. O espaço é
/// da tela (e não da casca), para ela ter o mesmo tamanho com o menu saindo,
/// voltando ou parado. Fora da casca (desktop, admin) não ocupa nada.
class PsychologistMenuSpace extends StatelessWidget {
  const PsychologistMenuSpace({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final height =
        context.dependOnInheritedWidgetOfExactType<_MenuScope>()?.height ?? 0;
    final media = MediaQuery.of(context);
    final theme = Theme.of(context);
    // O botão do meio passa da borda do menu: o aviso sobe acima dele.
    final raised = height == 0 ? 0.0 : AppBottomActionMenu.overhang;
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: Column(
        children: [
          Expanded(
            child: MediaQuery(
              // A área de baixo do aparelho passa a ser do menu.
              data: height == 0
                  ? media
                  : media.removePadding(removeBottom: true),
              child: Theme(
                data: theme.copyWith(
                  snackBarTheme: theme.snackBarTheme.copyWith(
                    insetPadding: EdgeInsets.fromLTRB(15, 5, 15, 10 + raised),
                  ),
                ),
                child: child,
              ),
            ),
          ),
          SizedBox(height: height),
        ],
      ),
    );
  }
}

/// O menu inferior com o contador de convites.
class _Menu extends ConsumerWidget {
  const _Menu({required this.selected, required this.onSelected});

  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // O mesmo número de convites aguardando aceite do cabeçalho.
    final pending = ref
            .watch(patientInvitationsListProvider)
            .valueOrNull
            ?.where((invitation) => invitation.isPending)
            .length ??
        0;

    return AppBottomActionMenu(
      selected: selected,
      onSelected: onSelected,
      action: AppBottomMenuAction(
        label: 'Novo paciente',
        onTap: () => GoRouter.of(context).push(PatientRoutes.create(_role)),
      ),
      items: [
        const AppBottomMenuItem(
          label: 'Início',
          constellation: AppConstellation.home,
        ),
        AppBottomMenuItem(
          label: 'Convites',
          constellation: AppConstellation.mail,
          badge: pending,
          semanticsLabel: switch (pending) {
            0 => 'Convites',
            1 => 'Convites, 1 pendente',
            _ => 'Convites, $pending pendentes',
          },
        ),
      ],
    );
  }
}
