// Linha do tempo horizontal: marcos, folha de registrar/ver/editar, leitor de
// tela em ordem, 360 px com texto 1,3 e claro/escuro. Dados fictícios.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/core/theme/app_theme.dart';
import 'package:terapia_esquema/core/theme/mental_map_theme_preference.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/life_story/data/life_story_repository.dart';
import 'package:terapia_esquema/features/life_story/domain/life_story_enums.dart';
import 'package:terapia_esquema/features/life_story/domain/life_timeline_event.dart';
import 'package:terapia_esquema/features/life_story/domain/timeline_person.dart';
import 'package:terapia_esquema/features/life_story/presentation/my_timeline_page.dart';
import 'package:terapia_esquema/features/life_story/providers/life_story_providers.dart';
import 'package:terapia_esquema/features/patient_timeline/data/patient_timeline_repository.dart';
import 'package:terapia_esquema/features/patient_timeline/domain/patient_timeline_event.dart';
import 'package:terapia_esquema/features/patient_timeline/domain/patient_timeline_event_input.dart';
import 'package:terapia_esquema/features/patient_timeline/presentation/patient_timeline_page.dart';
import 'package:terapia_esquema/features/patient_timeline/providers/patient_timeline_providers.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/timeline_line/presentation/timeline_look.dart';

import 'support_mapa_lab_fixture.dart';

PatientTimelineEvent _event(
  String id,
  String title, {
  String? stage,
  String? chapter,
  int? age,
  DateTime? date,
  String? description,
  bool sensitive = false,
}) =>
    PatientTimelineEvent(
      id: id,
      clinicId: 'c1',
      patientId: 'pac-1',
      title: title,
      periodLabel: stage,
      lifeChapter: chapter,
      ageAtEvent: age,
      eventDate: date,
      description: description,
      isSensitive: sensitive,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

List<PatientTimelineEvent> _sample() => [
      _event('adu', 'Primeiro emprego', stage: 'Vida adulta', age: 22),
      _event('inf2', 'Mudança de cidade',
          stage: 'Infância', age: 8, description: 'Fomos para outra cidade.'),
      _event('inf1', 'Nascimento da irmã', stage: 'Infância', age: 3),
      _event('sen', 'Perda do avô', stage: 'Adolescência', sensitive: true),
    ];

/// Guarda em memória e anota o que a tela mandou gravar.
class _Repo implements PatientTimelineRepository {
  _Repo(this.items);

  final List<PatientTimelineEvent> items;
  final created = <PatientTimelineEventInput>[];
  final updated = <(String, PatientTimelineEventInput)>[];
  bool fail = false;

  PatientTimelineEvent _from(String id, PatientTimelineEventInput i) =>
      _event(id, i.title.trim(),
          stage: i.periodLabel,
          date: i.eventDate,
          description: i.description,
          sensitive: i.isSensitive);

  @override
  Future<List<PatientTimelineEvent>> listForPatient(String patientId) async =>
      [...items];

  @override
  Future<PatientTimelineEvent?> getById(String id) async =>
      items.where((e) => e.id == id).firstOrNull;

  @override
  Future<({String patientId, String clinicId})> resolvePatientContext({
    String? patientId,
  }) async =>
      (patientId: patientId ?? 'pac-1', clinicId: 'c1');

  @override
  Future<PatientTimelineEvent> create({
    required String clinicId,
    required String patientId,
    required PatientTimelineEventInput input,
    String? createdBy,
  }) async {
    if (fail) throw StateError('sem rede');
    created.add(input);
    final event = _from('novo', input);
    items.add(event);
    return event;
  }

  @override
  Future<PatientTimelineEvent> update({
    required String id,
    required PatientTimelineEventInput input,
  }) async {
    updated.add((id, input));
    final event = _from(id, input);
    items[items.indexWhere((e) => e.id == id)] = event;
    return event;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _open(
  WidgetTester t,
  _Repo repo, {
  Size size = const Size(412, 915),
  double scale = 1,
  bool appDark = false,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      authControllerProvider.overrideWith((ref) => FakeMapAuth(mapPsiProfile)),
      patientTimelineRepositoryProvider.overrideWithValue(repo),
      patientDetailProvider('pac-1').overrideWith((ref) => Patient(
            id: 'pac-1',
            fullName: 'Marina Silveira',
            birthDate: DateTime(1994, 5, 10),
          )),
      patientsDataCompletionProvider.overrideWith((ref) async => {}),
      myPatientIdProvider.overrideWith((ref) => 'pac-1'),
    ],
    child: MaterialApp(
      theme: appDark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: const StaffPatientTimelinePage(
          role: ProfileRole.psychologist, patientId: 'pac-1'),
    ),
  ));
  await _settle(t);
}

Finder _mark(String id) => find.byKey(ValueKey('timeline-mark-$id'));
Finder _point(String id) => find.byKey(ValueKey('timeline-event-$id'));

Future<void> _tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await _settle(t);
  await t.tap(finder);
  await _settle(t);
}

