import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../../core/theme/app_branding_assets.dart';
import '../../../core/theme/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_header/app_header.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/async_state_body.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../../shared/widgets/homologation_ui.dart';
import '../../patients/presentation/widgets/patient_context_header.dart';
import '../../profile/domain/avatar_type.dart';
import '../../profile/domain/profile_role.dart';
import '../domain/patient_infographic_data.dart';
import '../providers/patient_infographic_providers.dart';
import 'infographic_export.dart';
import 'infographic_pdf_preview_page.dart';
import 'widgets/patient_infographic_poster.dart';

/// Tela do infográfico do paciente (lente do terapeuta): mostra o pôster
/// montado a partir dos dados reais e permite exportar em imagem e PDF.
class PatientInfographicPage extends ConsumerStatefulWidget {
  const PatientInfographicPage({
    super.key,
    required this.role,
    required this.patientId,
    this.pdfViewerBuilder,
  });

  final ProfileRole role;
  final String patientId;

  /// Só para testes/render: visualizador no lugar do `PdfPreview`.
  final Widget Function(BuildContext, Uint8List)? pdfViewerBuilder;

  @override
  ConsumerState<PatientInfographicPage> createState() =>
      _PatientInfographicPageState();
}

class _PatientInfographicPageState
    extends ConsumerState<PatientInfographicPage> {
  final _posterKey = GlobalKey();
  final _transform = TransformationController();
  bool _busy = false;
  bool _fitApplied = false;

  static const double _posterWidth = 1000;
  static const double _posterPadding = 16;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  PatientInfographicContext get _ctx => PatientInfographicContext(
        role: widget.role,
        patientId: widget.patientId,
      );

  Future<void> _export({required bool asPdf}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _ensureAvatarLoaded();
      final png = await InfographicExport.capturePng(_posterKey);
      final base = InfographicExport.fileBase(_patientName);
      if (kIsWeb) {
        // No web, path_provider e share_plus com arquivos locais não funcionam:
        // usa o pacote printing para abrir a caixa de download/impressão do browser.
        final pdfBytes = await InfographicExport.buildPdf(png);
        await Printing.sharePdf(
          bytes: pdfBytes,
          filename: '$base.pdf',
        );
      } else if (asPdf) {
        // No celular: abre a prévia do PDF; só envia se a pessoa tocar em
        // "Compartilhar" lá dentro.
        final pdf = await InfographicExport.buildPdf(png);
        if (!mounted) return;
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => InfographicPdfPreviewPage(
              pdfBytes: pdf,
              fileName: base,
              viewerBuilder: widget.pdfViewerBuilder,
            ),
          ),
        );
      } else {
        final path = await InfographicExport.writeTempFile('$base.png', png);
        await InfographicExport.share(path, text: 'Infográfico clínico');
      }
    } catch (e) {
      if (mounted) showErrorBanner(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _patientName = 'paciente';
  InfographicHeader? _header;

  /// Garante que a foto de rede do avatar esteja no cache antes de capturar,
  /// para o PNG/PDF não sair com o avatar ainda carregando.
  Future<void> _ensureAvatarLoaded() async {
    // A logo vai no topo do pôster: garante que está carregada antes de capturar.
    try {
      await precacheImage(
          const AssetImage(AppBrandingAssets.logoPrincipal), context);
    } catch (_) {}
    if (!mounted) return;
    final h = _header;
    if (h == null ||
        h.avatarType != AvatarType.photo ||
        (h.photoUrl ?? '').trim().isEmpty) {
      return;
    }
    try {
      await precacheImage(NetworkImage(h.photoUrl!), context);
      await WidgetsBinding.instance.endOfFrame;
    } catch (_) {
      // Falha de rede degrada para iniciais — capturamos assim mesmo.
    }
  }

  /// Ajusta a escala inicial para o pôster caber na largura da tela (uma vez).
  void _applyFitToWidth(double availableWidth) {
    if (_fitApplied || availableWidth <= 0) return;
    final contentWidth = _posterWidth + _posterPadding * 2;
    final scale = (availableWidth / contentWidth).clamp(0.2, 1.0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _transform.value = Matrix4.diagonal3Values(scale, scale, 1);
    });
    _fitApplied = true;
  }

  double? _wideFitWidth;

  /// >= 1024 px: encaixa o pôster na largura livre e o centraliza (refaz o
  /// encaixe só quando a largura livre muda).
  void _applyFitCentered(double availableWidth) {
    if (availableWidth <= 0 || _wideFitWidth == availableWidth) return;
    _wideFitWidth = availableWidth;
    final contentWidth = _posterWidth + _posterPadding * 2;
    final scale = (availableWidth / contentWidth).clamp(0.2, 1.0);
    final dx = ((availableWidth - contentWidth * scale) / 2).clamp(0.0, 4000.0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _transform.value = Matrix4.diagonal3Values(scale, scale, 1)
        ..setTranslationRaw(dx, 0, 0);
    });
  }

  Widget _viewer(PatientInfographicData data) => InteractiveViewer(
        transformationController: _transform,
        constrained: false,
        minScale: 0.2,
        maxScale: 3,
        boundaryMargin: const EdgeInsets.all(200),
        child: Padding(
          padding: const EdgeInsets.all(_posterPadding),
          child: RepaintBoundary(
            key: _posterKey,
            child: PatientInfographicPoster(
              data: data,
              width: _posterWidth,
            ),
          ),
        ),
      );

  /// >= 1024 px: pôster centrado na área de leitura e, ao lado, um painel de
  /// 300 px com o aviso e as ações de exportar (largura natural).
  Widget _wide(PatientInfographicData data, String notice) {
    return Row(
      key: const Key('infografico_wide_layout'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              _applyFitCentered(constraints.maxWidth);
              return _viewer(data);
            },
          ),
        ),
        SizedBox(
          width: 300,
          child: SingleChildScrollView(
            key: const Key('infografico_painel'),
            padding: const EdgeInsets.fromLTRB(0, 12, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HomologationInfoBanner(
                  icon: Icons.auto_awesome_outlined,
                  title: 'Material de apoio',
                  message: notice,
                ),
                const SizedBox(height: 16),
                if (_busy)
                  const Row(
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 12),
                      Expanded(child: Text('Gerando…')),
                    ],
                  )
                else
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _export(asPdf: false),
                        icon: const Icon(Icons.image_outlined),
                        label: const Text('Imagem'),
                      ),
                      FilledButton.icon(
                        onPressed: () => _export(asPdf: true),
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('PDF'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(patientInfographicProvider(_ctx));

    return AppCanopyScaffold(
      body: Column(
        children: [
          _InfographicHeader(
            patientId: widget.patientId,
            role: widget.role,
            onRefresh: () => ref.invalidate(patientInfographicProvider(_ctx)),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: _content(async),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(AsyncValue<PatientInfographicData> async) {
    return Builder(builder: (context) {
      return AsyncStateBody<PatientInfographicData>(
        asyncValue: async,
        onRetry: () => ref.invalidate(patientInfographicProvider(_ctx)),
        dataBuilder: (data) {
          _patientName = data.header.name;
          _header = data.header;
          if (!data.hasAnyContent) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: HomologationEmptyPanel(
                  icon: Icons.auto_graph_outlined,
                  title: 'Ainda sem material para o infográfico',
                  message:
                      'O infográfico é montado a partir dos dados já registrados '
                      'do paciente.',
                  hint: 'Preencha a Conceitualização inicial e conclua os '
                      'instrumentos para enriquecer o retrato.',
                ),
              ),
            );
          }
          final notice = data.isSparse
              ? 'Poucos dados até aqui — preencha os módulos do caso '
                  '(Conhecer, Avaliar e Intervir) para enriquecer. '
                  'Revise antes de compartilhar.'
              : 'Gerado a partir dos dados já registrados. Revise antes '
                  'de compartilhar — é apoio à formulação, não diagnóstico.';
          if (AppBreakpoints.isWide(context)) return _wide(data, notice);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: HomologationInfoBanner(
                  icon: Icons.auto_awesome_outlined,
                  title: 'Material de apoio',
                  message: notice,
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    _applyFitToWidth(constraints.maxWidth);
                    return _viewer(data);
                  },
                ),
              ),
              _ExportBar(
                busy: _busy,
                onImage: () => _export(asPdf: false),
                onPdf: () => _export(asPdf: true),
              ),
            ],
          );
        },
      );
    });
  }
}

/// Cabeçalho padrão (compacto) do infográfico: voltar, título e paciente.
class _InfographicHeader extends ConsumerWidget {
  const _InfographicHeader({
    required this.patientId,
    required this.role,
    required this.onRefresh,
  });

  final String patientId;
  final ProfileRole role;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final header = PatientContextHeader(
      patientId: patientId,
      pageTitle: 'Infográfico',
      role: role,
      actions: [
        PatientHeaderActionBtn(
          label: 'Atualizar',
          icon: Icons.refresh,
          onTap: onRefresh,
        ),
      ],
    ).resolve(context, ref);
    return SizedBox(
      height: header.collapsedExtent(context),
      child: AppHeaderCollapse(t: 1, child: header),
    );
  }
}

class _ExportBar extends StatelessWidget {
  const _ExportBar({
    required this.busy,
    required this.onImage,
    required this.onPdf,
  });

  final bool busy;
  final VoidCallback onImage;
  final VoidCallback onPdf;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: const BoxDecoration(color: AppColors.surface),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            if (busy) ...[
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              const Expanded(child: Text('Gerando…')),
            ] else ...[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onImage,
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Imagem'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onPdf,
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('PDF'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
