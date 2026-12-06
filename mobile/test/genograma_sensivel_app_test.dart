// Genograma sensível (Etapa 2, app): o repositório não lê `notes` nem usa `*`
// em genogram_people/genogram_relationships (as observações vêm de
// get_genogram_notes), filtra o sensível para a paciente e os formulários
// escondem o switch "Conteúdo sensível" da paciente e travam linha da equipe.
// Banco (servidor HTTP local) e dados fictícios; nada de rede externa.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:terapia_esquema/features/genogram/data/genogram_repository.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_data.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_person.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_person_input.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_relationship.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_relationship_input.dart';
import 'package:terapia_esquema/features/genogram/domain/genogram_relationship_type.dart';
import 'package:terapia_esquema/features/genogram/presentation/genogram_person_form_page.dart';
import 'package:terapia_esquema/features/genogram/presentation/genogram_relationship_form_page.dart';
import 'package:terapia_esquema/features/genogram/providers/genogram_providers.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/genogram_person_entry.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/widgets/genogram_person_editor.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/initial_assessment_providers.dart';
import 'package:terapia_esquema/features/life_story/data/life_story_repository.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/domain/user_profile.dart';
import 'package:terapia_esquema/features/genogram/presentation/widgets/relation_tree_picker.dart';

import 'psychologist_desktop_fixtures.dart';

const _patientProfileId = 'prof-paciente';
const _staffId = 'prof-psicologa';
final _t = DateTime.utc(2026, 12, 6);

Map<String, dynamic> _person(
  String id,
  String name,
  String rel, {
  String? createdBy,
  bool sensitive = false,
}) =>
    {
      'id': id,
      'clinic_id': 'c1',
      'patient_id': 'pat-1',
      'created_by': createdBy,
      'full_name': name,
      'relationship_to_patient': rel,
      'is_deceased': false,
      'is_sensitive': sensitive,
      'created_at': _t.toIso8601String(),
      'updated_at': _t.toIso8601String(),
    };

Map<String, dynamic> _rel(
  String id,
  String a,
  String b, {
  String? createdBy,
  bool sensitive = false,
}) =>
    {
      'id': id,
      'clinic_id': 'c1',
      'patient_id': 'pat-1',
      'created_by': createdBy,
      'person_a_id': a,
      'person_b_id': b,
      'relationship_type': 'close',
      'is_adoptive': false,
      'is_sensitive': sensitive,
      'created_at': _t.toIso8601String(),
      'updated_at': _t.toIso8601String(),
    };

/// Servidor local que imita o PostgREST: guarda cada pedido e responde por rota.
class _Api {
  _Api({required this.notesRows, this.rpcFails = false});

  final List<Map<String, dynamic>> notesRows;
  final bool rpcFails;
  final requests = <({String method, String path, Map<String, String> query, dynamic body})>[];
  late final HttpServer server;
  late final SupabaseClient client;

  final people = [
    _person('p-self', 'Marina', 'Paciente', createdBy: _patientProfileId),
    _person('p-mae', 'Mãe', 'mother', createdBy: _staffId),
    _person('p-tio', 'Tio', 'uncle', createdBy: _staffId, sensitive: true),
    _person('p-irma', 'Irmã', 'sister', createdBy: _patientProfileId),
  ];
  final rels = [
    _rel('r-mae', 'p-self', 'p-mae', createdBy: _staffId),
    _rel('r-tio', 'p-self', 'p-tio', createdBy: _staffId),
    _rel('r-irma', 'p-self', 'p-irma', createdBy: _patientProfileId),
    _rel('r-sens', 'p-self', 'p-irma', createdBy: _staffId, sensitive: true),
  ];