/// Toca no ponto pelo centro do cartão (o título).
Future<void> _tapEvent(WidgetTester t, String title) =>
    _tap(t, find.text(title).first);

TimelinePalette _palette(WidgetTester t) =>
    TimelinePalette.of(t.element(find.text('Linha do tempo clínica')));

LifeTimelineEvent _mine(
  String id,
  String title,
  LifeChapter? chapter, {
  int? age,
  String? description,
}) =>
    LifeTimelineEvent(
      id: id,
      patientId: 'pac-1',
      title: title,
      lifeChapter: chapter,
      ageAtEvent: age,
      description: description,
      createdBy: 'pac-user',
    );

class _LifeRepo implements LifeStoryRepository {
  _LifeRepo(this.items);

  final List<LifeTimelineEvent> items;
  final created = <LifeTimelineEvent>[];
  final updated = <(String, LifeTimelineEvent)>[];
  bool fail = false;

  @override
  String? get currentUserId => 'pac-user';

  @override
  Future<String> getPatientIdForCurrentProfile() async => 'pac-1';

  @override
  Future<List<LifeTimelineEvent>> loadTimeline(String patientId) async =>
      [...items];

  @override
  Future<List<TimelinePerson>> loadPeople(String patientId) async => [];

  @override
  Future<String> createEvent({
    required String patientId,
    required LifeTimelineEvent event,
    required List<String> personIds,
  }) async {
    if (fail) throw StateError('sem rede');
    created.add(event);
    items.add(_mine('novo', event.title, event.lifeChapter,
        age: event.ageAtEvent));
    return 'novo';
  }

