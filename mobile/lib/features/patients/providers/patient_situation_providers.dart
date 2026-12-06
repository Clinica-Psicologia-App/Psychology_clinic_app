import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../patient_invitations/providers/patient_invitations_providers.dart';

/// E-mails (minúsculos) com convite pendente e ainda dentro do prazo. Vazio
/// enquanto carrega ou se a leitura falhar: a situação cai em "Sem acesso".
final pendingInviteEmailsProvider = Provider<Set<String>>((ref) {
  final invitations = ref.watch(patientInvitationsListProvider).valueOrNull;
  if (invitations == null) return const {};
  final now = DateTime.now();
  return {
    for (final i in invitations)
      if (i.isPending && i.expiresAt.isAfter(now)) i.email.trim().toLowerCase(),
  };
});
