import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/visibility_badge.dart';
import '../../domain/patient.dart';
import '../../domain/patient_situation.dart';
import '../../providers/patient_situation_providers.dart';

/// Chip de situação da paciente (App ativo / Convite pendente / Sem acesso /
/// Inativa), com o convite pendente ligado pelo e-mail.
class PatientSituationChip extends ConsumerWidget {
  const PatientSituationChip(this.patient,
      {super.key, this.onDark = false, this.dense = false});

  final Patient patient;
  final bool onDark;
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final emails = ref.watch(pendingInviteEmailsProvider);
    return PatientStatusChip(
      patientSituation(patient, pendingInviteEmails: emails),
      onDark: onDark,
      dense: dense,
    );
  }
}
