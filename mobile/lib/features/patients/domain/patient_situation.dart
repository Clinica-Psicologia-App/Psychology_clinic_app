import '../../../shared/widgets/visibility_badge.dart';
import 'patient.dart';

/// Situação da paciente para a psicóloga: inativa, com o app, convidada ou sem
/// acesso. O convite pendente é ligado pelo e-mail (o convite só ganha o
/// `patient_id` quando é aceito).
SituacaoPaciente patientSituation(
  Patient patient, {
  Set<String> pendingInviteEmails = const {},
}) {
  if (!patient.isActive) return SituacaoPaciente.inativa;
  switch (patient.accessStatus) {
    case PatientAccessStatus.active:
      return SituacaoPaciente.appAtivo;
    case PatientAccessStatus.inactive:
      return SituacaoPaciente.inativa;
    case PatientAccessStatus.noAppAccess:
    case null:
      return hasPendingInvite(patient, pendingInviteEmails)
          ? SituacaoPaciente.convitePendente
          : SituacaoPaciente.semAcesso;
  }
}

/// Há convite pendente para o e-mail cadastrado da paciente?
bool hasPendingInvite(Patient patient, Set<String> pendingInviteEmails) {
  final email = patient.email?.trim().toLowerCase();
  return email != null &&
      email.isNotEmpty &&
      pendingInviteEmails.contains(email);
}
