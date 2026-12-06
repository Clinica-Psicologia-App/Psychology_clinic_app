import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_animations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_header/app_header_scroll.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/async_state_body.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';
import '../../profile/domain/profile_role.dart';
import '../domain/library_work.dart';
import '../domain/library_work_full.dart';
import '../providers/staff_library_providers.dart';
import 'widgets/indicate_work_sheet.dart';
import 'widgets/library_cover.dart';
import 'package:terapia_esquema/shared/widgets/clay_card.dart';

/// Ficha clínica da obra (camada do psicólogo) + ação de indicar ao paciente.
///
/// O alerta clínico fica no topo; o resto vem em seções recolhíveis
/// (Indicação, O que observar, Em sessão, O que o paciente verá) com os mesmos
/// blocos e textos de antes.
class StaffLibraryWorkPage extends ConsumerWidget {
  const StaffLibraryWorkPage({
    super.key,
    required this.role,
    required this.patientId,
    required this.workId,
  });

  final ProfileRole role;
  final String patientId;
  final String workId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(libraryWorkProvider(workId));
    final header = PatientContextHeader(
      patientId: patientId,
      pageTitle: 'Ficha da obra',
      role: role,
    ).resolve(context, ref);

    return AppCanopyScaffold(
      body: Column(
        children: [
          SizedBox(
            height: header.collapsedExtent(context),
            child: AppHeaderCollapse(t: 1, child: header),
          ),
          Expanded(
            child: AsyncStateBody<LibraryWorkFull?>(
              asyncValue: async,
              onRetry: () => ref.invalidate(libraryWorkProvider(workId)),
              dataBuilder: (work) {
                if (work == null) {
                  return const Center(child: Text('Obra não encontrada.'));
                }
                return Stack(
                  children: [
                    Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 880),
                        child: _Body(work: work),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 16,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 880),
                          child: Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 16),
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(52)),
                              onPressed: () => showIndicateWorkSheet(
                                  context: context,
                                  patientId: patientId,
                                  work: work),
                              icon: const Icon(Icons.send_rounded),
                              label: const Text('Indicar ao paciente'),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.work});
  final LibraryWorkFull work;

  @override
  Widget build(BuildContext context) {
    final p = work.psychologist;
    final synopsis = (work.synopsis ?? '').trim();
    final note = (p.clinicalNote ?? '').trim();
    final layer = work.patientLayer;
    final hasPatient = (layer.before ?? '').isNotEmpty ||
        layer.during.isNotEmpty ||
        layer.after.isNotEmpty;

    final indication = <Widget>[
      if (synopsis.isNotEmpty)
        _TextBlock('Sinopse clínica', synopsis, Icons.notes_outlined),
      _ListBlock('Quando indicar', p.whenToIndicate, Icons.flag_outlined),
      _ListBlock(
          'Objetivos terapêuticos', p.objectives, Icons.adjust_outlined),
    ];
    final observe = <Widget>[
      _ListBlock('Focos de observação', p.observationFocus,
          Icons.visibility_outlined),
      _ChipsBlock('Mobilizações emocionais', p.emotionalMobilizations),
      _ChipsBlock('Modos ativados', p.schemaModes),
    ];
    final session = <Widget>[
      _ListBlock('Intervenções sugeridas', p.sessionInterventions,
          Icons.handyman_outlined),
      _ListBlock(
          'Perguntas para sessão', p.sessionQuestions, Icons.help_outline),
      if (note.isNotEmpty)
        _TextBlock('Observação clínica', note, Icons.notes_outlined),
    ];

    int count(List<Widget> blocks) => blocks.fold<int>(0, (n, w) {
          if (w is _ListBlock) return n + w.items.length;
          if (w is _ChipsBlock) return n + w.items.length;
          if (w is _TextBlock) return n + 1;
          return n;
        });

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        _Header(work: work),
        if (p.clinicalCautions.isNotEmpty) _Alert(items: p.clinicalCautions),
        _Collapsible(
          title: 'Indicação',
          icon: Icons.flag_outlined,
          count: count(indication),
          initiallyOpen: true,
          children: indication,
        ),
        _Collapsible(
          title: 'O que observar',
          icon: Icons.visibility_outlined,
          count: count(observe),
          children: observe,
        ),
        _Collapsible(
          title: 'Em sessão',
          icon: Icons.handyman_outlined,
          count: count(session),
          children: session,
        ),
        if (hasPatient)
          _Collapsible(
            title: 'O que o paciente verá',
            icon: Icons.visibility_outlined,
            children: [_PatientPreview(layer: layer)],
          ),
      ],
    );
  }
}

