import '../../../core/errors/app_exception.dart';
import '../../../core/errors/error_mapper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_animations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/mental_map_theme_preference.dart';
import '../../genogram/data/genogram_repository.dart';
import '../../genogram/domain/genogram_data.dart';
import '../../genogram/domain/genogram_layout_adapter.dart';
import '../../genogram/domain/genogram_person.dart';
import '../../genogram/domain/genogram_relationship_input.dart';
import '../../genogram/domain/genogram_relationship_type.dart';
import '../../genogram/presentation/genogram_routes.dart';
import '../../genogram/presentation/widgets/genogram_diagram_chrome.dart';
import '../../genogram/presentation/widgets/genogram_palette.dart';
import '../../genogram/presentation/widgets/motor_genogram_diagram.dart';
import '../../genogram/providers/genogram_providers.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';
import '../../profile/domain/profile_role.dart';
import '../providers/life_story_providers.dart';
import 'life_story_routes.dart';
import 'widgets/genogram_diagram.dart';
import '../../../shared/widgets/brand_loading.dart';

/// Chaves dos controles do diagrama (testes).
abstract final class GenogramDiagramPageKeys {
  static const listAndPanel = ValueKey('genograma-lista-e-painel');
  static const addPerson = ValueKey('genograma-nova-pessoa');
  static const relations = ValueKey('genograma-relacoes');
  static const addBond = ValueKey('genograma-novo-vinculo');
  static const editPerson = ValueKey('genograma-editar-pessoa');
  static const personDetail = ValueKey('genograma-ver-vinculos');
}

/// Resultado visual — Genograma gráfico (spec §36–38). Mostra a estrutura
/// familiar em gerações, com camadas ligáveis: relações emocionais (camada 2)
/// e destaque das figuras de cuidado (camada 3, visão do terapeuta).
class GenogramDiagramPage extends ConsumerStatefulWidget {
  const GenogramDiagramPage({
    super.key,
    required this.patientId,
    this.role = ProfileRole.psychologist,
  });

  final String patientId;
  final ProfileRole role;

  @override
  ConsumerState<GenogramDiagramPage> createState() =>
      _GenogramDiagramPageState();
}

class _GenogramDiagramPageState extends ConsumerState<GenogramDiagramPage> {
  bool _showBonds = false;
  bool _highlightCaregivers = false;
  bool _navigating = false;

  /// Pessoa aberta: a folha (celular) ou o painel lateral (web).
  String? _selectedId;

  final _view = GenogramViewController();

  bool get _isPatient => widget.role == ProfileRole.patient;

  /// Largura a partir da qual o desenho vai emoldurado, com painel lateral.
  static const _webWidth = 1024.0;

  /// Lista e painel: o acesso secundário (antes era a porta de entrada).
  Future<void> _openListAndPanel() async {
    if (_navigating || !mounted) return;
    setState(() => _navigating = true);
    try {
      await context.push(
        _isPatient
            ? GenogramRoutes.patientList
            : LifeStoryRoutes.genogramPanelFor(widget.patientId),
      );
      if (mounted) {
        ref.invalidate(genogramDataForPatientProvider(widget.patientId));
      }
    } finally {
      if (mounted) setState(() => _navigating = false);
    }
  }

  /// "+ Pessoa": o cadastro que já existe, sem fluxo novo.
  Future<void> _addPerson() async {
    if (_navigating || !mounted) return;
    setState(() => _navigating = true);
    try {
      await context.push(
        _isPatient
            ? GenogramRoutes.patientPersonCreate
            : GenogramRoutes.personCreateFor(widget.patientId),
      );
      if (mounted) {
        ref.invalidate(genogramDataForPatientProvider(widget.patientId));
      }
    } finally {
      if (mounted) setState(() => _navigating = false);
    }
  }

  void _toggleTheme(bool dark) {
    ref
        .read(visualThemeProvider.notifier)
        .choose(dark ? Brightness.light : Brightness.dark);
  }

