import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../genogram/data/genogram_repository.dart';
import '../../genogram/domain/genogram_data.dart';
import '../../genogram/domain/genogram_layout_adapter.dart';
import '../../genogram/domain/genogram_person.dart';
import '../../genogram/domain/genogram_relationship_input.dart';
import '../../genogram/domain/genogram_relationship_type.dart';
import '../../genogram/presentation/genogram_routes.dart';
import '../../genogram/presentation/widgets/motor_genogram_diagram.dart';
import '../../genogram/providers/genogram_providers.dart';
import '../../profile/domain/profile_role.dart';
import '../providers/life_story_providers.dart';
import 'life_story_routes.dart';
import 'widgets/genogram_diagram.dart';
import '../../../shared/widgets/brand_loading.dart';
import '../../../shared/widgets/app_header/app_form_bar.dart';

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

  bool get _isPatient => widget.role == ProfileRole.patient;

  /// "Lista e painel" no topo: com texto na tela larga; só o ícone (com o nome
  /// no leitor de tela e na dica) quando falta largura (360 px ou texto 1,3).
  Widget _listAndPanelAction() {
    final media = MediaQuery.of(context);
    final compact = media.size.width < 380 || media.textScaler.scale(10) > 11.5;
    if (compact) {
      return IconButton(
        key: GenogramDiagramPageKeys.listAndPanel,
        onPressed: _openListAndPanel,
        tooltip: 'Lista e painel',
        icon: const Icon(Icons.view_list_outlined),
      );
    }
    return TextButton.icon(
      key: GenogramDiagramPageKeys.listAndPanel,
      onPressed: _openListAndPanel,
      icon: const Icon(Icons.view_list_outlined, size: 18),
      label: const Text('Lista e painel'),
    );
  }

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppFormBar(
        title: 'Genograma',
        role: widget.role,
        actions: [
          _listAndPanelAction(),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    // Com vínculos estruturais explícitos, desenha pelo MOTOR (árvore
    // bilateral, linhagens). Sem eles, cai no desenho por inferência de papel.
    final gdataAsync =
        ref.watch(genogramDataForPatientProvider(widget.patientId));

    // Durante reload (após edição), mostra loader em vez do dado antigo.
    if (gdataAsync.isLoading) return const BrandLoader();

    final raw = gdataAsync.valueOrNull;
    final gdata = raw == null ? null : withInferredStructure(raw);
    if (gdata != null && MotorGenogramDiagram.hasStructure(gdata)) {
      final bondCount = emotionalRelations(gdata.relationships).length;
      return Column(
        children: [
          _motorControls(bondCount: bondCount, gdata: gdata),
          Expanded(
            child: Container(
              width: double.infinity,
              color: const Color(0xFFF3F5F9),
              child: MotorGenogramDiagram(
                data: gdata,
                showEmotional: _showBonds,
                onTapPerson: _openPerson,
              ),
            ),
          ),
          if (_showBonds) _bondLegend(),
          _note(),
        ],
      );
    }
    return _fallbackBody();
  }

  Widget _fallbackBody() {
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
        if (people.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(28),
              child: Text(
                'Ainda não há pessoas registradas para desenhar o genograma.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          );
        }
        return Column(
          children: [
            _bootstrapHint(),
            _controls(),
            Expanded(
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
            if (_showBonds) _bondLegend(),
            _note(),
          ],
        );
      },
    );
  }

  /// Toque num símbolo do motor → abre o detalhe STANDALONE daquela pessoa
  /// (rota de topo, não reconstrói StaffPatientGenogramPage — evita o crash de
  /// GlobalKey ao cruzar de branch), com os vínculos e a linha do tempo dela.
  /// Da tela de detalhe dá para editar ou ir direto a um evento registrado.
  /// Ao voltar, revalida os dados do diagrama.
  Future<void> _openPerson(String personId) async {
    if (_navigating || !mounted) return;
    GenogramPerson? person;
    final people =
        ref.read(genogramDataForPatientProvider(widget.patientId)).valueOrNull;
    for (final p in people?.people ?? const <GenogramPerson>[]) {
      if (p.id == personId) person = p;
    }
    // Toque na pessoa: folha com "Editar pessoa" e "Ver vínculos e linha do
    // tempo" (o detalhe de antes).
    final action = await showModalBottomSheet<_PersonAction>(
      context: context,
      showDragHandle: true,
      builder: (_) => _PersonSheet(person: person),
    );
    if (action == null || !mounted) return;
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

  Widget _motorControls({required int bondCount, required GenogramData gdata}) {
    final hasEmotional = bondCount > 0;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0x14000000)),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      // Wrap: com texto grande ou tela estreita os botões descem de linha.
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _RelationsToggle(
            key: GenogramDiagramPageKeys.relations,
            active: _showBonds,
            count: bondCount,
            onChanged: (v) => setState(() => _showBonds = v),
          ),
          if (_showBonds && !hasEmotional)
            const Text(
              'Nenhum vínculo ainda',
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
            ),
          _AddBondButton(
            key: GenogramDiagramPageKeys.addPerson,
            label: 'Pessoa',
            onTap: _addPerson,
          ),
          Builder(
            builder: (ctx) => _AddBondButton(
              key: GenogramDiagramPageKeys.addBond,
              onTap: () => _openAddBondSheet(ctx, gdata),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bootstrapHint() {
    return Material(
      color: const Color(0xFFEAF3F2),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Row(
          children: [
            const Icon(Icons.account_tree_outlined,
                size: 18, color: AppColors.turquoise),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Estrutura inferida do parentesco. Para a árvore por '
                'linhagens, sugira os vínculos a partir dos papéis.',
                style: TextStyle(fontSize: 12.5, color: AppColors.navy),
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

  Widget _controls() {
    return Container(
      color: Colors.white,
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
            label: 'Pessoa',
            onTap: _addPerson,
          ),
        ],
      ),
    );
  }

  Widget _bondLegend() {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      child: const Wrap(
        spacing: 14,
        runSpacing: 4,
        children: [
          _LegendItem(
              color: Color(0xFF2E7D6B), text: 'Próxima/afeto (linha dupla)'),
          _LegendItem(color: Color(0xFF6B7A90), text: 'Distante (tracejada)'),
          _LegendItem(color: Color(0xFFB5651D), text: 'Conflito (ziguezague)'),
          _LegendItem(
              color: Color(0xFFB03A3A), text: 'Rompimento (com traços)'),
        ],
      ),
    );
  }

  Widget _note() {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
      child: const Text(
        'Estrutura inferida do parentesco informado. Símbolos: ▢ masculino · '
        '○ feminino · ◇ outro · ✕ falecido. Arraste para mover, use dois dedos '
        'para aproximar.',
        style: TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.4),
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
      if (mounted) setState(() { _saving = false; _error = 'Não foi possível salvar. Tente novamente.'; });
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
  const _LegendItem({required this.color, required this.text});
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 16, height: 3, color: color),
        const SizedBox(width: 6),
        Text(text,
            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
      ],
    );
  }
}

