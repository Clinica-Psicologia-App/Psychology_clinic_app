import '../domain/patient.dart';
import '../domain/patient_attention.dart';
import '../domain/patient_data_completion.dart';
import '../domain/psychologist_alert.dart';

/// Dias sem check-in por paciente, tirados das notificações — o mesmo dado da
/// lista de pacientes.
Map<String, int> checkinMissingDaysFrom(Iterable<PsychologistAlert> alerts) => {
      for (final alert in alerts)
        if (alert.kind == PsychologistAlertKind.missingCheckin &&
            alert.patientId != null)
          alert.patientId!: alert.daysCount,
    };

/// Pacientes com check-in nas últimas 24 horas, pelo aviso de check-in recente
/// (o servidor manda só os mais recentes e arredonda as horas, por isso o limite
/// inclui 24).
Set<String> recentCheckinIdsFrom(Iterable<PsychologistAlert> alerts) => {
      for (final alert in alerts)
        if (alert.kind == PsychologistAlertKind.recentCheckin &&
            alert.daysCount <= 24 &&
            alert.patientId != null)
          alert.patientId!,
    };

/// Há quantas horas foi o último check-in de cada paciente, no que as
/// notificações informam: check-in recente (em horas) ou parado (em dias). Quem
/// nunca fez (999 dias) ou não aparece nelas fica sem informação.
Map<String, int> checkinHoursFrom(Iterable<PsychologistAlert> alerts) {
  final hours = <String, int>{};
  for (final alert in alerts) {
    final id = alert.patientId;
    if (id == null) continue;
    final int? ago = switch (alert.kind) {
      PsychologistAlertKind.recentCheckin => alert.daysCount,
      PsychologistAlertKind.missingCheckin =>
        alert.daysCount >= 999 ? null : alert.daysCount * 24,
      _ => null,
    };
    if (ago == null) continue;
    final known = hours[id];
    if (known == null || ago < known) hours[id] = ago;
  }
  return hours;
}

/// Um paciente em destaque no início da psicóloga.
class PatientHighlight {
  const PatientHighlight({
    required this.patient,
    this.attention,
    this.checkinMissingDays,
    this.checkedInRecently = false,
  });

  final Patient patient;
  final PatientAttention? attention;
  final int? checkinMissingDays;

  /// Fez check-in nas últimas 24 horas (aviso de check-in recente; o servidor
  /// arredonda as horas, por isso o limite inclui 24).
  final bool checkedInRecently;
}

/// Até [limit] pacientes ativos: quem tem alerta primeiro; dentro de cada
/// grupo, o check-in mais recente antes ([checkinHours]; sem informação por
/// último) e, só no empate, o nome.
List<PatientHighlight> highlightedPatients({
  required Iterable<Patient> patients,
  Map<String, int> checkinMissingDays = const {},
  Map<String, int> checkinHours = const {},
  Set<String> pendingReleaseIds = const {},
  Map<String, PatientDataCompletion> completion = const {},
  int limit = 3,
}) {
  final all = [
    for (final patient in patients)
      if (patient.isActive)
        PatientHighlight(
          patient: patient,
          checkinMissingDays: checkinMissingDays[patient.id],
          checkedInRecently: (checkinHours[patient.id] ?? 999) <= 24,
          attention: attentionFor(
            patient: patient,
            hasPendingResultsRelease: pendingReleaseIds.contains(patient.id),
            checkinMissingDays: checkinMissingDays[patient.id],
            completion: completion[patient.id],
          ),
        ),
  ]..sort((a, b) {
      final alertA = a.attention == null ? 1 : 0;
      final alertB = b.attention == null ? 1 : 0;
      if (alertA != alertB) return alertA - alertB;
      final hoursA = checkinHours[a.patient.id];
      final hoursB = checkinHours[b.patient.id];
      if (hoursA != hoursB) {
        if (hoursA == null) return 1;
        if (hoursB == null) return -1;
        return hoursA.compareTo(hoursB);
      }
      return a.patient.fullName
          .toLowerCase()
          .compareTo(b.patient.fullName.toLowerCase());
    });
  return all.take(limit).toList();
}
