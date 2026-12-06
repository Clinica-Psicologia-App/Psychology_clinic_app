import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';
import '../../profile/domain/profile_role.dart';
import '../domain/library_work_full.dart';
import '../providers/staff_library_providers.dart';
import 'patient_library_routes.dart';
import 'widgets/indicate_work_sheet.dart';
import 'widgets/library_cover.dart';

/// Catálogo clínico (psicólogo): busca + filtro por esquema + indicação de
/// várias obras de uma vez. No web, grade de obras e painel da obra ao lado.
class StaffLibraryCatalogPage extends ConsumerStatefulWidget {
  const StaffLibraryCatalogPage({
    super.key,
    required this.role,
    required this.patientId,
  });

  final ProfileRole role;
  final String patientId;

  @override
  ConsumerState<StaffLibraryCatalogPage> createState() =>
      _StaffLibraryCatalogPageState();
}

class _StaffLibraryCatalogPageState
    extends ConsumerState<StaffLibraryCatalogPage> {
  String? _schema;
  String _query = '';
  final Set<String> _selected = {};

  /// Obra em foco no painel (web).
  String? _focusId;

  /// Obras indicadas nesta sessão (valem até o provider recarregar).
  final Set<String> _justIndicated = {};

  LibraryCatalogFilter get _filter => LibraryCatalogFilter(
      schema: _schema, query: _query.trim().isEmpty ? null : _query.trim());

  Set<String> _indicated() => {
        ...(ref
                .watch(patientIndicatedWorkIdsProvider(widget.patientId))
                .valueOrNull ??
            const <String>{}),
        ..._justIndicated,
      };

  void _toggle(String id) => setState(() {
        if (!_selected.remove(id)) _selected.add(id);
      });

  void _openWork(LibraryWorkFull w) => context.push(
        PatientLibraryRoutes.staffWork(
          role: widget.role,
          patientId: widget.patientId,
          workId: w.id,
        ),
      );

  void _indicateSelected(List<LibraryWorkFull> works) {
    final chosen = [for (final w in works) if (_selected.contains(w.id)) w];
    if (chosen.isEmpty) return;
    showIndicateManyWorksSheet(
      context: context,
      patientId: widget.patientId,
      works: chosen,
      onIndicated: (ids) {
        if (!mounted) return;
        setState(() {
          _justIndicated.addAll(ids);
          _selected.removeAll(ids);
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final worksAsync = ref.watch(libraryCatalogProvider(_filter));
    final indicatedAsync =
        ref.watch(patientIndicatedWorkIdsProvider(widget.patientId));
    final indicated = _indicated();
    // Só dá para marcar depois de conferir quais obras já foram indicadas; se
    // a leitura falhar, a seleção continua desabilitada.
    final ready = indicatedAsync.hasValue && !indicatedAsync.hasError;
    final works = worksAsync.valueOrNull ?? const <LibraryWorkFull>[];
    // Obra já indicada (ou sem conferência) não fica marcada.
    if (ready) {
      _selected.removeWhere(indicated.contains);
    } else {
      _selected.clear();
    }
    final check = indicatedAsync.hasError
        ? _CheckNotice(
            onRetry: () => ref
                .invalidate(patientIndicatedWorkIdsProvider(widget.patientId)),
          )
        : null;

    final header = PatientContextHeader(
      patientId: widget.patientId,
      pageTitle: 'Biblioteca clínica',
      role: widget.role,
    );

    if (AppBreakpoints.isWide(context)) {
      final resolved = header.resolve(context, ref);
      return AppCanopyScaffold(
        body: Column(
          children: [
            SizedBox(
              height: resolved.collapsedExtent(context),
              child: AppHeaderCollapse(t: 1, child: resolved),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Toolbar(
                            schema: _schema,
                            onQuery: (v) => setState(() => _query = v),
                            onSchema: (v) => setState(() => _schema = v),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          if (check != null) ...[
                            check,
                            const SizedBox(height: AppSpacing.md),
                          ],
                          Expanded(
                              child: _wideGrid(
                                  worksAsync, works, indicated, ready)),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xl),
                    SizedBox(
                      width: 380,
                      child: _Panel(
                        work: works
                            .where((w) => w.id == _focusId)
                            .cast<LibraryWorkFull?>()
                            .firstOrNull ??
                            (works.isEmpty ? null : works.first),
                        selected: _selected.length,
                        enabled: ready,
                        onOpen: _openWork,
                        onIndicate: () => _indicateSelected(works),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    final hasBar = _selected.isNotEmpty;
    return AppCanopyScaffold(
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverAppHeader(header: header),
              SliverToBoxAdapter(
                child: _Toolbar(
                  schema: _schema,
                  onQuery: (v) => setState(() => _query = v),
                  onSchema: (v) => setState(() => _schema = v),
                ),
              ),
              if (check != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: check,
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 8)),
              if (worksAsync.isLoading)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (worksAsync.hasError)
                SliverFillRemaining(child: _retry())
              else if (works.isEmpty)
                const SliverFillRemaining(
                  child: Center(child: Text('Nenhuma obra para este filtro.')),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                      16, 0, 16, hasBar ? 104 : AppSpacing.xxxl),
                  sliver: SliverList.builder(
                    itemCount: works.length,
                    itemBuilder: (_, i) => _card(works[i], indicated, ready),
                  ),
                ),
            ],
          ),
          if (hasBar)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _SelectionBar(
                count: _selected.length,
                onIndicate: () => _indicateSelected(works),
              ),
            ),
        ],
      ),
    );
  }

  Widget _retry() => Center(
        child: FilledButton.icon(
          onPressed: () => ref.invalidate(libraryCatalogProvider(_filter)),
          icon: const Icon(Icons.refresh),
          label: const Text('Tentar novamente'),
        ),
      );

  Widget _card(LibraryWorkFull w, Set<String> indicated, bool ready) {
    final isIndicated = indicated.contains(w.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _WorkCard(
        work: w,
        selected: _selected.contains(w.id),
        indicated: isIndicated,
        focused: AppBreakpoints.isWide(context) &&
            (_focusId ?? '') == w.id,
        onToggle: (isIndicated || !ready) ? null : () => _toggle(w.id),
        checking: !ready,
        onOpen: () {
          if (AppBreakpoints.isWide(context)) {
            setState(() => _focusId = w.id);
          } else {
            _openWork(w);
          }
        },
      ),
    );
  }

  Widget _wideGrid(AsyncValue<List<LibraryWorkFull>> async,
      List<LibraryWorkFull> works, Set<String> indicated, bool ready) {
    if (async.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (async.hasError) return _retry();
    if (works.isEmpty) {
      return const Center(child: Text('Nenhuma obra para este filtro.'));
    }
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 640 ? 2 : 1;
      final w = (c.maxWidth - (cols - 1) * 12) / cols;
      return SingleChildScrollView(
        child: Wrap(
          spacing: 12,
          children: [
            for (final work in works)
              SizedBox(width: w, child: _card(work, indicated, ready)),
          ],
        ),
      );
    });
  }
}

class _Toolbar extends ConsumerWidget {
  const _Toolbar({
    required this.schema,
    required this.onQuery,
    required this.onSchema,
  });

  final String? schema;
  final ValueChanged<String> onQuery;
  final ValueChanged<String?> onSchema;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schemasAsync = ref.watch(librarySchemasProvider);
    final theme = Theme.of(context);
    final wide = AppBreakpoints.isWide(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: wide
              ? EdgeInsets.zero
              : const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Buscar por título…',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: theme.colorScheme.surface,
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
            ),
            onChanged: onQuery,
          ),
        ),
        if (wide) const SizedBox(height: 10),
        SizedBox(
          height: 48,
          child: schemasAsync.maybeWhen(
            data: (schemas) => ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: wide ? 0 : 16),
              children: [
                _SchemaChip(
                  label: 'Todos',
                  selected: schema == null,
                  onTap: () => onSchema(null),
                ),
                for (final s in schemas)
                  _SchemaChip(
                    label: s,
                    selected: schema == s,
                    onTap: () => onSchema(s),
                  ),
              ],
            ),
            orElse: () => const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}

class _SchemaChip extends StatelessWidget {
  const _SchemaChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
    );
  }
}

