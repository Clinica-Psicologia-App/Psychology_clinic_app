// Relógio injetável do check-in: isTodayAt/isEditableAt com data fixa e os
// getters antigos (isToday/isEditableToday) sem depender do relógio real.
// Dados FICTÍCIOS.
import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/features/patient_check_ins/domain/patient_check_in.dart';

PatientCheckIn _em(DateTime at) => PatientCheckIn(
      id: 'x',
      clinicId: 'c',
      patientId: 'p',
      moodScore: 5,
      checkedInAt: at,
      createdAt: at,
      updatedAt: at,
    );

void main() {
  final agora = DateTime(2026, 12, 2, 12);

  test('isTodayAt / isEditableAt com data fixa', () {
    final mesmoDia = _em(DateTime(2026, 12, 2, 0, 5));
    final ontem = _em(DateTime(2026, 12, 1, 23, 59));
    final amanha = _em(DateTime(2026, 12, 3, 0, 1));
    expect(mesmoDia.isTodayAt(agora), isTrue);
    expect(mesmoDia.isEditableAt(agora), isTrue);
    expect(ontem.isTodayAt(agora), isFalse);
    expect(ontem.isEditableAt(agora), isFalse);
    expect(amanha.isTodayAt(agora), isFalse);
  });

  test('getters antigos: check-in de 2020 nunca é de hoje nem editável', () {
    final antigo = _em(DateTime(2020, 1, 15, 10));
    expect(antigo.isToday, isFalse);
    expect(antigo.isEditableToday, isFalse);
  });
}