/// Alternador das relações emocionais — pílula animada com estado claro:
/// ligado mostra o olho aberto, a cor da marca e a contagem de vínculos.
class _RelationsToggle extends StatelessWidget {
  const _RelationsToggle({
    super.key,
    required this.active,
    required this.count,
    required this.onChanged,
  });

  final bool active;
  final int count;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    const accent = AppColors.turquoise;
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
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                decoration: BoxDecoration(
                  color: active ? accent.withValues(alpha: 0.13) : Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: active
                        ? accent.withValues(alpha: 0.55)
                        : AppColors.border,
                    width: active ? 1.4 : 1,
                  ),
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.22),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (child, anim) => ScaleTransition(
                        scale: anim,
                        child: FadeTransition(opacity: anim, child: child),
                      ),
                      child: Icon(
                        active
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                        key: ValueKey(active),
                        size: 17,
                        color: active ? accent : AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(width: 7),
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 220),
                      // Herda a fonte do tema (antes caía na fonte do sistema).
                      style: (Theme.of(context).textTheme.bodyMedium ??
                              const TextStyle())
                          .copyWith(
                        fontSize: 13,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active
                            ? const Color(
                                0xFF0A6E68) // turquesa escurecido: contraste do texto
                            : AppColors.textSecondary,
                      ),
                      child: const Text('Relações'),
                    ),
                    if (count > 0) ...[
                      const SizedBox(width: 7),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: active
                              ? accent
                              : AppColors.textMuted.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: active ? Colors.white : AppColors.textMuted,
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
  const _AddBondButton(
      {super.key, required this.onTap, this.label = 'Vínculo'});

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
                padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
                decoration: BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.add_rounded,
                        size: 17, color: Colors.white),
                    const SizedBox(width: 5),
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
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

/// Folha do toque numa pessoa do diagrama.
class _PersonSheet extends StatelessWidget {
  const _PersonSheet({required this.person});

  final GenogramPerson? person;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = person;
    final subtitle = [
      if (p?.relationshipToPatient != null) p!.relationshipToPatient!,
      if (p?.birthYear != null) '${p!.birthYear}',
    ].join(' · ');
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(p?.fullName ?? 'Pessoa', style: theme.textTheme.titleMedium),
            if (subtitle.isNotEmpty)
              Text(subtitle,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: GenogramDiagramPageKeys.editPerson,
              onPressed: () => Navigator.of(context).pop(_PersonAction.edit),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Editar pessoa'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: GenogramDiagramPageKeys.personDetail,
              onPressed: () => Navigator.of(context).pop(_PersonAction.details),
              icon: const Icon(Icons.timeline_outlined),
              label: const Text('Ver vínculos e linha do tempo'),
            ),
          ],
        ),
      ),
    );
  }
}
