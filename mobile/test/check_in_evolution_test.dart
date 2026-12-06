import 'package:flutter_test/flutter_test.dart';
import 'package:terapia_esquema/features/patient_check_ins/domain/check_in_evolution.dart';
import 'package:terapia_esquema/features/patient_check_ins/domain/check_in_mode.dart';
import 'package:terapia_esquema/features/patient_check_ins/domain/patient_check_in.dart';

final _today = DateTime(2026, 12, 6, 12);

PatientCheckIn _ci(String id, int back,
    {int mood = 5,
    int anxiety = 5,
    List<String> emotions = const [],
    List<CheckInMode> modes = const [],
    int hour = 9}) {
  final at = DateTime(2026, 12, 6 - back, hour);
  return PatientCheckIn(
    id: id,
    clinicId: 'c',
    patientId: 'p',
    moodScore: mood,
    anxietyScore: anxiety,
    energyScore: 5,
    sleepScore: 5,
    stressScore: 5,
    moodEmotions: emotions,
    selectedModes: modes,
    checkedInAt: at,
    createdAt: at,
    updatedAt: at,
  );
}

const _modeA = CheckInMode(
    family: 'f', clinicalName: 'A', patientLabel: 'Voz que cobra');
const _modeB = CheckInMode(
    family: 'f',
    clinicalName: 'B',
    patientLabel: 'Criança com medo',
    nickname: 'A pequena');

