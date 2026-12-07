import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../auth/providers/auth_providers.dart';
import '../patients/providers/patients_providers.dart';
import '../clinic_entitlements/providers/clinic_entitlements_providers.dart';
import '../questionnaires/providers/questionnaires_providers.dart';

/// Id da paciente de exemplo (só existe em memória; nunca vai ao banco).
const kDemoPatientId = 'demo-exemplo';

/// Aviso padrão de qualquer ação que gravaria no modo exemplo.
const kDemoNotice = 'Isto é um exemplo; nada é salvo';

bool isDemoPatient(String? patientId) => patientId == kDemoPatientId;

/// Chave do ScaffoldMessenger do app, para mostrar o aviso de qualquer lugar.
final demoMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Mostra "Isto é um exemplo; nada é salvo".
void showDemoNotice() {
  final messenger = demoMessengerKey.currentState;
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text(kDemoNotice)));
}

/// Lançada pelos repositórios de exemplo quando algo tentaria gravar.
/// É uma [AppException]: o tratador de erro comum das telas (banner, aviso,
/// texto de erro) mostra só "Isto é um exemplo; nada é salvo".
class DemoReadOnly extends AppException {
  DemoReadOnly()
      : super(code: 'DEMO_READ_ONLY', message: kDemoNotice);
}

/// Modo exemplo ligado? Os provedores de repositório devolvem os de exemplo
/// (só leitura, dados fictícios em memória) enquanto for verdadeiro.
final demoModeProvider =
    NotifierProvider<DemoModeNotifier, bool>(DemoModeNotifier.new);

/// Só em memória: nunca vai ao disco; reabrir o app = desligado. Sair da
/// conta ou trocar de usuário também desliga.
class DemoModeNotifier extends Notifier<bool> {
  @override
  bool build() {
    ref.listen<String?>(
      authControllerProvider.select((a) => a.valueOrNull?.id),
      (previous, next) {
        if (previous != next) exit();
      },
    );
    return false;
  }

  void enter() => _set(true);
  void exit() => _set(false);

  void _set(bool on) {
    if (state == on) return;
    state = on;
    // Provedores sem parâmetro guardam a lista real/de exemplo: refaz.
    ref.invalidate(patientsListProvider);
    ref.invalidate(psychologistAlertsProvider);
    ref.invalidate(patientsPendingResultsReleaseProvider);
    ref.invalidate(patientsDataCompletionProvider);
    ref.invalidate(psychologistQuestionnairesProvider);
    ref.invalidate(currentClinicEntitlementsProvider);
  }
}

/// Use antes de gravar: no modo exemplo avisa e devolve true (não grave).
bool blockInDemo(WidgetRef ref) => _block(ref.read(demoModeProvider));

/// Igual a [blockInDemo], para quem só tem o contêiner.
bool blockInDemoContainer(ProviderContainer c) =>
    _block(c.read(demoModeProvider));

bool _block(bool on) {
  if (on) showDemoNotice();
  return on;
}
