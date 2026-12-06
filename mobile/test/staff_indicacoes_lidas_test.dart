// P3 (Biblioteca): leitura das obras já indicadas ao paciente pelo staff.
// Repositório contra servidor HTTP local (só 127.0.0.1) e provider com fake.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:terapia_esquema/features/patient_library/data/staff_library_repository.dart';
import 'package:terapia_esquema/features/patient_library/providers/staff_library_providers.dart';

class _Fake extends StaffLibraryRepository {
  _Fake(this.ids) : super(client: SupabaseClient('https://example.test', 'anon', authOptions: const AuthClientOptions(autoRefreshToken: false)));

  Set<String> ids;
  var reads = 0;
  var indicated = <String>[];

  @override
  Future<Set<String>> listIndicatedWorkIds(String patientId) async {
    reads++;
    return ids;
  }

  @override
  Future<void> indicateWork({
    required String patientId,
    required String workId,
    String? objective,
    String? scope,
  }) async {
    indicated.add(workId);
    ids = {...ids, workId};
  }
}

void main() {
  setUp(() => HttpOverrides.global = null);

  test('repositório lê só work_id do paciente em library_indications', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final seen = <Uri>[];
    server.listen((request) async {
      seen.add(request.uri);
      await request.drain<void>();
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode([
        {'work_id': 'w1'},
        {'work_id': 'w2'},
        {'work_id': 'w1'},
      ]));
      await request.response.close();
    });
    final client = SupabaseClient('http://127.0.0.1:${server.port}', 'local',
        authOptions: const AuthClientOptions(autoRefreshToken: false));
    addTearDown(() async {
      await client.dispose();
      await server.close(force: true);
    });
    final ids = await StaffLibraryRepository(client: client).listIndicatedWorkIds('pat-1');
    expect(ids, {'w1', 'w2'});
    expect(seen, hasLength(1));
    expect(seen.single.path, endsWith('/rest/v1/library_indications'));
    expect(seen.single.queryParameters['select'], 'work_id');
    expect(seen.single.queryParameters['patient_id'], 'eq.pat-1');
  });

  test('paciente sem indicações devolve conjunto vazio', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      await request.drain<void>();
      request.response.headers.contentType = ContentType.json;
      request.response.write('[]');
      await request.response.close();
    });
    final client = SupabaseClient('http://127.0.0.1:${server.port}', 'local',
        authOptions: const AuthClientOptions(autoRefreshToken: false));
    addTearDown(() async {
      await client.dispose();
      await server.close(force: true);
    });
    expect(await StaffLibraryRepository(client: client).listIndicatedWorkIds('p'), isEmpty);
  });

  test('provider por paciente e invalidado depois de indicar', () async {
    final fake = _Fake({'w1'});
    final container = ProviderContainer(overrides: [
      staffLibraryRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    expect(await container.read(patientIndicatedWorkIdsProvider('pat-1').future), {'w1'});
    expect(await container.read(patientIndicatedWorkIdsProvider('pat-2').future), {'w1'});
    expect(fake.reads, 2);

    await container.read(indicateWorkProvider.notifier).submit(patientId: 'pat-1', workId: 'w9');
    expect(await container.read(patientIndicatedWorkIdsProvider('pat-1').future), {'w1', 'w9'});
    expect(fake.reads, 3, reason: 'só o paciente indicado é relido');
  });

  test('falha ao indicar não invalida a lista', () async {
    final fake = _Failing(_Fake({'w1'}));
    final container = ProviderContainer(overrides: [
      staffLibraryRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);
    await container.read(patientIndicatedWorkIdsProvider('pat-1').future);
    await expectLater(
      container.read(indicateWorkProvider.notifier).submit(patientId: 'pat-1', workId: 'w9'),
      throwsA(anything),
    );
    await container.read(patientIndicatedWorkIdsProvider('pat-1').future);
    expect(fake.reads, 1);
  });
}

class _Failing extends _Fake {
  _Failing(_Fake base) : super(base.ids);

  @override
  Future<void> indicateWork({
    required String patientId,
    required String workId,
    String? objective,
    String? scope,
  }) async =>
      throw StateError('falha');

  @override
  Future<Set<String>> listIndicatedWorkIds(String patientId) async {
    reads++;
    return ids;
  }
}