  @override
  Widget build(BuildContext context) {
    // Claro é o padrão; o escuro é escolha da pessoa (mesma preferência do
    // Mapa mental).
    final dark = ref.watch(visualThemeProvider) == Brightness.dark;
    final themed = dark ? AppTheme.dark : AppTheme.light;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: dark ? 1 : 0),
      duration:
          AppAnimations.resolve(context, const Duration(milliseconds: 250)),
      builder: (context, t, _) {
        final pal = GenogramPalette.of(t);
        return Theme(
          data: themed,
          child: Scaffold(
            backgroundColor: pal.page,
            body: Column(
              children: [
                GenogramCompactHeader(
                  patientId: widget.patientId,
                  role: widget.role,
                  actions: [
                    PatientHeaderActionBtn(
                      label: 'Lista e painel',
                      icon: Icons.view_list_outlined,
                      onTap: _openListAndPanel,
                    ),
                  ],
                ),
                Expanded(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: _body(pal, t, dark, themed),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _body(GenogramPalette pal, double t, bool dark, ThemeData themed) {
    // Com vínculos estruturais explícitos, desenha pelo MOTOR (árvore
    // bilateral, linhagens). Sem eles, cai no desenho por inferência de papel.
    final gdataAsync =
        ref.watch(genogramDataForPatientProvider(widget.patientId));

    // Durante reload (após edição), mostra loader em vez do dado antigo.
    if (gdataAsync.isLoading) return const BrandLoader();

    final raw = gdataAsync.valueOrNull;
    final gdata = raw == null ? null : withInferredStructure(raw);
    if (gdata != null && MotorGenogramDiagram.hasStructure(gdata)) {
      return _drawing(gdata, pal, t, dark, themed);
    }
    return _fallbackBody(pal, t, dark);
  }

  // ── Desenho do motor ────────────────────────────────────────────────────────

  Widget _drawing(GenogramData gdata, GenogramPalette pal, double t, bool dark,
      ThemeData themed) {
    final web = MediaQuery.sizeOf(context).width >= _webWidth;
    final bondCount = emotionalRelations(gdata.relationships).length;
    GenogramPerson? selected;
    for (final p in gdata.people) {
      if (p.id == _selectedId) selected = p;
    }

    final diagram = MotorGenogramDiagram(
      data: gdata,
      showEmotional: _showBonds,
      onTapPerson: (id) => _openPerson(id, gdata, themed, pal),
      themeT: t,
      viewController: _view,
      focusPersonId: web ? null : _selectedId,
      fitPadding: web
          ? const EdgeInsets.fromLTRB(12, 12, 12, 64)
          : const EdgeInsets.fromLTRB(8, 8, 8, 60),
    );

    final stage = Column(
      children: [
        _toolbar(pal, bondCount, gdata),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: diagram),
              Positioned(
                right: web ? 12 : 10,
                bottom: 12,
                child: GenogramZoomControls(
                  palette: pal,
                  dark: dark,
                  wide: web,
                  onToggleTheme: () => _toggleTheme(dark),
                  onFit: _view.fit,
                  onZoomIn: () => _view.zoomBy(1.35),
                  onZoomOut: () => _view.zoomBy(0.74),
                ),
              ),
            ],
          ),
        ),
        if (!web) _legend(pal),
      ],
    );

    if (!web) return stage;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: pal.barBorder),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x140D1B3D),
                      blurRadius: 22,
                      offset: Offset(0, 6)),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: stage,
              ),
            ),
          ),
          const SizedBox(width: 16),
          SizedBox(
            width: 360,
            child: _sidePanel(gdata, selected, pal),
          ),
        ],
      ),
    );
  }

  Widget _sidePanel(
      GenogramData gdata, GenogramPerson? selected, GenogramPalette pal) {
    final child = selected == null
        ? GenogramOverviewPanel(
            key: const ValueKey('visao'),
            data: gdata,
            palette: pal,
            showSensitiveCount: !_isPatient,
            onSelect: (id) => setState(() => _selectedId = id),
          )
        : Container(
            key: ValueKey(selected.id),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              border:
                  Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            ),
            child: _personCard(gdata, selected, pal, onClose: () {
              setState(() => _selectedId = null);
            }),
          );
    return SingleChildScrollView(
      key: GenogramChromeKeys.sidePanel,
      padding: const EdgeInsets.only(bottom: 8),
      child: AnimatedSwitcher(
        duration:
            AppAnimations.resolve(context, const Duration(milliseconds: 200)),
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.02), end: Offset.zero)
                .animate(anim),
            child: child,
          ),
        ),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous, if (current != null) current],
        ),
        child: child,
      ),
    );
  }

  Widget _personCard(
    GenogramData gdata,
    GenogramPerson person,
    GenogramPalette pal, {
    VoidCallback? onClose,
    ValueChanged<_PersonAction>? onAction,
  }) {
    return GenogramPersonCard(
      person: person,
      bonds: genogramBondsOf(gdata, person.id),
      palette: pal,
      showSensitiveNotice: !_isPatient,
      editKey: GenogramDiagramPageKeys.editPerson,
      detailsKey: GenogramDiagramPageKeys.personDetail,
      onClose: onClose,
      onEdit: () => (onAction ?? (a) => _runAction(a, person.id))(
          _PersonAction.edit),
      onDetails: () => (onAction ?? (a) => _runAction(a, person.id))(
          _PersonAction.details),
    );
  }

  /// Toque num símbolo: no celular abre a folha da pessoa (o resto do desenho
  /// esmaece); no web troca o painel lateral para ela.
  Future<void> _openPerson(String personId, GenogramData gdata,
      ThemeData themed, GenogramPalette pal) async {
    if (_navigating || !mounted) return;
    GenogramPerson? person;
    for (final p in gdata.people) {
      if (p.id == personId) person = p;
    }
    if (person == null) return;
    if (MediaQuery.sizeOf(context).width >= _webWidth) {
      setState(() => _selectedId = personId);
      return;
    }
    setState(() => _selectedId = personId);
    final shown = person;
    final action = await showModalBottomSheet<_PersonAction>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: themed.colorScheme.surface,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      sheetAnimationStyle: AnimationStyle(
        duration: AppAnimations.resolve(context, AppAnimations.sheet),
        curve: Curves.easeOutCubic,
      ),
      builder: (sheetContext) => Theme(
        data: themed,
        child: SafeArea(
          child: SingleChildScrollView(
            key: GenogramChromeKeys.personSheet,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: _personCard(
              gdata,
              shown,
              pal,
              onAction: (a) => Navigator.of(sheetContext).pop(a),
            ),
          ),
        ),
      ),
    );
    if (mounted) setState(() => _selectedId = null);
    if (action == null || !mounted) return;
    await _runAction(action, personId);
  }

  /// Editar pessoa ou ver vínculos e linha do tempo: as telas que já existem.
  /// Ao voltar, revalida os dados do diagrama.
  Future<void> _runAction(_PersonAction action, String personId) async {
    if (_navigating || !mounted) return;
    setState(() => _navigating = true);
    try {
      final route = switch (action) {
        _PersonAction.edit => _isPatient
            ? GenogramRoutes.patientPersonEdit(personId)
            : GenogramRoutes.personEditFor(widget.patientId, personId),
        _PersonAction.details => _isPatient
            ? GenogramRoutes.patientPersonDetail(personId)
            : GenogramRoutes.personDetailFor(widget.patientId, personId),
      };
      await context.push(route);
      if (mounted) {
        ref.invalidate(genogramDataForPatientProvider(widget.patientId));
      }
    } finally {
      if (mounted) setState(() => _navigating = false);
    }
  }

  Future<void> _openAddBondSheet(BuildContext ctx, GenogramData gdata) async {
    await showModalBottomSheet<void>(
      context: ctx,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddEmotionalBondSheet(
        patientId: widget.patientId,
        people: gdata.people,
        repo: ref.read(genogramRepositoryProvider),
      ),
    );
    if (!mounted) return;
    ref.invalidate(genogramDataForPatientProvider(widget.patientId));
    if (_showBonds == false) setState(() => _showBonds = true);
  }

  /// Relações, + Pessoa e + Vínculo: numa linha; com texto grande descem de
  /// linha em vez de estourar.
  Widget _toolbar(GenogramPalette pal, int bondCount, GenogramData gdata) {
    final hasEmotional = bondCount > 0;
    return Container(
      width: double.infinity,
      color: pal.bgTop,
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 0,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _RelationsToggle(
            key: GenogramDiagramPageKeys.relations,
            palette: pal,
            active: _showBonds,
            count: bondCount,
            onChanged: (v) => setState(() => _showBonds = v),
          ),
          if (_showBonds && !hasEmotional)
            Text(
              'Nenhum vínculo ainda',
              style: TextStyle(fontSize: 11.5, color: pal.role),
            ),
          _AddBondButton(
            key: GenogramDiagramPageKeys.addPerson,
            palette: pal,
            label: 'Pessoa',
            onTap: _addPerson,
          ),
          Builder(
            builder: (ctx) => _AddBondButton(
              key: GenogramDiagramPageKeys.addBond,
              palette: pal,
              onTap: () => _openAddBondSheet(ctx, gdata),
            ),
          ),
        ],
      ),
    );
  }

  /// Legenda das linhas e dos símbolos: acompanha a camada de relações.
  Widget _legend(GenogramPalette pal) {
    final card = Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Color.alphaBlend(pal.bar, pal.bgBottom),
        border: Border(top: BorderSide(color: pal.barBorder)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: SafeArea(
        top: false,
        child: GenogramLegend(palette: pal),
      ),
    );
    final body = _showBonds ? card : const SizedBox(width: double.infinity);
    if (!AppAnimations.shouldAnimate(context)) return body;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: body,
    );
  }

  // ── Sem estrutura: vazio ou desenho por inferência ──────────────────────────

  Widget _fallbackBody(GenogramPalette pal, double t, bool dark) {
    final familyAsync = ref.watch(familyForPatientProvider(widget.patientId));
    // Camada de relações tipadas (mãe×pai, etc.), secundária no desenho antigo.
    final relationships = ref
            .watch(genogramRelationshipsForPatientProvider(widget.patientId))
            .valueOrNull ??
        const [];
    return familyAsync.when(
      loading: () => const BrandLoader(),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: OutlinedButton(
            onPressed: () =>
                ref.invalidate(familyForPatientProvider(widget.patientId)),
            child: const Text('Tentar de novo'),
          ),
        ),
      ),
      data: (people) {
        if (people.isEmpty) return _empty(pal, dark);
        // O desenho antigo tem cores próprias (traço escuro): no tema escuro
        // ele fica numa placa clara; o resto da tela segue o tema.
        return Column(
          children: [
            _bootstrapHint(pal, t),
            _controls(pal),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: pal.backdrop),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding: EdgeInsets.all(dark ? 10 : 0),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(dark ? 16 : 0),
                          child: Container(
                            width: double.infinity,
                            color: const Color(0xFFF3F5F9),
                            child: GenogramDiagram(
                              people: people,
                              relationships: relationships,
                              showBonds: _showBonds,
                              highlightCaregivers: _highlightCaregivers,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 10,
                      bottom: 12,
                      child: GenogramZoomControls(
                        palette: pal,
                        dark: dark,
                        showZoom: false,
                        onToggleTheme: () => _toggleTheme(dark),
                        onFit: () {},
                        onZoomIn: () {},
                        onZoomOut: () {},
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_showBonds) _bondLegend(pal),
          ],
        );
      },
    );
  }

  /// Genograma sem pessoas: o esboço do desenho, o tema e o botão "Nova pessoa"
  /// (a mesma ação do "+ Pessoa").
  Widget _empty(GenogramPalette pal, bool dark) {
    final web = MediaQuery.sizeOf(context).width >= _webWidth;
    return DecoratedBox(
      decoration: BoxDecoration(gradient: pal.backdrop),
      child: SafeArea(
        top: false,
        child: Stack(
          children: [
            Positioned(
              top: 12,
              right: 12,
              child: GenogramZoomControls(
                palette: pal,
                dark: dark,
                showZoom: false,
                onToggleTheme: () => _toggleTheme(dark),
                onFit: () {},
                onZoomIn: () {},
                onZoomOut: () {},
              ),
            ),
            Align(
              alignment: const Alignment(0, -0.45),
              child: GenogramGhostDrawing(palette: pal),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: web ? 380 : 520),
                  child: GenogramEmptyCard(palette: pal, onAdd: _addPerson),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bootstrapHint(GenogramPalette pal, double t) {
    return Material(
      color: Color.lerp(const Color(0xFFEAF3F2), const Color(0xFF12353F), t),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Row(
          children: [
            const Icon(Icons.account_tree_outlined,
                size: 18, color: AppColors.turquoise),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Estrutura inferida do parentesco. Para a árvore por '
                'linhagens, sugira os vínculos a partir dos papéis.',
                style: TextStyle(fontSize: 12.5, color: pal.barText),
              ),
            ),
            TextButton(
              onPressed: _navigating
                  ? null
                  : () async {
                      if (!mounted) return;
                      setState(() => _navigating = true);
                      try {
                        await context.push(
                          GenogramRoutes.bootstrapFor(widget.patientId),
                        );
                      } finally {
                        if (mounted) setState(() => _navigating = false);
                      }
                    },
              child: const Text('Sugerir vínculos'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _controls(GenogramPalette pal) {
    return Container(
      color: pal.bgTop,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          FilterChip(
            label: const Text('Mostrar relações'),
            selected: _showBonds,
            onSelected: (v) => setState(() => _showBonds = v),
            selectedColor: AppColors.turquoise.withValues(alpha: 0.18),
            checkmarkColor: AppColors.turquoise,
          ),
          FilterChip(
            label: const Text('Destacar figuras de cuidado'),
            selected: _highlightCaregivers,
            onSelected: (v) => setState(() => _highlightCaregivers = v),
            selectedColor: AppColors.turquoise.withValues(alpha: 0.18),
            checkmarkColor: AppColors.turquoise,
          ),
          _AddBondButton(
            key: GenogramDiagramPageKeys.addPerson,
            palette: pal,
            label: 'Pessoa',
            onTap: _addPerson,
          ),
        ],
      ),
    );
  }

  Widget _bondLegend(GenogramPalette pal) {
    return Container(
      width: double.infinity,
      color: Color.alphaBlend(pal.bar, pal.bgBottom),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      child: Wrap(
        spacing: 14,
        runSpacing: 4,
        children: [
          _LegendItem(
              color: pal.close,
              textColor: pal.barText,
              text: 'Próxima/afeto (linha dupla)'),
          _LegendItem(
              color: pal.distant,
              textColor: pal.barText,
              text: 'Distante (tracejada)'),
          _LegendItem(
              color: pal.conflict,
              textColor: pal.barText,
              text: 'Conflito (ziguezague)'),
          _LegendItem(
              color: pal.broken,
              textColor: pal.barText,
              text: 'Rompimento (com traços)'),
        ],
      ),
    );
  }
}

// ── Sheet: adicionar vínculo emocional ────────────────────────────────────────

class _AddEmotionalBondSheet extends StatefulWidget {
  const _AddEmotionalBondSheet({
    required this.patientId,
    required this.people,
    required this.repo,
  });

  final String patientId;
  final List<GenogramPerson> people;
  final GenogramRepository repo;

  @override
  State<_AddEmotionalBondSheet> createState() => _AddEmotionalBondSheetState();
}

class _AddEmotionalBondSheetState extends State<_AddEmotionalBondSheet> {
  String? _personAId;
  String? _personBId;
  GenogramRelationshipType _kind = GenogramRelationshipType.close;
  bool _saving = false;
  String? _error;

  static const _emotional = [
    (type: GenogramRelationshipType.close,    label: 'Próxima',     color: Color(0xFF2E7D6B), icon: Icons.favorite_border_rounded),
    (type: GenogramRelationshipType.distant,  label: 'Distante',    color: Color(0xFF6B7A90), icon: Icons.remove_circle_outline_rounded),
    (type: GenogramRelationshipType.conflict, label: 'Conflituosa', color: Color(0xFFB5651D), icon: Icons.bolt_rounded),
    (type: GenogramRelationshipType.ruptured, label: 'Rompida',     color: Color(0xFFB03A3A), icon: Icons.link_off_rounded),
  ];

  List<DropdownMenuItem<String>> _personItems({String? excludeId}) {
    return [
      for (final p in widget.people)
        if (p.id != excludeId)
          DropdownMenuItem(
            value: p.id,
            child: Text(
              p.nickname?.trim().isNotEmpty == true
                  ? p.nickname!.trim()
                  : p.fullName,
              overflow: TextOverflow.ellipsis,
            ),
          ),
    ];
  }

  Future<void> _save() async {
    if (_personAId == null || _personBId == null) {
      setState(() => _error = 'Selecione as duas pessoas.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      final ctx = await widget.repo.resolvePatientContext(
        patientId: widget.patientId,
      );
      await widget.repo.createRelationship(
        clinicId: ctx.clinicId,
        patientId: ctx.patientId,
        input: GenogramRelationshipInput(
          personAId: _personAId!,
          personBId: _personBId!,
          relationshipType: _kind,
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e is AppException ? userMessageFor(e) : 'Não foi possível salvar. Tente novamente.'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Novo vínculo emocional',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 4),
          const Text(
            'Registre a qualidade da relação entre duas pessoas do genograma.',
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 20),
          // ── Tipo ──
          const Text('Tipo de vínculo',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in _emotional)
                _KindChip(
                  label: e.label,
                  icon: e.icon,
                  color: e.color,
                  selected: _kind == e.type,
                  onTap: () => setState(() => _kind = e.type),
                ),
            ],
          ),
          const SizedBox(height: 20),
          // ── Pessoas ──
          const Text('Pessoas envolvidas',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _personAId,
                  decoration: const InputDecoration(labelText: 'Pessoa A'),
                  items: _personItems(excludeId: _personBId),
                  onChanged: (v) => setState(() => _personAId = v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _personBId,
                  decoration: const InputDecoration(labelText: 'Pessoa B'),
                  items: _personItems(excludeId: _personAId),
                  onChanged: (v) => setState(() => _personBId = v),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
          ],
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(backgroundColor: AppColors.turquoise),
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Salvar vínculo'),
            ),
          ),
        ],
      ),
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip({
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.12) : const Color(0xFFF5F7FA),
          border: Border.all(
            color: selected ? color : Colors.transparent,
            width: 1.5,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: selected ? color : AppColors.textMuted),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? color : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.text,
    required this.textColor,
  });
  final Color color;
  final Color textColor;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 16, height: 3, color: color),
        const SizedBox(width: 6),
        Text(text, style: TextStyle(fontSize: 11, color: textColor)),
      ],
    );
  }
}

