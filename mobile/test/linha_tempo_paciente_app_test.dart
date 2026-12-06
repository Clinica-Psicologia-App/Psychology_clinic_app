// Linha do tempo (M3, app): a paciente não marca "sensível", não edita o que a
// equipe registrou e vê erro (não silêncio) quando o banco afeta 0 linhas.
// Servidor HTTP local imita o PostgREST; dados fictícios.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:terapia_esquema/core/errors/app_exception.dart';
import 'package:terapia_esquema/features/initial_assessment/data/patient_history_repository.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/patient_history.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/timeline_entry.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/initial_assessment_history_page.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/widgets/timeline_event_editor.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/initial_assessment_providers.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/patient_history_providers.dart';
import 'package:terapia_esquema/features/life_story/data/life_story_repository.dart';
import 'package:terapia_esquema/features/life_story/domain/life_timeline_event.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';

const _pac = 'prof-paciente';
const _equipe = 'prof-psicologa';

Map<String, dynamic> _row(String id, String title, String? by,
        {bool sensitive = false}) =>
    {
      'id': id,
      'clinic_id': 'c1',
      'patient_id': 'pat-1',
      'created_by': by,
      'title': title,
      'life_chapter': 'childhood',
      'is_sensitive': sensitive,
      'shared_with_patient': false,
      'created_at': '2026-12-06T00:00:00Z',
      'updated_at': '2026-12-06T00:00:00Z',
    };

/// Servidor local: PATCH/DELETE devolvem [] quando `affected` é falso (RLS: 0 linhas).
class _Api {
  _Api({required this.affected});
  final bool affected;
  final requests = <({String method, String path, dynamic body})>[];
  late final HttpServer server;
  late final SupabaseClient client;

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final raw = await utf8.decoder.bind(request).join();
      requests.add((
        method: request.method,
        path: request.uri.path,
        body: raw.isEmpty ? null : jsonDecode(raw),
      ));
      final wantsObject =
          (request.headers.value('accept') ?? '').contains('pgrst.object');
      final List<Map<String, dynamic>> rows = affected ? [_row('e1', 'Meu', _pac)] : [];
      Object? reply = rows;
      var status = 200;
      if (wantsObject) {
        if (rows.isEmpty) {
          status = 406;
          reply = <String, dynamic>{'code': 'PGRST116', 'message': 'no rows'};
        } else {
          reply = rows.first;
        }
      }
      request.response.statusCode = status;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(reply));
      await request.response.close();
    });
    client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'chave-ficticia',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
  }

  Future<void> stop() async {
    await client.dispose();
    await server.close(force: true);
  }
}

class _Repo extends PatientHistoryRepository {
  _Repo(this.uid)
      : super(
          client: SupabaseClient('https://example.test', 'anon',
              authOptions: const AuthClientOptions(autoRefreshToken: false)),
        );
  final String uid;
  final updates = <({bool? isSensitive})>[];

  @override
  String? get currentUserId => uid;

  @override
  Future<TimelineEntry> updateEntry({
    required String eventId,
    required String filledByRole,
    required String title,
    lifeChapter,
    String? description,
    int? ageAtEvent,
    int? emotionalImpact,
    beliefs = const [],
    String? beliefOther,
    bool? isSensitive,
    bool? sharedWithPatient,
  }) async {
    updates.add((isSensitive: isSensitive));
    return TimelineEntry.fromJson(_row(eventId, title, uid));
  }
}