  Future<void> start({required String viewerId}) async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final raw = await utf8.decoder.bind(request).join();
      final body = raw.isEmpty ? null : jsonDecode(raw);
      final path = request.uri.path;
      requests.add((
        method: request.method,
        path: path,
        query: request.uri.queryParameters,
        body: body,
      ));
      final wantsObject =
          (request.headers.value('accept') ?? '').contains('pgrst.object');
      Object? reply;
      var status = 200;
      if (path.endsWith('/rpc/get_genogram_notes')) {
        if (rpcFails) {
          status = 404;
          reply = {'code': 'PGRST202', 'message': 'function not found'};
        } else {
          reply = notesRows;
        }
      } else if (path.endsWith('/patients')) {
        reply = [
          {
            'id': 'pat-1',
            'clinic_id': 'c1',
            'profile_id': _patientProfileId,
            'full_name': 'Marina',
            'gender': 'female',
            'birth_date': '1990-01-01',
          },
        ];
      } else if (path.endsWith('/genogram_people')) {
        final select = request.uri.queryParameters['select'] ?? '';
        if (request.method == 'POST') {
          reply = [
            _person('novo', 'Nova', 'friend', createdBy: viewerId),
          ];
          status = 201;
        } else if (request.method == 'PATCH') {
          reply = [
            _person('p-irma', 'Irmã', 'sister', createdBy: viewerId),
          ];
        } else if (select == 'id,gender,birth_year') {
          reply = [
            {'id': 'p-self', 'gender': 'female', 'birth_year': 1990},
          ];
        } else {
          reply = people;
        }
      } else if (path.endsWith('/genogram_relationships')) {
        if (request.method == 'POST' || request.method == 'PATCH') {
          reply = [_rel('novo', 'p-self', 'p-irma', createdBy: viewerId)];
          status = request.method == 'POST' ? 201 : 200;
        } else {
          reply = rels;
        }
      } else {
        reply = [];
      }
      final idFilter = request.uri.queryParameters['id'];
      if (request.method == 'GET' && idFilter != null && reply is List) {
        reply = reply.where((r) => 'eq.${(r as Map)['id']}' == idFilter).toList();
      }
      if (wantsObject && reply is List) reply = reply.isEmpty ? null : reply.first;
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

  Iterable<({String method, String path, Map<String, String> query, dynamic body})>
      forTable(String table) =>
          requests.where((r) => r.path.endsWith('/$table'));
}