void main() {
  group('buildEvolution', () {
    test('7 dias: dias, check-ins, dias sem check-in e média', () {
      final items = [
        _ci('a', 0, mood: 8),
        _ci('b', 1, mood: 4),
        _ci('c', 4, mood: 6),
      ];
      final e = buildEvolution(items, EvolutionRange.week, today: _today);
      expect(e.days, hasLength(7));
      expect(e.days.first, DateTime(2026, 11, 30));
      expect(e.days.last, DateTime(2026, 12, 6));
      expect(e.checkInCount, 3);
      expect(e.daysWithout, 4);
      expect(e.byDay[6]!.id, 'a');
      expect(e.byDay[5]!.id, 'b');
      expect(e.byDay[4], isNull);
      expect(e.stats[CheckInScale.mood]!.average, closeTo(6.0, 1e-9));
      expect(e.stats[CheckInScale.mood]!.values,
          [null, null, 6, null, null, 4, 8].reversed.toList().reversed);
    });

    test('diferença para o período anterior', () {
      final items = [
        _ci('a', 1, mood: 8), // atual
        _ci('b', 2, mood: 6), // atual -> média 7
        _ci('c', 8, mood: 4), // anterior (7 a 13 dias atrás)
        _ci('d', 10, mood: 6), // anterior -> média 5
      ];
      final e = buildEvolution(items, EvolutionRange.week, today: _today);
      final s = e.stats[CheckInScale.mood]!;
      expect(s.average, closeTo(7.0, 1e-9));
      expect(s.previousAverage, closeTo(5.0, 1e-9));
      expect(s.delta, closeTo(2.0, 1e-9));
      expect(e.hasPrevious, isTrue);
    });

    test('sem dados no anterior, a diferença é nula; Tudo não compara', () {
      final items = [_ci('a', 0, mood: 8)];
      final w = buildEvolution(items, EvolutionRange.week, today: _today);
      expect(w.stats[CheckInScale.mood]!.delta, isNull);
      final all = buildEvolution(items, EvolutionRange.all, today: _today);
      expect(all.hasPrevious, isFalse);
      expect(all.stats[CheckInScale.mood]!.previousAverage, isNull);
    });

    test('Tudo vai do primeiro check-in até hoje', () {
      final items = [_ci('a', 0), _ci('b', 40), _ci('c', 3)];
      final e = buildEvolution(items, EvolutionRange.all, today: _today);
      expect(e.days, hasLength(41));
      expect(e.checkInCount, 3);
      expect(e.daysWithout, 38);
    });

    test('lista vazia: janela de um dia, tudo zerado', () {
      final e = buildEvolution(const [], EvolutionRange.all, today: _today);
      expect(e.days, hasLength(1));
      expect(e.checkInCount, 0);
      expect(e.stats[CheckInScale.mood]!.average, isNull);
      expect(e.emotions, isEmpty);
    });

    test('dois check-ins no mesmo dia: ponto = média do dia; cartão = o mais recente',
        () {
      final items = [
        _ci('a', 0, mood: 2, hour: 8),
        _ci('b', 0, mood: 8, hour: 20),
        _ci('c', 1, mood: 9),
      ];
      final e = buildEvolution(items, EvolutionRange.week, today: _today);
      // O dia de hoje tem dois check-ins: ponto 5,0; o cartão mostra o 'b'.
      expect(e.stats[CheckInScale.mood]!.values.last, closeTo(5.0, 1e-9));
      expect(e.byDay.last!.id, 'b');
      expect(e.stats[CheckInScale.mood]!.values[5], closeTo(9.0, 1e-9));
      expect(e.checkInCount, 3);
      // Média do período = média dos pontos diários (5 e 9) = 7, não a dos
      // três check-ins (6,33).
      expect(e.stats[CheckInScale.mood]!.average, closeTo(7.0, 1e-9));
    });

    test('diferença usa a mesma base nos dois períodos', () {
      final items = [
        // atual: ontem 8 e hoje (2 e 8 -> 5) => pontos 8 e 5, média 6,5
        _ci('a', 1, mood: 8),
        _ci('b', 0, mood: 2, hour: 8),
        _ci('c', 0, mood: 8, hour: 20),
        // anterior (7 a 13 dias atrás): um dia com 4 e 6 (-> 5) e outro com 9
        // => pontos 5 e 9, média 7
        _ci('d', 8, mood: 4, hour: 8),
        _ci('e', 8, mood: 6, hour: 20),
        _ci('f', 9, mood: 9),
      ];
      final e = buildEvolution(items, EvolutionRange.week, today: _today);
      final s = e.stats[CheckInScale.mood]!;
      expect(s.average, closeTo(6.5, 1e-9));
      expect(s.previousAverage, closeTo(7.0, 1e-9));
      expect(s.delta, closeTo(-0.5, 1e-9));
    });

    test('check-in de fora da janela não entra', () {
      final items = [_ci('a', 0), _ci('b', 20)];
      final e = buildEvolution(items, EvolutionRange.week, today: _today);
      expect(e.checkInCount, 1);
    });

    test('emoções e modos mais frequentes, com desempate por nome', () {
      final items = [
        _ci('a', 0, emotions: ['Calma', 'Tristeza'], modes: [_modeA, _modeB]),
        _ci('b', 1, emotions: ['Calma'], modes: [_modeA]),
        _ci('c', 2, emotions: ['Tristeza', 'Calma'], modes: [_modeA]),
      ];
      final e = buildEvolution(items, EvolutionRange.week, today: _today);
      expect(e.emotions.map((x) => (x.label, x.count)),
          [('Calma', 3), ('Tristeza', 2)]);
      expect(e.modes.first.label, 'Voz que cobra');
      expect(e.modes.first.count, 3);
      expect(e.modes.last.label, 'Criança com medo');
      expect(e.modes.last.nickname, 'A pequena');
    });

    test('no máximo cinco emoções', () {
      final items = [
        _ci('a', 0, emotions: ['A', 'B', 'C', 'D', 'E', 'F', 'G']),
      ];
      final e = buildEvolution(items, EvolutionRange.week, today: _today);
      expect(e.emotions, hasLength(5));
    });
  });

  group('auxiliares', () {
    test('dias sem check-in entre dois registros', () {
      expect(daysWithoutBetween(DateTime(2026, 12, 6), DateTime(2026, 12, 5)), 0);
      expect(daysWithoutBetween(DateTime(2026, 12, 6), DateTime(2026, 12, 4)), 1);
      expect(daysWithoutBetween(DateTime(2026, 12, 6, 1), DateTime(2026, 12, 6, 23)), 0);
      expect(daysWithoutBetween(DateTime(2026, 12, 6), DateTime(2026, 11, 26)), 9);
    });

    test('anterior e seguinte', () {
      final items = [_ci('c', 0), _ci('a', 4), _ci('b', 2)];
      final n = neighborsOf(items, 'b');
      expect(n.previous!.id, 'a');
      expect(n.next!.id, 'c');
      expect(neighborsOf(items, 'a').previous, isNull);
      expect(neighborsOf(items, 'c').next, isNull);
      expect(neighborsOf(items, 'zz').previous, isNull);
    });

    test('rótulos de data e número', () {
      expect(shortDayLabel(DateTime(2026, 12, 5)), 'sáb, 5 dez');
      expect(dayMonthLabel(DateTime(2026, 11, 7)), '7 nov');
      expect(oneDecimal(6.25), '6,3');
      expect(oneDecimal(5), '5,0');
    });
  });
}