void main() {
  setUp(() => HttpOverrides.global = null);

  group('repositório', () {
    test('update que afeta 0 linhas vira erro (não silêncio)', () async {
      final api = _Api(affected: false);
      await api.start();
      addTearDown(api.stop);
      final repo = PatientHistoryRepository(client: api.client);
      await expectLater(
        repo.updateEntry(
            eventId: 'e-equipe', filledByRole: 'patient', title: 'x'),
        throwsA(isA<AppException>()),
      );
    });

    test('update normal devolve a linha; paciente não envia is_sensitive', () async {
      final api = _Api(affected: true);
      await api.start();
      addTearDown(api.stop);
      final repo = PatientHistoryRepository(client: api.client);
      final e = await repo.updateEntry(
          eventId: 'e1', filledByRole: 'patient', title: 'Meu');
      expect(e.createdBy, _pac);
      final patch = api.requests.firstWhere((r) => r.method == 'PATCH');
      expect((patch.body as Map).containsKey('is_sensitive'), isFalse);
    });

    test('equipe envia is_sensitive quando informado', () async {
      final api = _Api(affected: true);
      await api.start();
      addTearDown(api.stop);
      await PatientHistoryRepository(client: api.client).updateEntry(
          eventId: 'e1',
          filledByRole: 'psychologist',
          title: 'Meu',
          isSensitive: true);
      final patch = api.requests.firstWhere((r) => r.method == 'PATCH');
      expect((patch.body as Map)['is_sensitive'], true);
    });

    test('create da paciente não envia is_sensitive', () async {
      final api = _Api(affected: true);
      await api.start();
      addTearDown(api.stop);
      try {
        await PatientHistoryRepository(client: api.client)
            .createEntry(patientId: 'pat-1', filledByRole: 'patient', title: 'n');
      } catch (_) {/* contexto do paciente não é o foco */}
      for (final r in api.requests.where((r) => r.method == 'POST')) {
        expect((r.body as Map).containsKey('is_sensitive'), isFalse);
      }
    });

    test('delete que afeta 0 linhas avisa; com linha, segue em silêncio', () async {
      final none = _Api(affected: false);
      await none.start();
      addTearDown(none.stop);
      await expectLater(
        PatientHistoryRepository(client: none.client).deleteEntry('e-equipe'),
        throwsA(isA<AppException>()),
      );
      final some = _Api(affected: true);
      await some.start();
      addTearDown(some.stop);
      await PatientHistoryRepository(client: some.client).deleteEntry('e1');
    });

    test('Minha Linha do Tempo: update que afeta 0 linhas vira erro', () async {
      final api = _Api(affected: false);
      await api.start();
      addTearDown(api.stop);
      final event = LifeTimelineEvent.fromJson(_row('e-equipe', 'T', _equipe));
      expect(event.createdBy, _equipe);
      await expectLater(
        LifeStoryRepository(client: api.client)
            .updateEvent(eventId: 'e-equipe', event: event),
        throwsA(isA<AppException>()),
      );
      final ok = _Api(affected: true);
      await ok.start();
      addTearDown(ok.stop);
      await LifeStoryRepository(client: ok.client)
          .updateEvent(eventId: 'e1', event: event);
    });
  });

  group('editor', () {
    Future<_Repo> openEditor(WidgetTester tester,
        {required ProfileRole role, TimelineEntry? entry}) async {
      tester.view.physicalSize = const Size(900, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final repo = _Repo(role == ProfileRole.patient ? _pac : _equipe);
      await tester.pumpWidget(ProviderScope(
        overrides: [patientHistoryRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showTimelineEventEditor(
                context: context,
                ctx: InitialAssessmentContext(role: role, patientId: 'pat-1'),
                entry: entry,
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return repo;
    }

    final own = TimelineEntry.fromJson(_row('e1', 'Meu', _pac));

    testWidgets('paciente não vê o switch "Acontecimento sensível"', (t) async {
      await openEditor(t, role: ProfileRole.patient, entry: own);
      expect(find.text('Acontecimento sensível'), findsNothing);
    });

    testWidgets('psicóloga vê o switch', (t) async {
      await openEditor(t, role: ProfileRole.psychologist, entry: own);
      expect(find.text('Acontecimento sensível'), findsOneWidget);
    });

    testWidgets('paciente salva sem enviar is_sensitive', (t) async {
      final repo = await openEditor(t, role: ProfileRole.patient, entry: own);
      await t.ensureVisible(find.text('Salvar'));
      await t.tap(find.text('Salvar'));
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(repo.updates, hasLength(1));
      expect(repo.updates.single.isSensitive, isNull);
    });
  });

  group('Minha História (cartões)', () {
    Future<void> openPage(WidgetTester tester, ProfileRole role) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final ctx = InitialAssessmentContext(role: role, patientId: 'pat-1');
      final history = PatientHistory(patientId: 'pat-1', entries: [
        TimelineEntry.fromJson(_row('e1', 'Meu evento', _pac)),
        TimelineEntry.fromJson(_row('e2', 'Evento da equipe', _equipe)),
      ]);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          patientHistoryRepositoryProvider
              .overrideWithValue(_Repo(role == ProfileRole.patient ? _pac : _equipe)),
          patientHistoryProvider(ctx).overrideWith((ref) async => history),
        ],
        child: MaterialApp(
          home: InitialAssessmentHistoryPage(role: role, patientId: 'pat-1'),
        ),
      ));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    InkWell cardOf(WidgetTester t, String title) => t.widget<InkWell>(find.ancestor(
        of: find.text(title), matching: find.byType(InkWell)).first);

    testWidgets('paciente: o próprio abre, o da equipe é só leitura', (t) async {
      await openPage(t, ProfileRole.patient);
      expect(cardOf(t, 'Meu evento').onTap, isNotNull);
      expect(cardOf(t, 'Evento da equipe').onTap, isNull);
    });

    testWidgets('psicóloga abre os dois', (t) async {
      await openPage(t, ProfileRole.psychologist);
      expect(cardOf(t, 'Meu evento').onTap, isNotNull);
      expect(cardOf(t, 'Evento da equipe').onTap, isNotNull);
    });
  });
}
