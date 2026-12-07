import 'package:flutter/material.dart';

import '../../core/errors/app_exception.dart';
import '../../core/errors/error_mapper.dart';
import '../../features/demo/demo_mode.dart';

MaterialBanner buildErrorBanner(
  ScaffoldMessengerState messenger,
  BuildContext context,
  Object error,
) {
  final message = error is AppException
      ? userMessageFor(error)
      : 'Ocorreu um erro. Tente novamente.';

  return MaterialBanner(
    backgroundColor: Theme.of(context).colorScheme.errorContainer,
    content: Text(message),
    actions: [
      TextButton(
        onPressed: () => messenger.hideCurrentMaterialBanner(),
        child: const Text('OK'),
      ),
    ],
  );
}

void showErrorBanner(BuildContext context, Object error,
    {Duration duration = const Duration(seconds: 5)}) {
  // Modo exemplo: o repositório de exemplo já mostrou o aviso próprio.
  if (error is DemoReadOnly) return;
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentMaterialBanner()
    ..showMaterialBanner(buildErrorBanner(messenger, context, error));
  Future.delayed(duration, () {
    messenger.hideCurrentMaterialBanner();
  });
}