/// Aviso curto quando não foi possível conferir as indicações do paciente.
class _CheckNotice extends StatelessWidget {
  const _CheckNotice({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, size: 18, color: AppColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text('Não foi possível conferir as indicações',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: const Text('Tentar novamente'),
          ),
        ],
      ),
    );
  }
}

/// Gradiente de fallback da capa por tipo de obra, para a capa não ficar
/// cinza quando a obra não tem `cover_url` cadastrada.
const _kSeriesCoverFallback = [Color(0xFF2E7D6B), Color(0xFF11808F)];
const _kMovieCoverFallback = [Color(0xFF3B2F8F), Color(0xFF7C6A9C)];

List<Color> _fallbackFor(LibraryWorkFull w) =>
    (w.workType == 'Série' || w.workType == 'Minissérie')
        ? _kSeriesCoverFallback
        : _kMovieCoverFallback;

String _metaOf(LibraryWorkFull w) => [
      w.workType,
      if (w.year != null) '${w.year}',
      if (w.intensity != null) 'Intensidade ${w.intensity}',
    ].join(' · ');

/// Etiqueta que quebra linha em vez de estourar (esquema longo, texto grande).
class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color, required this.icon});
  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(label,
                  style: TextStyle(
                      color: color, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
}

/// Linha da obra: capa, dados e caixa de seleção (48 px). Obra já indicada
/// mostra "Indicado" e não pode ser marcada de novo.
class _WorkCard extends StatelessWidget {
  const _WorkCard({
    required this.work,
    required this.selected,
    required this.indicated,
    required this.focused,
    required this.onToggle,
    required this.onOpen,
    this.checking = false,
  });

  final LibraryWorkFull work;
  final bool selected;
  final bool indicated;
  final bool focused;

  /// Ainda conferindo (ou sem conseguir conferir) as indicações do paciente.
  final bool checking;
  final VoidCallback? onToggle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final highlight = selected || focused;
    return Material(
      color: selected
          ? AppColors.turquoise.withValues(alpha: 0.10)
          : theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: highlight
                ? AppColors.turquoise
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
            width: highlight ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: onOpen,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 56,
                          height: 80,
                          child: LibraryCover(
                            gradient: _fallbackFor(work),
                            url: work.coverUrl,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(work.displayTitle,
                                style: theme.textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w800)),
                            Text(_metaOf(work),
                                style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (work.primarySchema != null)
                                  _Pill(
                                    label: work.primarySchema!,
                                    color: const Color(0xFF2B4FA8),
                                    icon: Icons.psychology_outlined,
                                  ),
                                if (indicated)
                                  const _Pill(
                                    label: 'Indicado',
                                    color: Color(0xFF0F766E),
                                    icon: Icons.check,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _CheckBox(
              key: ValueKey('select-${work.id}'),
              title: work.displayTitle,
              checked: selected,
              enabled: onToggle != null,
              checking: checking,
              onTap: onToggle,
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckBox extends StatelessWidget {
  const _CheckBox({
    super.key,
    required this.title,
    required this.checked,
    required this.enabled,
    required this.onTap,
    this.checking = false,
  });

  final String title;
  final bool checked;
  final bool enabled;
  final bool checking;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      checked: checked,
      enabled: enabled,
      onTap: onTap,
      label: enabled
          ? 'Selecionar $title'
          : checking
              ? '$title, conferindo indicações'
              : '$title, já indicado',
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 56,
            height: 96,
            child: Center(
              child: Opacity(
                opacity: enabled ? 1 : 0.35,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: checked ? AppColors.turquoise : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: checked
                          ? AppColors.turquoise
                          : theme.colorScheme.outline,
                      width: 2,
                    ),
                  ),
                  child: checked
                      ? const Icon(Icons.check, size: 20, color: Colors.white)
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Barra fixa embaixo (celular): quantas obras e o botão que indica todas.
class _SelectionBar extends StatelessWidget {
  const _SelectionBar({required this.count, required this.onIndicate});

  final int count;
  final VoidCallback onIndicate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Row(
            children: [
              Text('$count selecionada${count == 1 ? '' : 's'}',
                  style: theme.textTheme.labelLarge
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onIndicate,
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: const Text('Indicar ao paciente'),
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 52)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Painel da obra em foco (web) + cartão de indicação.
class _Panel extends ConsumerWidget {
  const _Panel({
    required this.work,
    required this.selected,
    required this.onOpen,
    required this.onIndicate,
    this.enabled = true,
  });

  final LibraryWorkFull? work;
  final int selected;
  final bool enabled;
  final void Function(LibraryWorkFull) onOpen;
  final VoidCallback onIndicate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final w = work;
    final full = w == null ? null : ref.watch(libraryWorkProvider(w.id));
    final detail = full?.valueOrNull ?? w;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (w != null && detail != null)
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: 76,
                          height: 104,
                          child: LibraryCover(
                            gradient: _fallbackFor(w),
                            url: w.coverUrl,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(w.displayTitle,
                                style: theme.textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800)),
                            Text(_metaOf(w),
                                style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant)),
                            if (w.primarySchema != null) ...[
                              const SizedBox(height: 8),
                              _Pill(
                                label: w.primarySchema!,
                                color: const Color(0xFF2B4FA8),
                                icon: Icons.psychology_outlined,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  if ((detail.synopsis ?? '').isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text('Sinopse clínica',
                        style: theme.textTheme.labelLarge
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(detail.synopsis!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.4)),
                  ],
                  if (detail.psychologist.whenToIndicate.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text('Quando indicar',
                        style: theme.textTheme.labelLarge
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    for (final it in detail.psychologist.whenToIndicate)
                      Text(it,
                          style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.4)),
                  ],
                  if (detail.psychologist.clinicalCautions.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: AppColors.warning.withValues(alpha: 0.45)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.warning_amber_rounded,
                              color: AppColors.warning, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Cuidados clínicos e alertas',
                                    style: theme.textTheme.labelLarge
                                        ?.copyWith(
                                            fontWeight: FontWeight.w800)),
                                for (final it
                                    in detail.psychologist.clinicalCautions)
                                  Text(it, style: theme.textTheme.bodyMedium),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  OutlinedButton(
                    onPressed: () => onOpen(w),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('Ver ficha da obra'),
                        SizedBox(width: 6),
                        Icon(Icons.chevron_right, size: 18),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                    selected == 0
                        ? 'Nenhuma obra selecionada'
                        : '$selected selecionada${selected == 1 ? '' : 's'}',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: (!enabled || selected == 0) ? null : onIndicate,
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: const Text('Indicar ao paciente'),
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