void main() {
  // Fonte real do app: a árvore de vínculos tem rótulos de 12 px e a fonte de
  // teste (largura fixa) os alarga.
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      await ui.loadFontFromList(File('assets/fonts/$f').readAsBytesSync(),
          fontFamily: 'Poppins');
    }
  });

  late _Api api;
  late _FakeRepo repo;

  // Servidor HTTP local de verdade: libera a rede do binding de testes (só 127.0.0.1).
  setUp(() => HttpOverrides.global = null);

  Future<void> setUpApi({
    required List<Map<String, dynamic>> notes,
    bool rpcFails = false,
    String viewerId = _staffId,
  }) async {
    api = _Api(notesRows: notes, rpcFails: rpcFails);
    await api.start(viewerId: viewerId);
    addTearDown(api.stop);
  }

  group('repositório: notes só pela função', () {
    test('nenhum select de pessoas/relações pede notes ou *; notes vêm da função e são mescladas', () async {
      await setUpApi(notes: [
        {'kind': 'person', 'id': 'p-mae', 'notes': 'obs da equipe'},
        {'kind': 'relationship', 'id': 'r-mae', 'notes': 'obs da relação'},
      ]);
      final data = await GenogramRepository(client: api.client)
          .loadForPatient('pat-1');

      for (final table in ['genogram_people', 'genogram_relationships']) {
        for (final r in api.forTable(table)) {
          final select = r.query['select'] ?? '';
          expect(select, isNot(contains('notes')), reason: '$table: $select');
          expect(select.split(',').map((c) => c.trim()), isNot(contains('*')));
        }
      }
      final rpc = api.requests.singleWhere((r) => r.path.endsWith('/rpc/get_genogram_notes'));
      expect(rpc.body, {'p_patient_id': 'pat-1'});
      expect(data.people.firstWhere((p) => p.id == 'p-mae').notes, 'obs da equipe');
      expect(data.people.firstWhere((p) => p.id == 'p-irma').notes, isNull);
      expect(data.relationships.firstWhere((r) => r.id == 'r-mae').notes, 'obs da relação');
    });

    test('função ausente (M1 não aplicada): notas vazias e o genograma carrega', () async {
      await setUpApi(notes: const [], rpcFails: true);
      final data = await GenogramRepository(client: api.client)
          .loadForPatient('pat-1');
      expect(data.people, hasLength(4));
      expect(data.relationships, hasLength(4));
      expect(data.people.every((p) => p.notes == null), isTrue);
    });

    test('psicóloga (não é a paciente) continua vendo pessoas e relações sensíveis', () async {
      await setUpApi(notes: const []);
      final data = await GenogramRepository(client: api.client)
          .loadForPatient('pat-1');
      expect(data.people.map((p) => p.id), contains('p-tio'));
      expect(data.relationships.map((r) => r.id), containsAll(['r-tio', 'r-sens']));
    });

    test('detalhe por id pede as notas da função e não a coluna', () async {
      await setUpApi(notes: [
        {'kind': 'person', 'id': 'p-irma', 'notes': 'minha nota'},
      ]);
      final person = await GenogramRepository(client: api.client)
          .getPersonById('p-irma');
      expect(person?.notes, 'minha nota');
      final select = api.forTable('genogram_people').first.query['select']!;
      expect(select, isNot(contains('notes')));
    });

    test('criar e atualizar não dependem de notes no retorno', () async {
      await setUpApi(notes: const [], viewerId: _staffId);
      final repo = GenogramRepository(client: api.client);
      final created = await repo.createPerson(
        clinicId: 'c1',
        patientId: 'pat-1',
        createdBy: _staffId,
        input: const GenogramPersonInput(
          fullName: 'Nova',
          relationshipToPatient: 'friend',
          notes: '  anotação clínica ',
        ),
      );
      expect(created.notes, 'anotação clínica');
      final post = api.forTable('genogram_people').firstWhere((r) => r.method == 'POST');
      expect(post.body['notes'], 'anotação clínica');
      expect(post.query['select'], isNot(contains('notes')));

      final updated = await repo.updatePerson(
        id: 'p-irma',
        input: const GenogramPersonInput(
          fullName: 'Irmã',
          relationshipToPatient: 'sister',
          notes: 'nova nota',
        ),
      );
      expect(updated.notes, 'nova nota');
      final patch = api.forTable('genogram_people').firstWhere((r) => r.method == 'PATCH');
      expect(patch.body['notes'], 'nova nota');
      expect(patch.query['select'], isNot(contains('notes')));

      final rel = await repo.createRelationship(
        clinicId: 'c1',
        patientId: 'pat-1',
        createdBy: _staffId,
        input: GenogramRelationshipInput(
          personAId: 'p-self',
          personBId: 'p-irma',
          relationshipType: GenogramRelationshipType.close,
          notes: 'nota da relação',
        ),
      );
      expect(rel.notes, 'nota da relação');
      final relUp = await repo.updateRelationship(
        id: 'r-irma',
        input: GenogramRelationshipInput(
          personAId: 'p-self',
          personBId: 'p-irma',
          relationshipType: GenogramRelationshipType.close,
          notes: 'outra',
        ),
      );
      expect(relUp.notes, 'outra');
      for (final r in api.forTable('genogram_relationships')) {
        expect(r.query['select'] ?? '', isNot(contains('notes')));
      }
    });

    test('Minha Família (life_story) lista colunas, sem * e sem notes', () async {
      await setUpApi(notes: const []);
      await LifeStoryRepository(client: api.client).loadFamily('pat-1');
      final select = api.forTable('genogram_people').single.query['select']!;
      expect(select, isNot(contains('notes')));
      expect(select.split(',').map((c) => c.trim()), isNot(contains('*')));
    });

    test('PATCH não leva a chave notes se as observações não foram alteradas', () async {
      await setUpApi(notes: const []);
      final repo = GenogramRepository(client: api.client);
      final person = GenogramPerson.fromJson(
          _person('p-irma', 'Irmã', 'sister', createdBy: _staffId));
      await repo.updatePerson(
        id: 'p-irma',
        input: GenogramPersonInput.fromPerson(person),
      );
      await repo.updateRelationship(
        id: 'r-irma',
        input: GenogramRelationshipInput.fromRelationship(
          GenogramRelationship.fromJson(_rel('r-irma', 'p-self', 'p-irma')),
        ),
      );
      final patches = [
        ...api.forTable('genogram_people'),
        ...api.forTable('genogram_relationships'),
      ].where((r) => r.method == 'PATCH');
      expect(patches, hasLength(2));
      for (final r in patches) {
        expect((r.body as Map).containsKey('notes'), isFalse);
      }
    });

    test('falha fechada: sem flag o objeto vem como não carregado; retorno do save só vale se gravou notes', () async {
      expect(GenogramPerson.fromJson(_person('x', 'X', 'mother')).notesLoaded, isFalse);
      expect(GenogramRelationship.fromJson(_rel('r', 'a', 'b')).notesLoaded, isFalse);
      await setUpApi(notes: const []);
      final repo = GenogramRepository(client: api.client);
      final person = GenogramPerson.fromJson(_person('p-irma', 'Irmã', 'sister'));
      final semNotas = await repo.updatePerson(
          id: 'p-irma', input: GenogramPersonInput.fromPerson(person));
      expect(semNotas.notesLoaded, isFalse);
      final comNotas = await repo.updatePerson(
        id: 'p-irma',
        input: const GenogramPersonInput(
          fullName: 'Irmã',
          relationshipToPatient: 'sister',
          notes: 'gravada',
        ),
      );
      expect(comNotas.notesLoaded, isTrue);
      final relSem = await repo.updateRelationship(
        id: 'r-irma',
        input: GenogramRelationshipInput.fromRelationship(
            GenogramRelationship.fromJson(_rel('r-irma', 'p-self', 'p-irma'))),
      );
      expect(relSem.notesLoaded, isFalse);
    });

    test('RPC falhando: notesLoaded=false em pessoas e relações (nada é enviado depois)', () async {
      await setUpApi(notes: const [], rpcFails: true);
      final data = await GenogramRepository(client: api.client)
          .loadForPatient('pat-1');
      expect(data.people.every((p) => !p.notesLoaded), isTrue);
      expect(data.relationships.every((r) => !r.notesLoaded), isTrue);
    });

    test('linhas locked da função viram notesLocked (sem texto)', () async {
      await setUpApi(notes: [
        {'kind': 'person', 'id': 'p-irma', 'notes': null, 'locked': true},
      ]);
      final data = await GenogramRepository(client: api.client)
          .loadForPatient('pat-1');
      final irma = data.people.firstWhere((p) => p.id == 'p-irma');
      expect(irma.notesLocked, isTrue);
      expect(irma.notes, isNull);
      expect(irma.notesLoaded, isTrue);
      expect(data.people.firstWhere((p) => p.id == 'p-mae').notesLocked, isFalse);
    });
  });

  group('repositório: sensível e a paciente', () {
    test('paciente logada: pessoa sensível some e a relação que a toca também', () async {
      await setUpApi(notes: const [], viewerId: _patientProfileId);
      // Sessão simulada da paciente: o repositório compara com patients.profile_id.
      await api.client.auth.recoverSession(jsonEncode({
        'access_token': _fakeJwt(_patientProfileId),
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
        'refresh_token': 'r',
        'user': {
          'id': _patientProfileId,
          'aud': 'authenticated',
          'app_metadata': <String, dynamic>{},
          'user_metadata': <String, dynamic>{},
          'created_at': _t.toIso8601String(),
        },
      }));
      final data = await GenogramRepository(client: api.client)
          .loadForPatient('pat-1');
      expect(data.people.map((p) => p.id), ['p-self', 'p-mae', 'p-irma']);
      expect(data.relationships.map((r) => r.id), ['r-mae', 'r-irma']);
    });

    test('patientMayEdit: própria linha, pessoa Paciente/self; linha da equipe não', () {
      bool may(String? by, [String? rel]) => GenogramRepository.patientMayEdit(
            createdBy: by,
            currentUserId: _patientProfileId,
            relationshipToPatient: rel,
          );
      expect(may(_patientProfileId), isTrue);
      expect(may(_staffId), isFalse);
      expect(may(null), isFalse);
      expect(may(null, 'Paciente'), isTrue);
      expect(may(_staffId, 'self'), isTrue);
      expect(may(_staffId, 'mother'), isFalse);
    });
  });

  group('formulários', () {
    GenogramPerson person(
      String createdBy, {
      String rel = 'mother',
      String? notes,
      bool loaded = true,
      bool locked = false,
    }) =>
        GenogramPerson.fromJson({
          ..._person('p1', 'Pessoa', rel, createdBy: createdBy),
          'notes': notes,
          'notes_loaded': loaded,
          'notes_locked': locked,
        });

    GenogramRelationship relationship(
      String createdBy, {
      String? notes,
      bool loaded = true,
      bool locked = false,
    }) =>
        GenogramRelationship.fromJson({
          ..._rel('r1', 'a', 'b', createdBy: createdBy),
          'notes': notes,
          'notes_loaded': loaded,
          'notes_locked': locked,
        });

    GenogramData data() => GenogramData(
          people: [
            GenogramPerson.fromJson(_person('a', 'Ana', 'sister')),
            GenogramPerson.fromJson(_person('b', 'Beto', 'brother')),
          ],
          relationships: const [],
        );

    List<Override> overrides(String uid, {GenogramPerson? p, GenogramRelationship? r}) => [
          genogramRepositoryProvider.overrideWithValue(repo = _FakeRepo(uid)),
          if (p != null) genogramPersonDetailProvider.overrideWith((ref, id) async => p),
          if (r != null) genogramRelationshipDetailProvider.overrideWith((ref, id) async => r),
          myGenogramProvider.overrideWith(() => _Mine(data())),
          staffGenogramProvider.overrideWith((ref, ctx) async => data()),
        ];

    Future<void> pumpForm(
      WidgetTester tester,
      Widget screen, {
      required String uid,
      required ProfileRole role,
      GenogramPerson? p,
      GenogramRelationship? r,
    }) async {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(body: Text('ANTERIOR')),
          routes: [GoRoute(path: 'tela', builder: (_, __) => screen)],
        ),
      ]);
      await tester.pumpWidget(psiApp(
        router,
        profile: UserProfile(
          id: uid,
          clinicId: 'c1',
          role: role,
          fullName: 'Fictícia',
          email: 'f@example.test',
          isActive: true,
        ),
        overrides: overrides(uid, p: p, r: r),
      ));
      unawaited(router.push('/tela'));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    // Desmonta a árvore e deixa os timers do casco do app vencerem.
    Future<void> drain(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    }

    Finder saveButton() => find.byType(FilledButton).last;
    final switchText = find.text('Conteúdo sensível');
    final notice = find.byKey(const Key('genogram_team_row_notice'));

    testWidgets('pessoa: paciente não vê o switch; psicóloga vê', (tester) async {
      await pumpForm(tester, const GenogramPersonFormPage(role: ProfileRole.patient),
          uid: _patientProfileId, role: ProfileRole.patient);
      expect(switchText, findsNothing);
      expect(find.text('Observações'), findsOneWidget);
      // Visibilidade clara: a paciente não ganha o selo "Só você vê".
      expect(find.text('Só você vê'), findsNothing);
      await drain(tester);
    });

    testWidgets('pessoa: psicóloga vê o switch', (tester) async {
      await pumpForm(tester, const GenogramPersonFormPage(role: ProfileRole.psychologist),
          uid: _staffId, role: ProfileRole.psychologist);
      await tester.scrollUntilVisible(switchText, 300,
          scrollable: find.byType(Scrollable).first);
      expect(switchText, findsOneWidget);
      // Visibilidade clara: as observações da equipe levam o selo.
      expect(find.text('Só você vê'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('pessoa da equipe: paciente vê o aviso e não salva', (tester) async {
      await pumpForm(
        tester,
        const GenogramPersonFormPage(role: ProfileRole.patient, personId: 'p1'),
        uid: _patientProfileId,
        role: ProfileRole.patient,
        p: person(_staffId),
      );
      expect(notice, findsOneWidget);
      expect(tester.widget<FilledButton>(saveButton()).onPressed, isNull);
      await drain(tester);
    });

    testWidgets('pessoa criada pela paciente e a própria pessoa: editáveis', (tester) async {
      await pumpForm(
        tester,
        const GenogramPersonFormPage(role: ProfileRole.patient, personId: 'p1'),
        uid: _patientProfileId,
        role: ProfileRole.patient,
        p: person(_patientProfileId),
      );
      expect(notice, findsNothing);
      expect(tester.widget<FilledButton>(saveButton()).onPressed, isNotNull);
      await drain(tester);
    });

    testWidgets('a pessoa Paciente criada pela equipe segue editável pela paciente', (tester) async {
      await pumpForm(
        tester,
        const GenogramPersonFormPage(role: ProfileRole.patient, personId: 'p1'),
        uid: _patientProfileId,
        role: ProfileRole.patient,
        p: person(_staffId, rel: 'Paciente'),
      );
      expect(notice, findsNothing);
      await drain(tester);
    });

    testWidgets('psicóloga edita pessoa de qualquer autor', (tester) async {
      await pumpForm(
        tester,
        const GenogramPersonFormPage(
            role: ProfileRole.psychologist, personId: 'p1', patientId: 'pat-1'),
        uid: _staffId,
        role: ProfileRole.psychologist,
        p: person(_patientProfileId),
      );
      expect(notice, findsNothing);
      await drain(tester);
    });

    testWidgets('relação: paciente sem switch; linha da equipe travada', (tester) async {
      await pumpForm(
        tester,
        const GenogramRelationshipFormPage(
            role: ProfileRole.patient, relationshipId: 'r1'),
        uid: _patientProfileId,
        role: ProfileRole.patient,
        r: relationship(_staffId),
      );
      expect(switchText, findsNothing);
      expect(notice, findsOneWidget);
      expect(tester.widget<FilledButton>(saveButton()).onPressed, isNull);
      await drain(tester);
    });

    testWidgets('relação criada pela paciente: editável', (tester) async {
      await pumpForm(
        tester,
        const GenogramRelationshipFormPage(
            role: ProfileRole.patient, relationshipId: 'r1'),
        uid: _patientProfileId,
        role: ProfileRole.patient,
        r: relationship(_patientProfileId),
      );
      expect(notice, findsNothing);
      expect(tester.widget<FilledButton>(saveButton()).onPressed, isNotNull);
      await drain(tester);
    });


    Finder notesField() => find.widgetWithText(TextFormField, 'Observações');
    final notesNotice = find.byKey(const Key('genogram_notes_notice'));

    Future<void> tapSave(WidgetTester tester) async {
      await tester.ensureVisible(saveButton());
      await tester.tap(saveButton());
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('paciente na pessoa da equipe: campo Observações escondido', (tester) async {
      await pumpForm(
        tester,
        const GenogramPersonFormPage(role: ProfileRole.patient, personId: 'p1'),
        uid: _patientProfileId,
        role: ProfileRole.patient,
        p: person(_staffId),
      );
      expect(notesField(), findsNothing);
      await drain(tester);
    });

    testWidgets('paciente na pessoa Paciente com observação da equipe: campo desabilitado e salvar não envia notes', (tester) async {
      await pumpForm(
        tester,
        const GenogramPersonFormPage(role: ProfileRole.patient, personId: 'p1'),
        uid: _patientProfileId,
        role: ProfileRole.patient,
        p: person(_staffId, rel: 'Paciente', locked: true),
      );
      expect(notesNotice, findsOneWidget);
      expect(tester.widget<TextFormField>(notesField()).enabled, isFalse);
      await tapSave(tester);
      expect(repo.personUpdates, hasLength(1));
      expect(repo.personUpdates.single.writeNotes, isFalse);
      expect(repo.personUpdates.single.toUpdateJson().containsKey('notes'), isFalse);
      await drain(tester);
    });

    testWidgets('RPC falhou (notesLoaded=false): campo desabilitado com aviso e salvar não envia notes', (tester) async {
      await pumpForm(
        tester,
        const GenogramPersonFormPage(
            role: ProfileRole.psychologist, personId: 'p1', patientId: 'pat-1'),
        uid: _staffId,
        role: ProfileRole.psychologist,
        p: person(_patientProfileId, loaded: false),
      );
      expect(notesNotice, findsOneWidget);
      expect(tester.widget<TextFormField>(notesField()).enabled, isFalse);
      await tapSave(tester);
      expect(repo.personUpdates.single.writeNotes, isFalse);
      expect(repo.personUpdates.single.toUpdateJson().containsKey('notes'), isFalse);
      await drain(tester);
    });

    testWidgets('psicóloga sem mexer no texto: notes não vai; alterando: vai', (tester) async {
      await pumpForm(
        tester,
        const GenogramPersonFormPage(
            role: ProfileRole.psychologist, personId: 'p1', patientId: 'pat-1'),
        uid: _staffId,
        role: ProfileRole.psychologist,
        p: person(_patientProfileId, notes: 'obs clínica'),
      );
      expect(notesNotice, findsNothing);
      expect(tester.widget<TextFormField>(notesField()).enabled, isTrue);
      await tapSave(tester);
      expect(repo.personUpdates.single.writeNotes, isFalse);
      await drain(tester);
    });

    testWidgets('psicóloga altera o texto: notes vai no PATCH', (tester) async {
      await pumpForm(
        tester,
        const GenogramPersonFormPage(
            role: ProfileRole.psychologist, personId: 'p1', patientId: 'pat-1'),
        uid: _staffId,
        role: ProfileRole.psychologist,
        p: person(_patientProfileId, notes: 'obs clínica'),
      );
      await tester.enterText(notesField(), 'obs clínica revisada');
      await tapSave(tester);
      expect(repo.personUpdates.single.writeNotes, isTrue);
      expect(repo.personUpdates.single.toUpdateJson()['notes'], 'obs clínica revisada');
      await drain(tester);
    });

    testWidgets('paciente na própria pessoa Paciente (da equipe): sem seletor de parentesco e o vínculo segue igual no save', (tester) async {
      await pumpForm(
        tester,
        const GenogramPersonFormPage(role: ProfileRole.patient, personId: 'p1'),
        uid: _patientProfileId,
        role: ProfileRole.patient,
        p: person(_staffId, rel: 'Paciente', locked: true),
      );
      expect(find.byKey(const Key('genogram_self_relationship_notice')), findsOneWidget);
      expect(find.byType(RelationTreePicker), findsNothing);
      await tapSave(tester);
      expect(repo.personUpdates.single.relationshipToPatient, 'Paciente');
      await drain(tester);
    });

    testWidgets('pessoa comum mantém o seletor de parentesco', (tester) async {
      await pumpForm(
        tester,
        const GenogramPersonFormPage(role: ProfileRole.patient, personId: 'p1'),
        uid: _patientProfileId,
        role: ProfileRole.patient,
        p: person(_patientProfileId),
      );
      expect(find.byType(RelationTreePicker), findsOneWidget);
      await drain(tester);
    });

    testWidgets('relação: paciente na linha da equipe sem campo; RPC falha = desabilitado e sem notes', (tester) async {
      await pumpForm(
        tester,
        const GenogramRelationshipFormPage(
            role: ProfileRole.patient, relationshipId: 'r1'),
        uid: _patientProfileId,
        role: ProfileRole.patient,
        r: relationship(_staffId),
      );
      expect(notesField(), findsNothing);
      await drain(tester);

      await pumpForm(
        tester,
        const GenogramRelationshipFormPage(
            role: ProfileRole.psychologist, relationshipId: 'r1', patientId: 'pat-1'),
        uid: _staffId,
        role: ProfileRole.psychologist,
        r: relationship(_patientProfileId, loaded: false),
      );
      expect(notesNotice, findsOneWidget);
      expect(tester.widget<TextFormField>(notesField()).enabled, isFalse);
      await tapSave(tester);
      expect(repo.relationshipUpdates.single.writeNotes, isFalse);
      expect(repo.relationshipUpdates.single.toUpdateJson().containsKey('notes'), isFalse);
      await drain(tester);
    });

    testWidgets('relação: psicóloga vê o switch', (tester) async {
      await pumpForm(
        tester,
        const GenogramRelationshipFormPage(
            role: ProfileRole.psychologist, patientId: 'pat-1'),
        uid: _staffId,
        role: ProfileRole.psychologist,
      );
      await tester.scrollUntilVisible(switchText, 300,
          scrollable: find.byType(Scrollable).first);
      expect(switchText, findsOneWidget);
      await drain(tester);
    });
  });

  group('Minha Família: excluir pessoa', () {
    GenogramPersonEntry entry(String createdBy, {String rel = 'mother'}) =>
        GenogramPersonEntry.fromJson({
          'id': 'p1',
          'patient_id': 'pat-1',
          'full_name': 'Pessoa',
          'relationship_to_patient': rel,
          'created_by': createdBy,
        });

    Future<void> openEditor(
      WidgetTester tester, {
      required ProfileRole role,
      required String uid,
      required GenogramPersonEntry person,
    }) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [genogramRepositoryProvider.overrideWithValue(_FakeRepo(uid))],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showGenogramPersonEditor(
                  context: context,
                  ctx: InitialAssessmentContext(role: role, patientId: 'pat-1'),
                  person: person,
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    // O editor antigo avisa "ListTile background color" (não é desta mudança):
    // ignora só esse aviso durante o teste e restaura o tratador no fim.
    void editorTest(String name, Future<void> Function(WidgetTester) body) {
      testWidgets(name, (tester) async {
        final original = FlutterError.onError;
        FlutterError.onError = (details) {
          if (!details.toString().contains('ListTile background color')) {
            original?.call(details);
          }
        };
        try {
          await body(tester);
        } finally {
          FlutterError.onError = original;
        }
      });
    }

    editorTest('paciente não vê Excluir em pessoa da equipe', (tester) async {
      await openEditor(tester,
          role: ProfileRole.patient, uid: _patientProfileId, person: entry(_staffId));
      expect(find.text('Excluir'), findsNothing);
    });

    editorTest('paciente vê Excluir na pessoa que ela criou', (tester) async {
      await openEditor(tester,
          role: ProfileRole.patient,
          uid: _patientProfileId,
          person: entry(_patientProfileId));
      expect(find.text('Excluir'), findsOneWidget);
    });

    editorTest('ninguém vê Excluir na pessoa do próprio paciente (Paciente/self, qualquer autor)', (tester) async {
      for (final rel in ['Paciente', 'self']) {
        for (final by in [_patientProfileId, _staffId]) {
          await openEditor(tester,
              role: ProfileRole.patient, uid: _patientProfileId, person: entry(by, rel: rel));
          expect(find.text('Excluir'), findsNothing, reason: '$rel/$by paciente');
          await openEditor(tester,
              role: ProfileRole.psychologist, uid: _staffId, person: entry(by, rel: rel));
          expect(find.text('Excluir'), findsNothing, reason: '$rel/$by psicóloga');
        }
      }
    });

    editorTest('psicóloga vê Excluir em pessoa da paciente', (tester) async {
      await openEditor(tester,
          role: ProfileRole.psychologist,
          uid: _staffId,
          person: entry(_patientProfileId));
      expect(find.text('Excluir'), findsOneWidget);
    });
  });
}

class _FakeRepo extends GenogramRepository {
  _FakeRepo(this.uid)
      : super(
          client: SupabaseClient(
            'https://example.test',
            'anon',
            authOptions: const AuthClientOptions(autoRefreshToken: false),
          ),
        );

  final String uid;
  final personUpdates = <GenogramPersonInput>[];
  final relationshipUpdates = <GenogramRelationshipInput>[];

  @override
  String? get currentUserId => uid;

  @override
  Future<GenogramPerson> updatePerson({
    required String id,
    required GenogramPersonInput input,
  }) async {
    personUpdates.add(input);
    return GenogramPerson.fromJson(_person(id, 'Pessoa', 'mother'));
  }

  @override
  Future<GenogramRelationship> updateRelationship({
    required String id,
    required GenogramRelationshipInput input,
  }) async {
    relationshipUpdates.add(input);
    return GenogramRelationship.fromJson(_rel(id, 'a', 'b'));
  }
}

class _Mine extends MyGenogramNotifier {
  _Mine(this.data);

  final GenogramData data;

  @override
  Future<GenogramData> build() async => data;
}

String _fakeJwt(String sub) {
  String b64(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${b64({'alg': 'HS256', 'typ': 'JWT'})}.${b64({
        'sub': sub,
        'role': 'authenticated',
        'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
      })}.assinatura';
}