/// Alerta clínico: sempre visível no topo, antes das seções.
class _Alert extends StatelessWidget {
  const _Alert({required this.items});
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: AppColors.warning, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Cuidados clínicos e alertas',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                for (final it in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(it,
                        style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface, height: 1.4)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Seção recolhível (cabeçalho de 56 px de toque, contagem e seta).
class _Collapsible extends StatefulWidget {
  const _Collapsible({
    required this.title,
    required this.icon,
    required this.children,
    this.count,
    this.initiallyOpen = false,
  });

  final String title;
  final IconData icon;
  final int? count;
  final bool initiallyOpen;
  final List<Widget> children;

  @override
  State<_Collapsible> createState() => _CollapsibleState();
}

class _CollapsibleState extends State<_Collapsible> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = _open
        ? Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: widget.children,
            ),
          )
        : const SizedBox(width: double.infinity);
    return ClayCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _open,
            child: InkWell(
              onTap: () => setState(() => _open = !_open),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.cyan.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child:
                            Icon(widget.icon, size: 18, color: AppColors.cyan),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(widget.title,
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w800)),
                      ),
                      if ((widget.count ?? 0) > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 2),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: theme.colorScheme.outlineVariant),
                          ),
                          child: Text('${widget.count}',
                              style: theme.textTheme.labelMedium
                                  ?.copyWith(fontWeight: FontWeight.w800)),
                        ),
                      ],
                      const Spacer(),
                      Icon(
                          _open
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          color: theme.colorScheme.onSurfaceVariant),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (AppAnimations.shouldAnimate(context))
            AnimatedSize(
              duration: AppAnimations.resolve(context, AppAnimations.standard),
              alignment: Alignment.topCenter,
              child: content,
            )
          else
            content,
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.work});
  final LibraryWorkFull work;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = <String>[
      work.workType,
      if (work.year != null) '${work.year}',
      if (work.duration != null) work.duration!,
      if (work.seasons != null) '${work.seasons} temporada(s)',
      if (work.rating != null) work.rating!,
    ].join(' · ');

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(work.displayTitle,
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800, color: theme.colorScheme.onSurface)),
        if ((work.originalTitle ?? '').isNotEmpty)
          Text(work.originalTitle!,
              style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant, fontStyle: FontStyle.italic)),
        const SizedBox(height: 6),
        Text(meta,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (work.primarySchema != null)
              _Tag(work.primarySchema!, AppColors.purple, primary: true),
            for (final s in work.associatedSchemas) _Tag(s, AppColors.cyan),
            if (work.intensity != null)
              _Tag('Intensidade ${work.intensity}', AppColors.warning),
          ],
        ),
      ],
    );

    return ClayCard(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 84,
                height: 120,
                child: LibraryCover(
                  gradient: const [Color(0xFF3B2F8F), Color(0xFF11808F)],
                  url: work.coverUrl,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(child: info),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, this.color, {this.primary = false});
  final String label;
  final Color color;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: primary ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(999),
        border:
            primary ? Border.all(color: color.withValues(alpha: 0.4)) : null,
      ),
      child: Text(label,
          style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: primary ? FontWeight.w800 : FontWeight.w600)),
    );
  }
}

class _BlockTitle extends StatelessWidget {
  const _BlockTitle(this.title, this.icon);
  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 6),
        child: Row(children: [
          Icon(icon, size: 16, color: AppColors.cyan),
          const SizedBox(width: 6),
          Expanded(
            child: Text(title,
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(fontWeight: FontWeight.w800)),
          ),
        ]),
      );
}

class _ListBlock extends StatelessWidget {
  const _ListBlock(this.title, this.items, this.icon);
  final String title;
  final List<String> items;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BlockTitle(title, icon),
        for (final it in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 8),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: const BoxDecoration(
                        color: AppColors.cyan, shape: BoxShape.circle),
                  ),
                ),
                Expanded(
                  child: Text(it,
                      style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.4)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ChipsBlock extends StatelessWidget {
  const _ChipsBlock(this.title, this.items);
  final String title;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BlockTitle(title, Icons.label_outline),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final it in items) _Tag(it, AppColors.turquoise)],
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _TextBlock extends StatelessWidget {
  const _TextBlock(this.title, this.text, this.icon);
  final String title;
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BlockTitle(title, icon),
        Text(text,
            style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant, height: 1.45)),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _PatientPreview extends StatelessWidget {
  const _PatientPreview({required this.layer});
  final LibraryPatientLayer layer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if ((layer.before ?? '').isEmpty &&
        layer.during.isEmpty &&
        layer.after.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if ((layer.before ?? '').isNotEmpty) ...[
          Text('Antes de assistir',
              style: theme.textTheme.labelMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
          Text(layer.before!,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 8),
        ],
        if (layer.after.isNotEmpty)
          Text('${layer.after.length} pergunta(s) no "depois de assistir"',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}
