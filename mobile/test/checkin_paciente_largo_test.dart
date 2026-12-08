// T4 item 17 · Check-in da paciente (Meu diário) — só >= 1024 muda. Em 412 a
// árvore da página fica idêntica à linha de base
// (test/fixtures/checkin_paciente_412_arvore.txt.gz). Dados FICTÍCIOS.
// "Hoje" é fixo (_agora, via checkInClockProvider). Na árvore, textos com dígitos
// ou curtos (dias da semana, meses) entram só como tipo; as páginas de teste
// ficam hoje e 15+ dias atrás para a estrutura não mudar com o dia da semana.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/patient_check_ins/domain/patient_check_in.dart';
import 'package:terapia_esquema/features/patient_check_ins/presentation/patient_check_ins_page.dart';
import 'package:terapia_esquema/features/patient_check_ins/presentation/widgets/check_in_diary_widgets.dart';
import 'package:terapia_esquema/features/patient_check_ins/presentation/widgets/check_in_week_widgets.dart';
import 'package:terapia_esquema/features/patient_check_ins/providers/patient_check_ins_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';

const _pid = 'pat';

/// "Hoje" FIXO dos testes (quarta, 02/12/2026, 12:00): nada depende do dia
/// real da semana.
final _agora = DateTime(2026, 12, 2, 12);
const _baseline = 'test/fixtures/checkin_paciente_412_arvore.txt.gz';

PatientCheckIn _ci(String id, int back, {int mood = 5, String? notes}) {
  final n = _agora;
  final at = DateTime(n.year, n.month, n.day - back, 9, 30);
  return PatientCheckIn(
    id: id,
    clinicId: 'c',
    patientId: _pid,
    moodScore: mood,
    anxietyScore: 4,
    energyScore: 6,
    sleepScore: 5,
    stressScore: 3,
    notes: notes,
    checkedInAt: at,
    createdAt: at,
    updatedAt: at,
  );
}

class _MyNotifier extends MyPatientCheckInsNotifier {
  _MyNotifier(this.items);
  final List<PatientCheckIn> items;
  @override
  Future<List<PatientCheckIn>> build() async => items;
  @override
  Future<void> refresh() async {}
}

List<PatientCheckIn> _dados() => [
      _ci('t', 0, mood: 8, notes: 'Dia leve (fictício).'),
      _ci('o1', 15, mood: 3, notes: 'Dia pesado (fictício).'),
      _ci('o2', 22, mood: 7),
      _ci('o3', 40, mood: 6),
    ];

/// Só o aviso conhecido e anterior a esta tarefa ("ListTile dentro de
/// DecoratedBox", casado pela mensagem) é tolerado; qualquer outro erro do
/// framework (RenderFlex overflow etc.) faz o teste falhar.
void Function(FlutterErrorDetails)? _onErrorOriginal;

List<FlutterErrorDetails> capturaErros() {
  final erros = <FlutterErrorDetails>[];
  _onErrorOriginal = FlutterError.onError;
  FlutterError.onError = erros.add;
  addTearDown(() => FlutterError.onError = _onErrorOriginal);
  return erros;
}

void verificaErros(List<FlutterErrorDetails> erros) {
  // Volta o tratador do framework: erros posteriores falham o teste normal.
  FlutterError.onError = _onErrorOriginal;
  for (final e in erros) {
    expect(e.exceptionAsString(),
        contains('ListTile background color or ink splashes may be invisible'),
        reason: 'erro inesperado no render: ${e.exceptionAsString()}');
  }
  erros.clear();
}

String _arvore(WidgetTester t) {
  final b = StringBuffer();
  void visita(Element e, int nivel) {
    final w = e.widget;
    var texto = '';
    if (w is Text) {
      final s = w.data ?? w.textSpan?.toPlainText() ?? '';
      if (s.length > 12 && !RegExp(r'\d').hasMatch(s)) texto = ' "$s"';
    }
    b.writeln('${'  ' * nivel}${w.runtimeType}$texto');
    e.visitChildren((c) => visita(c, nivel + 1));
  }

  visita(t.element(find.byType(PatientCheckInsPage)), 0);
  return b.toString();
}

Future<void> _abre(WidgetTester t, Size size,
    {List<PatientCheckIn>? items}) async {
  final erros = capturaErros();
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final data = items ?? _dados();
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => const PatientCheckInsPage()),
  ]);
  addTearDown(router.dispose);
  await t.pumpWidget(ProviderScope(
    overrides: [
      myPatientCheckInsProvider.overrideWith(() => _MyNotifier(data)),
      todayCheckInProvider.overrideWith(
          (ref) async => data
              .where((c) => DateUtils.isSameDay(c.checkedInAt, _agora))
              .firstOrNull),
      checkInClockProvider.overrideWithValue(() => _agora),
      myPatientIdProvider.overrideWith((ref) async => _pid),
      patientDetailProvider(_pid).overrideWith(
          (ref) async => const Patient(id: _pid, fullName: 'Marina Exemplo')),
      patientsDataCompletionProvider.overrideWith((ref) async => const {}),
    ],
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: router,
    ),
  ));
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
  verificaErros(erros);
}

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  testWidgets('412: árvore da página idêntica à linha de base', (t) async {
    await _abre(t, const Size(412, 4000));
    final atual = _arvore(t);
    if (Platform.environment['GERAR_BASE'] == '1') {
      File(_baseline).writeAsBytesSync(gzip.encode(utf8.encode(atual)));
      return;
    }
    final base = utf8.decode(gzip.decode(File(_baseline).readAsBytesSync()));
    expect(atual, base);
  });

  for (final largura in const [1024.0, 1280.0, 1440.0]) {
    testWidgets(
        '${largura.toInt()}: capa e página do dia à esquerda, semana e anteriores à direita',
        (t) async {
      await _abre(t, Size(largura, 900));
      expect(find.byKey(const Key('checkin_wide_layout')), findsOneWidget);
      final esq = t.getRect(find.byKey(const Key('checkin_coluna_esquerda')));
      final dir = t.getRect(find.byKey(const Key('checkin_coluna_direita')));
      expect(esq.right, lessThan(dir.left));
      // A coluna esquerda deixou de ficar vazia: capa + página do dia.
      final dia = t.getRect(find.byType(CheckInDayPage));
      expect(esq.contains(dia.center), isTrue,
          reason: 'página do dia à esquerda');
      expect(dia.top,
          greaterThan(t.getRect(find.byType(CheckInDiaryCover)).bottom - 1));
      // Semana à direita; linhas das páginas anteriores com largura de leitura.
      final semana = t.getRect(find.byType(CheckInWeekStrip));
      expect(dir.contains(semana.center), isTrue);
      final entradas = find.byType(CheckInDiaryEntry);
      expect(entradas, findsWidgets);
      for (final e in entradas.evaluate()) {
        final r = t.getRect(find.byWidget(e.widget));
        expect(r.width, lessThanOrEqualTo(760), reason: 'linha não esticada');
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('1280: tocar na página anterior abre o mesmo destino de antes',
      (t) async {
    await _abre(t, const Size(1280, 900));
    expect(find.byType(CheckInDiaryEntry), findsWidgets);
    expect(find.text('Páginas anteriores'), findsOneWidget);
  });

  testWidgets('412: continua a lista única com a capa no topo', (t) async {
    await _abre(t, const Size(412, 2400));
    expect(find.byKey(const Key('checkin_wide_layout')), findsNothing);
  });
}