  @override
  Future<void> updateEvent({
    required String eventId,
    required LifeTimelineEvent event,
  }) async {
    updated.add((eventId, event));
    items[items.indexWhere((e) => e.id == eventId)] = _mine(
        eventId, event.title, event.lifeChapter,
        age: event.ageAtEvent, description: event.description);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<LifeTimelineEvent> _myLife() => [
      _mine('m1', 'Nasci prematura', LifeChapter.birth),
      _mine('m3', 'Mudança de cidade', LifeChapter.childhood,
          age: 8, description: 'Fomos para outra cidade.'),
      _mine('m2', 'Nascimento da irmã', LifeChapter.earlyYears, age: 3),
    ];

Future<void> _openMine(
  WidgetTester t,
  _LifeRepo repo, {
  Size size = const Size(412, 915),
  double scale = 1,
  bool appDark = false,
}) async {
  SharedPreferences.setMockInitialValues(
      {'coach_seen_tour_linha_do_tempo': true});
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      authControllerProvider
          .overrideWith((ref) => FakeMapAuth(mapPatientProfile)),
      lifeStoryRepositoryProvider.overrideWithValue(repo),
      patientDetailProvider('pac-1').overrideWith((ref) => Patient(
            id: 'pac-1',
            fullName: 'Marina Silveira',
            birthDate: DateTime(1994, 5, 10),
          )),
      patientsDataCompletionProvider.overrideWith((ref) async => {}),
      myPatientIdProvider.overrideWith((ref) => 'pac-1'),
    ],
    child: MaterialApp(
      theme: appDark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: const MyTimelinePage(),
    ),
  ));
  await _settle(t);
}

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('marcos', () {
    test('etapas do formulário sempre; o resto só com acontecimento', () {
      final marks = staffTimelineMarks(const [],
          birth: DateTime(1994, 5, 10), today: DateTime(2026, 12, 5));
      expect(marks.map((m) => m.label), [
        'Nascimento',
        'Infância',
        'Adolescência',
        'Vida adulta',
        'Maturidade',
        'Hoje',
      ]);
      expect(marks.where((m) => m.addable).map((m) => m.label), [
        'Nascimento',
        'Infância',
        'Adolescência',
        'Vida adulta',
        'Maturidade',
      ]);
      expect(marks.first.caption, '1994');
      expect(marks.last.caption, '2026');
    });

    test('nenhum acontecimento some; Nascimento não recebe o da irmã', () {
      final marks = staffTimelineMarks([
        ..._sample(),
        _event('nasc', 'Nasci prematura', chapter: 'birth'),
        _event('cedo', 'Creche', chapter: 'early_years'),
        _event('atual', 'Mudança de casa', chapter: 'today'),
        _event('nsei', 'Um susto', chapter: 'cannot_locate'),
        _event('solto', 'Registro antigo', stage: 'Faculdade'),
      ], birth: DateTime(1994, 5, 10), today: DateTime(2026, 12, 5));
      Map<String, List<String>> by = {
        for (final m in marks) m.label: [for (final e in m.entries) e.id],
      };
      expect(by['Nascimento'], ['nasc']);
      expect(by['Primeiros anos'], ['cedo']);
      expect(by['Infância'], ['inf1', 'inf2'], reason: 'ordem pela idade');
      expect(by['Hoje'], ['atual']);
      expect(by['Não consigo localizar exatamente'], ['nsei']);
      expect(by['Não informado'], ['solto']);
      expect(by.values.expand((e) => e).length, 9);
    });

    test('Nascimento da psicóloga: sem idade ou 0 primeiro; o resto igual', () {
      final marks = staffTimelineMarks([
        _event('dois', 'Internação', chapter: 'birth', age: 2),
        _event('um', 'Alta', chapter: 'birth', date: DateTime(1995, 6, 1)),
        _event('sem', 'Nascimento', chapter: 'birth'),
        _event('zero', 'Parto', chapter: 'birth', age: 0),
        _event('i9', 'Escola', stage: 'Infância', age: 9),
        _event('is', 'Sem idade', stage: 'Infância'),
      ], birth: DateTime(1994, 5, 10), today: DateTime(2026, 12, 5));
      List<String> ids(String label) => [
            for (final e in marks.firstWhere((m) => m.label == label).entries)
              e.id,
          ];
      expect(ids('Nascimento'), ['zero', 'sem', 'um', 'dois']);
      // Fora do Nascimento: pela idade, sem idade no fim.
      expect(ids('Infância'), ['i9', 'is']);
    });

    test('ano no ponto só com a data de nascimento', () {
      final aged = _event('a', 'x', stage: 'Infância', age: 8);
      expect(timelineWhen(aged, DateTime(1994, 5, 10)), '8 anos · 2002');
      expect(timelineWhen(aged, null), '8 anos');
      final dated = _event('b', 'y', date: DateTime(2009, 3, 2));
      expect(timelineWhen(dated, DateTime(1994, 5, 10)), '14 anos · 2009');
      expect(timelineWhen(dated, null), '02/03/2009');
      expect(timelineWhen(_event('c', 'z', stage: 'Infância'), null),
          'Infância');
    });
  });

  testWidgets('linha sem lista embaixo, com ajuda e botões', (t) async {
    await _open(t, _Repo(_sample()));
    expect(find.text('4 acontecimentos registrados'), findsOneWidget);
    expect(find.text('1 sensível(is)'), findsOneWidget);
    expect(find.text('Arraste para os lados. Toque num marco para registrar.'),
        findsOneWidget);
    for (final e in _sample()) {
      expect(find.text(e.title), findsOneWidget);
    }
    expect(find.text('Fomos para outra cidade.'), findsNothing);
    final line = find.byKey(const ValueKey('timeline-scroll'));
    double offset() => t
        .state<ScrollableState>(
            find.descendant(of: line, matching: find.byType(Scrollable)))
        .position
        .pixels;
    expect(offset(), 0);
    await _tap(t, find.byTooltip('Próximo'));
    expect(offset(), 300);
    await _tap(t, find.byTooltip('Anterior'));
    expect(offset(), 0);
    await t.drag(line, const Offset(-250, 0));
    await _settle(t);
    expect(offset(), greaterThan(150));
  });

  testWidgets('criar pela folha: etapa do marco, salvar e ver na linha',
      (t) async {
    final repo = _Repo(_sample());
    await _open(t, repo);
    await _tap(t, _mark('Infância'));
    expect(find.text('Novo evento'), findsWidgets);
    expect(find.text('Etapa da vida *'), findsOneWidget);
    await t.enterText(
        find.byKey(const ValueKey('psy-title')), 'Ganhei um cachorro');
    await _tap(t, find.text('Salvar'));
    expect(repo.created.single.periodLabel, 'Infância');
    expect(repo.created.single.title, 'Ganhei um cachorro');
    expect(find.byKey(const ValueKey('psy-flow-save')), findsNothing);
    expect(find.text('Ganhei um cachorro'), findsOneWidget);
    expect(find.text('5 acontecimentos registrados'), findsOneWidget);
    expect(_point('novo'), findsOneWidget);
    // A linha rolou até o ponto salvo.
    final box = t.getRect(find.text('Ganhei um cachorro'));
    expect(box.left, greaterThanOrEqualTo(0));
    expect(box.right, lessThanOrEqualTo(412));
  });

  testWidgets('"+" no Nascimento abre como "Novo evento", sem etapa',
      (t) async {
    await _open(t, _Repo(_sample()));
    expect(
        find.descendant(
            of: _mark('Nascimento'), matching: find.byIcon(Icons.add)),
        findsOneWidget);
    await _tap(t, _mark('Nascimento'));
    expect(find.text('Novo evento'), findsWidgets);
    expect(find.text('Etapa da vida *'), findsOneWidget);
    final accent = _palette(t).accent;
    for (final stage in [
      'Infância',
      'Adolescência',
      'Vida adulta',
      'Maturidade',
    ]) {
      final chip =
          t.widget<Material>(find.byKey(ValueKey('psy-stage-$stage')));
      expect(chip.color, isNot(accent), reason: stage);
    }
    expect(find.byKey(const ValueKey('psy-stage-Nascimento')), findsNothing);
  });

  for (final (size, scale) in const [
    (Size(412, 915), 1.0),
    (Size(360, 780), 1.3),
  ]) {
    testWidgets(
        'vazia: colunas baixas e a frase sem rolar '
        '(${size.width.toInt()}, texto $scale)', (t) async {
      // Barra de status e de navegação do aparelho.
      t.view.padding = const FakeViewPadding(top: 24, bottom: 48);
      t.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
      await _open(t, _Repo([]), size: size, scale: scale);
      expect(t.takeException(), isNull);
      final message =
          t.getRect(find.text('Nenhum evento registrado para este paciente.'));
      // A ficha não é tela de primeiro nível: sem o menu de baixo do app.
      expect(message.bottom, lessThanOrEqualTo(size.height - 48));
      expect(t.getSize(find.byKey(const ValueKey('timeline-scroll'))).height,
          lessThan(240));
      expect(find.text('1994'), findsOneWidget);
    });
  }

  testWidgets('6 passos com os campos de hoje, na ordem', (t) async {
    final repo = _Repo([]);
    await _open(t, repo);
    await _tap(t, find.text('Novo evento'));
    final steps = <List<String>>[
      [
        'Etapa da vida *',
        'Título *',
        'Descrição do evento',
        'Data do evento (opcional)',
        'Observações',
      ],
      ['1. Esse evento impactou em qual necessidade emocional?'],
      ['2. Que emoções você sentiu na época?'],
      [
        '3. Significado',
        'O que você concluiu sobre você mesmo?',
        'O que você concluiu sobre os outros?',
        'O que você concluiu sobre o mundo?',
      ],
      ['4. O que você fez para lidar com isso?', 'Me afastei / evitei sentir'],
      [
        '5. Ponte com o presente',
        'Esse evento ainda influencia sua vida hoje?',
        'Em quais áreas?',
        'Quando algo parecido acontece hoje, você reage como?',
        'Conteúdo sensível',
      ],
    ];
    final next = find.byKey(const ValueKey('psy-flow-next'));
    for (var i = 0; i < steps.length; i++) {
      for (final text in steps[i]) {
        expect(find.text(text), findsOneWidget, reason: 'passo ${i + 1}');
      }
      if (i < steps.length - 1) {
        expect(find.text('Salvar'), findsOneWidget, reason: 'passo ${i + 1}');
        await _tap(t, next);
      } else {
        expect(find.text('Concluir'), findsOneWidget, reason: 'última etapa');
      }
    }
    await _tap(t, find.byTooltip('Voltar').last);
    expect(find.text('Me afastei / evitei sentir'), findsOneWidget);
  });

  testWidgets('validações de hoje: etapa, título e "Outro"', (t) async {
    final repo = _Repo([]);
    await _open(t, repo);
    await _tap(t, find.text('Novo evento'));
    await _tap(t, find.byKey(const ValueKey('psy-flow-next')));
    await _tap(t, find.text('Salvar'));
    expect(find.text('Selecione a etapa da vida.'), findsOneWidget);
    expect(find.text('Informe o título.'), findsOneWidget);
    await _tap(t, find.byKey(const ValueKey('psy-stage-Maturidade')));
    await t.enterText(find.byKey(const ValueKey('psy-title')), 'Aposentadoria');
    await _tap(t, find.byKey(const ValueKey('psy-flow-next')));
    await _tap(t, find.text('Outra'));
    await _tap(t, find.byKey(const ValueKey('psy-flow-next')));
    await _tap(t, find.text('Salvar'));
    expect(find.text('Descreva a outra necessidade emocional.'), findsOneWidget);
    expect(repo.created, isEmpty);
    await t.enterText(
        find.byKey(const ValueKey('psy-need-other')), 'Descanso');
    repo.fail = true;
    await _tap(t, find.text('Salvar'));
    expect(find.text('Não foi possível salvar.'), findsOneWidget);
    repo.fail = false;
    await _tap(t, find.text('Salvar'));
    expect(repo.created.single.emotionalNeedOther, 'Descanso');
    expect(repo.created.single.periodLabel, 'Maturidade');
  });

  testWidgets('sair com algo preenchido pergunta antes', (t) async {
    final repo = _Repo([]);
    await _open(t, repo);
    // Sem preencher nada, fecha direto.
    await _tap(t, _mark('Infância'));
    await _tap(t, find.byTooltip('Fechar'));
    expect(find.byKey(const ValueKey('psy-flow-save')), findsNothing);
    await _tap(t, _mark('Infância'));
    await t.enterText(find.byKey(const ValueKey('psy-title')), 'Rascunho');
    await _settle(t);
    await _tap(t, find.byTooltip('Fechar'));
    expect(find.text('Você tem informações não salvas'), findsOneWidget);
    await _tap(t, find.text('Continuar editando'));
    expect(find.text('Rascunho'), findsOneWidget);
    // Toque fora da folha também passa pela pergunta.
    await t.tapAt(const Offset(200, 20));
    await _settle(t);
    await _tap(t, find.text('Sair sem salvar'));
    expect(find.byKey(const ValueKey('psy-flow-save')), findsNothing);
    expect(repo.created, isEmpty);
  });

  testWidgets('ver e editar pelo ponto', (t) async {
    final repo = _Repo(_sample());
    await _open(t, repo);
    await _tapEvent(t, 'Mudança de cidade');
    expect(find.text('Fomos para outra cidade.'), findsOneWidget);
    expect(find.text('Excluir'), findsNothing);
    await _tap(t, find.text('Editar evento'));
    expect(find.byKey(const ValueKey('psy-title')), findsOneWidget);
    await t.enterText(
        find.byKey(const ValueKey('psy-title')), 'Mudança de estado');
    await _tap(t, find.text('Salvar'));
    expect(repo.updated.single.$1, 'inf2');
    expect(repo.updated.single.$2.description, 'Fomos para outra cidade.');
    expect(repo.created, isEmpty);
    expect(find.text('Mudança de estado'), findsOneWidget);
    expect(find.text('Mudança de cidade'), findsNothing);
  });

  testWidgets('sensível: cadeado na linha e aviso ao ver', (t) async {
    await _open(t, _Repo(_sample()));
    await t.ensureVisible(find.text('Perda do avô'));
    await _settle(t);
    expect(find.text('Conteúdo sensível'), findsOneWidget);
    await _tapEvent(t, 'Perda do avô');
    expect(find.text('Evento marcado como sensível'), findsOneWidget);
  });

  testWidgets('leitor de tela na ordem cronológica', (t) async {
    final handle = t.ensureSemantics();
    await _open(t, _Repo(_sample()));
    final labels = <String>[];
    void walk(SemanticsNode node) {
      if (node.label.isNotEmpty) labels.add(node.label);
      for (final child in node.debugListChildrenInOrder(
          DebugSemanticsDumpOrder.traversalOrder)) {
        walk(child);
      }
    }

    walk(t.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode ??
        t.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
    final expected = [
      'Adicionar acontecimento em Nascimento',
      'Adicionar acontecimento em Infância',
      'Nascimento da irmã, 3 anos · 1997',
      'Mudança de cidade, 8 anos · 2002',
      'Adicionar acontecimento em Adolescência',
      'Perda do avô, Adolescência, conteúdo sensível',
      'Adicionar acontecimento em Vida adulta',
      'Primeiro emprego, 22 anos · 2016',
      'Adicionar acontecimento em Maturidade',
    ];
    expect(labels.where(expected.contains).toList(), expected);
    expect(find.bySemanticsLabel('Alternar tema claro e escuro'),
        findsOneWidget);
    expect(find.bySemanticsLabel('Anterior'), findsOneWidget);
    expect(find.bySemanticsLabel('Próximo'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('leitor de tela: o "+" diz onde adiciona; sem "+", só o nome',
      (t) async {
    final handle = t.ensureSemantics();
    await _open(t, _Repo([_event('cedo', 'Creche', chapter: 'early_years')]));
    for (final mark in [
      'Nascimento',
      'Infância',
      'Adolescência',
      'Vida adulta',
      'Maturidade',
    ]) {
      expect(find.bySemanticsLabel('Adicionar acontecimento em $mark'),
          findsOneWidget,
          reason: mark);
    }
    // O ano do nascimento segue sendo lido, no texto sob o ponto.
    expect(find.bySemanticsLabel('1994'), findsOneWidget);
    expect(find.bySemanticsLabel('Primeiros anos'), findsOneWidget);
    expect(find.bySemanticsLabel('Hoje, 2026'), findsOneWidget);
    expect(find.bySemanticsLabel('Adicionar acontecimento em Primeiros anos'),
        findsNothing);

    // Paciente: todos os períodos têm "+".
    await _openMine(t, _LifeRepo(_myLife()));
    for (final c in LifeChapter.values) {
      expect(find.bySemanticsLabel('Adicionar acontecimento em ${c.label}'),
          findsOneWidget,
          reason: c.label);
    }
    handle.dispose();
  });

  testWidgets('claro e escuro: segue o app, o botão troca e guarda',
      (t) async {
    await _open(t, _Repo(_sample()));
    expect(_palette(t).dark, isFalse);
    await _tap(t, find.byTooltip('Alternar tema claro e escuro'));
    expect(_palette(t).page, const Color(0xFF141B2B));
    expect(_palette(t).ink, const Color(0xFFF2F5FB));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(visualThemeKey(mapPsiProfile.id)), 'dark');
    // A folha abre no mesmo tema.
    await _tap(t, _mark('Infância'));
    expect(
        TimelinePalette.of(t.element(find.text('Etapa da vida *'))).dark,
        isTrue);
    await _open(t, _Repo(_sample()), appDark: true);
    expect(_palette(t).dark, isTrue, reason: 'escolha guardada');
    SharedPreferences.setMockInitialValues({});
    await _open(t, _Repo(_sample()), appDark: true);
    expect(_palette(t).dark, isTrue, reason: 'sem escolha, segue o app');
  });

  group('Minha História', () {
    final next = find.byKey(const ValueKey('life-flow-next'));
    final save = find.byKey(const ValueKey('life-flow-save'));

    test('marcos: os 7 períodos; o resto em "Outros momentos"', () {
      final marks = lifeTimelineMarks(
          [..._myLife(), _mine('x', 'Registro antigo', null)],
          birth: DateTime(1994, 5, 10));
      expect(marks.map((m) => m.label), [
        for (final c in LifeChapter.values) c.label,
        'Outros momentos',
      ]);
      expect(marks.first.entries.single.id, 'm1');
      expect(marks[1].entries.single.when, '3 anos · 1997');
      expect(marks.last.addable, isFalse);
      final filtered = lifeTimelineMarks(_myLife(), addable: false);
      expect(filtered.map((m) => m.label),
          ['Nascimento', 'Primeiros anos', 'Infância']);
    });

    test('Nascimento: sem idade ou idade 0 vem primeiro; o resto igual', () {
      final marks = lifeTimelineMarks([
        _mine('dois', 'Internação', LifeChapter.birth, age: 2),
        _mine('um', 'Alta', LifeChapter.birth, age: 1),
        _mine('sem', 'Nascimento', LifeChapter.birth),
        _mine('zero', 'Parto', LifeChapter.birth, age: 0),
        _mine('c9', 'Creche', LifeChapter.earlyYears, age: 4),
        _mine('cs', 'Sem idade', LifeChapter.earlyYears),
        _mine('c0', 'Colo', LifeChapter.earlyYears, age: 0),
      ]);
      List<String> ids(int i) => [for (final e in marks[i].entries) e.id];
      expect(ids(0), ['zero', 'sem', 'um', 'dois']);
      // Fora do Nascimento: pela idade, sem idade no fim.
      expect(ids(1), ['c0', 'c9', 'cs']);
    });

    testWidgets('linha contínua com 2 acontecimentos no Nascimento',
        (t) async {
      await _openMine(
          t,
          _LifeRepo([
            _mine('n1', 'Nascimento', LifeChapter.birth),
            _mine('n2', 'Hospital', LifeChapter.birth, age: 2),
            _mine('p1', 'Creche', LifeChapter.earlyYears, age: 4),
          ]));
      Rect line(String id) =>
          t.getRect(find.byKey(ValueKey('timeline-line-$id')));
      double dot(String id) => t.getCenter(_point(id)).dx;
      final birth = line('birth');
      // Do primeiro ponto ao segundo há traço, sem buraco.
      expect(birth.left, closeTo(math.min(dot('n1'), dot('n2')), .5));
      expect(birth.right, greaterThanOrEqualTo(math.max(dot('n1'), dot('n2'))));
      // E emenda com o período seguinte.
      expect(line('earlyYears').left - birth.right, closeTo(8, .5));
    });

    testWidgets('vazia: convite de abertura e a linha para tocar', (t) async {
      await _openMine(t, _LifeRepo([]));
      expect(find.text('Vamos construir sua Linha do Tempo'), findsOneWidget);
      expect(find.text('Começar minha história'), findsOneWidget);
      expect(find.text('Adicionar acontecimento'), findsOneWidget);
      expect(_mark('birth'), findsOneWidget);
      await _tap(t, find.text('Começar minha história'));
      expect(find.text('Com que idade isso aconteceu?'), findsOneWidget);
    });

    testWidgets('criar pela folha: salvar sem título leva ao título',
        (t) async {
      final repo = _LifeRepo(_myLife());
      await _openMine(t, repo);
      await _tap(t, _mark('childhood'));
      // Período do marco já escolhido; sem idade ainda não salva.
      expect(t.widget<OutlinedButton>(save).onPressed, isNull);
      await t.enterText(find.byType(TextField).first, '9');
      await _settle(t);
      await _tap(t, save);
      expect(find.text('Como você chamaria esse momento?'), findsOneWidget);
      expect(repo.created, isEmpty);
      expect(t.widget<OutlinedButton>(save).onPressed, isNull);
      await t.enterText(
          find.byKey(const ValueKey('life-title')), 'Ganhei um cachorro');
      await _settle(t);
      await _tap(t, save);
      final sent = repo.created.single;
      expect(sent.lifeChapter, LifeChapter.childhood);
      expect(sent.ageAtEvent, 9);
      expect(save, findsNothing);
      expect(find.text('Ganhei um cachorro'), findsOneWidget);
      expect(find.text('9 anos · 2003'), findsOneWidget);
      expect(find.text('Este momento foi adicionado à sua história.'),
          findsOneWidget);
    });

    testWidgets('5 passos até a revisão; falha não fecha a folha', (t) async {
      final repo = _LifeRepo(_myLife())..fail = true;
      await _openMine(t, repo);
      await _tap(t, _mark('today'));
      await _tap(t, next);
      await t.enterText(find.byKey(const ValueKey('life-title')), 'Mudança');
      await _settle(t);
      await _tap(t, next);
      expect(find.text('Quem estava envolvido?'), findsOneWidget);
      await _tap(t, next);
      expect(find.text('Como você se sentiu?'), findsOneWidget);
      await _tap(t, next);
      expect(find.text('Tudo certo com esse momento?'), findsOneWidget);
      await _tap(t, find.text('Adicionar à minha história'));
      expect(find.text('Ocorreu um erro. Tente novamente.'), findsOneWidget);
      expect(find.text('Este momento foi adicionado à sua história.'),
          findsNothing);
      repo.fail = false;
      await _tap(t, find.text('Adicionar à minha história'));
      expect(repo.created.single.lifeChapter, LifeChapter.today);
      expect(find.text('Mudança'), findsOneWidget);
    });

    testWidgets('ver e editar pelo ponto; sair pergunta antes', (t) async {
      final repo = _LifeRepo(_myLife());
      await _openMine(t, repo);
      await _tapEvent(t, 'Mudança de cidade');
      expect(find.text('Fomos para outra cidade.'), findsOneWidget);
      expect(find.text('Aprofundar este momento'), findsOneWidget);
      expect(find.text('Excluir'), findsNothing);
      await _tap(t, find.text('Editar acontecimento'));
      expect(find.text('Editar momento'), findsOneWidget);
      await _tap(t, next);
      await t.enterText(
          find.byKey(const ValueKey('life-title')), 'Mudança de estado');
      await _settle(t);
      await _tap(t, find.byTooltip('Fechar'));
      expect(find.text('Você tem informações não salvas'), findsOneWidget);
      await _tap(t, find.text('Continuar editando'));
      await _tap(t, save);
      expect(repo.updated.single.$1, 'm3');
      expect(repo.updated.single.$2.description, 'Fomos para outra cidade.');
      expect(find.text('Mudança de estado'), findsOneWidget);
    });

    testWidgets('acontecimento da equipe: só leitura (sem editar nem aprofundar)',
        (t) async {
      final team = LifeTimelineEvent(
        id: 'eq1',
        patientId: 'pac-1',
        title: 'Registro da equipe',
        lifeChapter: LifeChapter.childhood,
        ageAtEvent: 8,
        createdBy: 'psi-user',
      );
      await _openMine(t, _LifeRepo([team, ..._myLife()]));
      await _tapEvent(t, 'Registro da equipe');
      expect(find.text('Editar acontecimento'), findsNothing);
      expect(find.text('Aprofundar este momento'), findsNothing);
      expect(find.textContaining('Registrado pela equipe'), findsOneWidget);
    });

    for (final dark in [false, true]) {
      testWidgets(
          '360 px e texto 1,3 sem estouro (${dark ? 'escuro' : 'claro'})',
          (t) async {
        await _openMine(t, _LifeRepo(_myLife()),
            size: const Size(360, 780), scale: 1.3, appDark: dark);
        expect(t.takeException(), isNull, reason: 'linha');
        await _tapEvent(t, 'Mudança de cidade');
        expect(t.takeException(), isNull, reason: 'ver');
        await _tap(t, find.text('Editar acontecimento'));
        for (var i = 0; i < 3; i++) {
          expect(t.takeException(), isNull, reason: 'passo ${i + 1}');
          await _tap(t, next);
        }
        expect(t.takeException(), isNull, reason: 'revisão');
        await _tap(t, find.byTooltip('Fechar'));
        await _tap(t, _mark('birth'));
        expect(t.takeException(), isNull, reason: 'novo');
      });
    }
  });

  test('contraste AA nos dois temas', () {
    double ratio(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
    }

    for (final p in [TimelinePalette.light, TimelinePalette.night]) {
      for (final (fg, bg) in [
        (p.ink, p.page),
        (p.ink2, p.page),
        (p.ink, p.card),
        (p.ink2, p.card),
        (p.accent, p.card),
        (p.ink, p.panel),
        (p.onAccent, p.accent),
        (p.ink, p.sheet),
        (p.ink2, p.sheet),
        (p.accent, p.field),
        (p.ink2, p.field),
        (p.accent, p.sheet),
      ]) {
        expect(ratio(fg, bg), greaterThanOrEqualTo(4.5),
            reason: '${p.dark} $fg $bg');
      }
    }
  });

  for (final dark in [false, true]) {
    testWidgets('360 px e texto 1,3 sem estouro (${dark ? 'escuro' : 'claro'})',
        (t) async {
      final repo = _Repo([
        ..._sample(),
        _event('longo',
            'Um acontecimento com um título bem comprido que não cabe inteiro',
            stage: 'Infância', age: 9, sensitive: true),
        _event('nsei', 'Um susto', chapter: 'cannot_locate'),
      ]);
      await _open(t, repo,
          size: const Size(360, 780), scale: 1.3, appDark: dark);
      expect(t.takeException(), isNull, reason: 'linha');
      await _tapEvent(t, 'Mudança de cidade');
      expect(t.takeException(), isNull, reason: 'ver');
      await _tap(t, find.text('Editar evento'));
      for (var i = 0; i < 5; i++) {
        expect(t.takeException(), isNull, reason: 'passo ${i + 1}');
        await _tap(t, find.byKey(const ValueKey('psy-flow-next')));
      }
      expect(t.takeException(), isNull, reason: 'passo 6');
    });
  }
}
