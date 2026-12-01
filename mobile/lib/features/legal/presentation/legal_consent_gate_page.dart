import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/error_mapper.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/esquema_core_logo.dart';
import '../../auth/providers/auth_providers.dart';
import '../providers/legal_consent_providers.dart';

/// Aceite dos Termos de Uso e da Política de Privacidade no acesso ao app.
///
/// Sem voltar: só se sai aceitando ou encerrando a sessão. Quem decide para
/// onde ir depois é o redirect do roteador.
class LegalConsentGatePage extends ConsumerStatefulWidget {
  const LegalConsentGatePage({super.key});

  static const message =
      'Antes de continuar, leia e aceite os Termos de Uso e a Política de '
      'Privacidade do EsquemaCore.';

  /// O mesmo texto do convite.
  static const checkboxLabel =
      'Li e aceito os Termos de Uso e a Política de Privacidade.';

  @override
  ConsumerState<LegalConsentGatePage> createState() =>
      _LegalConsentGatePageState();
}

class _LegalConsentGatePageState extends ConsumerState<LegalConsentGatePage> {
  bool _checked = false;
  bool _saving = false;
  Object? _saveError;

  Future<void> _accept(String userId) async {
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await ref.read(legalConsentRepositoryProvider).acceptCurrent();
      // O app só abre depois que o servidor confirmar o aceite.
      if (mounted) ref.invalidate(legalConsentProvider(userId));
    } catch (error) {
      if (mounted) setState(() => _saveError = error);
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(
      authControllerProvider.select((state) => state.valueOrNull?.id),
    );
    final consent = userId == null
        ? const AsyncValue<bool>.loading()
        : ref.watch(legalConsentProvider(userId));

    final List<Widget> content;
    if (userId == null || consent.isLoading || consent.grantsAccess) {
      content = const [
        Center(child: CircularProgressIndicator()),
        SizedBox(height: AppSpacing.md),
        Text('Carregando...', textAlign: TextAlign.center),
      ];
    } else if (consent.hasError) {
      content = _failure(context, userId, consent.error!);
    } else {
      content = _form(context, userId);
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Só o ícone do app: o nome desenhado some no tema escuro.
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      child: const EsquemaCoreLogo.icon(size: 72),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  ...content,
                  const SizedBox(height: AppSpacing.sm),
                  Center(
                    child: TextButton(
                      onPressed: _saving
                          ? null
                          : () => ref
                              .read(authControllerProvider.notifier)
                              .signOut(),
                      child: const Text('Sair'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Não deu para saber se há aceite: o app continua fechado.
  List<Widget> _failure(BuildContext context, String userId, Object error) => [
        _ErrorText(error),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          onPressed: () => ref.invalidate(legalConsentProvider(userId)),
          child: const Text('Tentar de novo'),
        ),
      ];

  List<Widget> _form(BuildContext context, String userId) => [
        Text(
          LegalConsentGatePage.message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.5),
        ),
        const SizedBox(height: AppSpacing.md),
        CheckboxListTile(
          value: _checked,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          onChanged: _saving
              ? null
              : (value) => setState(() => _checked = value ?? false),
          title: const Text(LegalConsentGatePage.checkboxLabel),
          subtitle: Wrap(
            spacing: AppSpacing.xs,
            children: [
              TextButton(
                onPressed: () => context.push(AppRoutes.terms),
                child: const Text('Ler termos'),
              ),
              TextButton(
                onPressed: () => context.push(AppRoutes.privacy),
                child: const Text('Ler privacidade'),
              ),
            ],
          ),
        ),
        if (_saveError != null) ...[
          const SizedBox(height: AppSpacing.sm),
          _ErrorText(_saveError!),
        ],
        const SizedBox(height: AppSpacing.md),
        FilledButton.icon(
          onPressed: _saving || !_checked ? null : () => _accept(userId),
          icon: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_circle_outline),
          label: const Text('Continuar'),
        ),
      ];
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.error);

  final Object error;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Text(
          userMessageFor(mapToAppException(error)),
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      );
}