/// Alternador das relações emocionais — pílula animada com estado claro:
/// ligado mostra o olho aberto, a cor da marca e a contagem de vínculos.
class _RelationsToggle extends StatelessWidget {
  const _RelationsToggle({
    super.key,
    required this.palette,
    required this.active,
    required this.count,
    required this.onChanged,
  });

  final GenogramPalette palette;
  final bool active;
  final int count;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final pal = palette;
    final fast = AppAnimations.resolve(context, const Duration(milliseconds: 220));
    final badgeText =
        pal.relOnBorder.computeLuminance() > 0.4 ? pal.onPrimary : Colors.white;
    return Semantics(
      button: true,
      toggled: active,
      label: 'Mostrar relações',
      onTap: () => onChanged(!active),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => onChanged(!active),
          // Alvo de toque de 48 px; a pílula desenhada continua do mesmo tamanho.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Center(
              widthFactor: 1,
              child: AnimatedContainer(
                duration: fast,
                curve: Curves.easeOut,
                padding: const EdgeInsets.fromLTRB(11, 8, 11, 8),
                decoration: BoxDecoration(
                  color: active ? pal.relOn : pal.bar,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: active ? pal.relOnBorder : pal.barBorder,
                    width: active ? 1.5 : 1.2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: fast,
                      transitionBuilder: (child, anim) => ScaleTransition(
                        scale: anim,
                        child: FadeTransition(opacity: anim, child: child),
                      ),
                      child: Icon(
                        active
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                        key: ValueKey(active),
                        size: 16,
                        color: active ? pal.relOnText : pal.role,
                      ),
                    ),
                    const SizedBox(width: 6),
                    AnimatedDefaultTextStyle(
                      duration: fast,
                      // Herda a fonte do tema (antes caía na fonte do sistema).
                      style: (Theme.of(context).textTheme.bodyMedium ??
                              const TextStyle())
                          .copyWith(
                        fontSize: 12.5,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                        color: active ? pal.relOnText : pal.barText,
                      ),
                      child: const Text('Relações'),
                    ),
                    if (count > 0) ...[
                      const SizedBox(width: 6),
                      AnimatedContainer(
                        duration: fast,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: active ? pal.relOnBorder : pal.barBorder,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: active ? badgeText : pal.barText,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ação de adicionar vínculo — botão tonal, par visual do alternador.
class _AddBondButton extends StatelessWidget {
  const _AddBondButton({
    super.key,
    required this.palette,
    required this.onTap,
    this.label = 'Vínculo',
  });

  final GenogramPalette palette;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Adicionar ${label.toLowerCase()}',
      // Com excludeSemantics o toque do InkWell some: a ação vai aqui.
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          // Alvo de toque de 48 px; a pílula desenhada continua do mesmo tamanho.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Center(
              widthFactor: 1,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
                decoration: BoxDecoration(
                  color: palette.primary,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 16, color: palette.onPrimary),
                    const SizedBox(width: 4),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: palette.onPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _PersonAction { edit, details }
