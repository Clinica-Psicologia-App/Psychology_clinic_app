// Notificação só aparece para quem está logado no aparelho.
// Só dados fictícios; o canal nativo de notificações é falso.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:terapia_esquema/core/notifications/notification_service.dart';
import 'package:terapia_esquema/core/notifications/push_recipient_marker.dart';
import 'package:terapia_esquema/core/notifications/push_token_repository.dart';
import 'package:terapia_esquema/core/session/session_scope.dart';
import 'package:terapia_esquema/features/auth/data/auth_repository.dart';
import 'package:terapia_esquema/features/auth/data/login_prefs_store.dart';
import 'package:terapia_esquema/features/profile/data/profile_repository.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/providers/profile_providers.dart';

const _a = 'conta-a-ficticia';
const _b = 'conta-b-ficticia';
const _title = 'Título fictício';
const _body = 'Corpo fictício com detalhe';

const _channel = MethodChannel('dexterous.com/flutter/local_notifications');
const _marker = PushRecipientMarker();

RemoteMessage _dataOnly(String? recipient) => RemoteMessage(data: {
      'title': _title,
      'body': _body,
      'type': 'check_in_submitted',
      if (recipient != null) 'recipient_profile_id': recipient,
    });

/// Como o servidor anterior (e o iOS) manda: com bloco `notification`.
const _withBlock = RemoteMessage(
  notification: RemoteNotification(title: _title, body: _body),
);

Session _session(String id) => Session(
      accessToken: 'token-ficticio',
      tokenType: 'bearer',
      user: User(
        id: id,
        appMetadata: const {},
        userMetadata: const {},
        aud: 'authenticated',
        createdAt: '2026-01-01T00:00:00Z',
      ),
    );

class _Auth extends Fake implements AuthRepository {
  _Auth([String? logged]) {
    _history.add(AuthState(
      AuthChangeEvent.initialSession,
      logged == null ? null : _session(logged),
    ));
  }

  final _events = StreamController<AuthState>.broadcast(sync: true);
  final _history = <AuthState>[];

  void emit(AuthChangeEvent event, String? id) {
    _history.add(AuthState(event, id == null ? null : _session(id)));
    _events.add(_history.last);
  }

  @override
  Stream<AuthState> get authStateChanges => Stream.multi((out) {
        _history.forEach(out.add);
        final sub = _events.stream.listen(out.add);
        out.onCancel = sub.cancel;
      });

  @override
  Session? get currentSession => _history.last.session;

  @override
  bool get hasSession => currentSession != null;

  @override
  Future<Session?> refreshSession() async => currentSession;
}

class _Profiles extends Fake implements ProfileRepository {
  @override
  Future<UserProfile> fetchCurrentProfile() async => const UserProfile(
        id: _a,
        clinicId: 'clinica-ficticia',
        role: ProfileRole.patient,
        fullName: 'Pessoa Fictícia',
        email: 'ficticio@ficticio.test',
        isActive: true,
      );
}

/// Armazenamento do marcador com falhas à escolha.
base class _Disk extends InMemorySharedPreferencesAsync {
  _Disk() : super.empty();

  bool failRemove = false;
  bool failWrite = false;

  /// Só a gravação de um id falha; a do vazio passa.
  bool failIdWrite = false;

  /// A próxima operação desse tipo para no meio, até ser liberada.
  _Gate? gate;

  Future<void> _pass(String operation) async {
    final held = gate;
    if (held == null || held.operation != operation) return;
    gate = null;
    held.entered.complete();
    await held.release.future;
  }

  @override
  Future<String?> getString(
    String key,
    SharedPreferencesOptions options,
  ) async {
    final value = await super.getString(key, options);
    await _pass('ler');
    return value;
  }

  @override
  Future<bool> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    await _pass('escrever');
    if (failRemove) throw StateError('disco (ficticio)');
    return super.clear(parameters, options);
  }

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async {
    await _pass('escrever');
    if (failWrite || (failIdWrite && value.isNotEmpty)) {
      throw StateError('disco (ficticio)');
    }
    return super.setString(key, value, options);
  }
}

class _Gate {
  _Gate(this.operation);

  final String operation;
  final entered = Completer<void>();
  final release = Completer<void>();
}

/// O outro armazenamento, registrando o que acontece com a sentinela.
class _Flags extends InMemorySharedPreferencesStore {
  _Flags() : super.empty();

  static const _switching = 'flutter.${PushRecipientMarker.switchingKey}';

  bool failSet = false;
  bool failRemove = false;
  final operations = <String>[];

  @override
  Future<bool> setValue(String valueType, String key, Object value) {
    if (key == _switching) {
      operations.add('gravar');
      if (failSet) throw StateError('disco (ficticio)');
    }
    return super.setValue(valueType, key, value);
  }

  @override
  Future<bool> remove(String key) {
    if (key == _switching) {
      operations.add('tirar');
      if (failRemove) throw StateError('disco (ficticio)');
    }
    return super.remove(key);
  }
}

_Flags _useFlags() {
  final flags = _Flags();
  SharedPreferences.resetStatic();
  SharedPreferencesStorePlatform.instance = flags;
  return flags;
}

Future<bool> _sentinelStored() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  return prefs.containsKey(PushRecipientMarker.switchingKey);
}

/// O que está gravado, sem passar pelas defesas da leitura.
Future<String?> _stored() =>
    SharedPreferencesAsync().getString(PushRecipientMarker.key);

/// O outro armazenamento, também sem disco.
class _NoStore extends Fake implements SharedPreferencesStorePlatform {
  @override
  bool get isMock => true;
}

class _LoginPrefs extends Fake implements LoginPrefsStore {
  @override
  Future<void> clear() async {}
}

Future<void> _openRoot(WidgetTester tester, _Auth auth) async {
  await tester.pumpWidget(SessionScope(
    auth: auth,
    loginPrefs: _LoginPrefs(),
    forgetDeviceToken: () async {},
    overrides: [profileRepositoryProvider.overrideWithValue(_Profiles())],
    child: const SizedBox(),
  ));
  await tester.pump();
}

void main() {
  final calls = <MethodCall>[];
  List<MethodCall> shown() => calls.where((c) => c.method == 'show').toList();
  int cancels() => calls.where((c) => c.method == 'cancelAll').length;

  /// Como o `cancelAll` e o `initialize` nativos respondem.
  Future<Object?> Function() onCancelAll = () async => null;
  Future<Object?> Function() onInitialize = () async => true;
  late _Disk disk;

  setUp(() {
    calls.clear();
    onCancelAll = () async => null;
    onInitialize = () async => true;
    SharedPreferences.setMockInitialValues({});
    PushRecipientMarker.forgetMemory();
    SharedPreferencesAsyncPlatform.instance = disk = _Disk();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      if (call.method == 'cancelAll') return onCancelAll();
      return call.method == 'initialize' ? onInitialize() : null;
    });
  });

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('decisão: só o destinatário que está logado', () {
    const data = {'recipient_profile_id': _a};
    expect(isPushForLoggedUser(data, _a), isTrue);
    expect(isPushForLoggedUser(data, _b), isFalse);
    expect(isPushForLoggedUser(data, null), isFalse);
    expect(isPushForLoggedUser(const {}, _a), isFalse);
    expect(isPushForLoggedUser(const {}, null), isFalse);
    expect(isPushForLoggedUser(const {'recipient_profile_id': ''}, ''), isFalse);
  });

  final handlers = {
    'segundo plano': NotificationService.onBackgroundMessage,
    'primeiro plano': NotificationService.onForegroundMessage,
  };

  for (final MapEntry(key: where, value: handle) in handlers.entries) {
    group(where, () {
      test('destinatário logado: mostra o texto, secreto na tela bloqueada',
          () async {
        await _marker.set(_a);
        await handle(_dataOnly(_a));

        final args = shown().single.arguments as Map;
        expect(args['title'], _title);
        expect(args['body'], _body);
        final android = args['platformSpecifics'] as Map;
        expect(android['visibility'], NotificationVisibility.secret.index);
        expect(android['channelId'], 'esquemacore_default');
        expect((android['styleInformation'] as Map)['bigText'], _body);
        // Tocar só abre o app, como antes: nada de destino na notificação.
        expect(args['payload'], '');
      });

      test('outra conta, sem marcador, apagado ou sem destinatário: nada',
          () async {
        await handle(_dataOnly(_a));
        await _marker.set(_b);
        await handle(_dataOnly(_a));
        await handle(_dataOnly(null));
        await handle(_withBlock);
        await _marker.set(_a);
        await _marker.set(null);
        await handle(_dataOnly(_a));

        expect(shown(), isEmpty);
      });
    });
  }

  test('segundo plano prepara o plugin antes de mostrar', () async {
    await _marker.set(_a);
    await NotificationService.onBackgroundMessage(_dataOnly(_a));
    expect(calls.map((c) => c.method), ['initialize', 'show']);
  });

  test('sem armazenamento: não mostra e não lança', () async {
    SharedPreferencesAsyncPlatform.instance = null;
    await _marker.set(_a);
    await NotificationService.onForegroundMessage(_dataOnly(_a));
    expect(shown(), isEmpty);
  });

  test('fora do Android continua como antes', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await NotificationService.onBackgroundMessage(_withBlock);
    await NotificationService.onBackgroundMessage(_dataOnly(_a));
    expect(calls, isEmpty);
  });

  test('gravar e apagar valem na ordem pedida', () async {
    final writes = [_marker.set(_a), _marker.set(null)];
    expect(await _marker.read(), isNull);
    await Future.wait(writes);
  });

  group('marcador falha fechada', () {
    test('apagar falha: grava vazio e o aviso de quem saiu não aparece',
        () async {
      await _marker.set(_a);
      disk.failRemove = true;
      await _marker.set(null);
      PushRecipientMarker.forgetMemory();

      expect(await _stored(), '');
      expect(await _marker.read(), isNull);
      await NotificationService.onBackgroundMessage(_dataOnly(_a));
      expect(shown(), isEmpty);
    });

    test('apagar e gravar falham: a pendência no outro disco barra o aviso',
        () async {
      await _marker.set(_a);
      disk
        ..failRemove = true
        ..failWrite = true;
      await _marker.set(null);
      // Outro isolate ou processo: só o disco.
      PushRecipientMarker.forgetMemory();

      expect(await _stored(), _a);
      await NotificationService.onBackgroundMessage(_dataOnly(_a));
      await NotificationService.onForegroundMessage(_dataOnly(_a));
      expect(shown(), isEmpty);

      // Disco de volta: gravar quem está logado acaba com a pendência.
      disk
        ..failRemove = false
        ..failWrite = false;
      await _marker.set(_b);
      PushRecipientMarker.forgetMemory();
      expect(await _marker.read(), _b);
    });

    test('nenhum dos dois discos: a memória barra neste isolate', () async {
      await _marker.set(_a);
      disk
        ..failRemove = true
        ..failWrite = true;
      SharedPreferences.resetStatic();
      SharedPreferencesStorePlatform.instance = _NoStore();
      await _marker.set(null);
      SharedPreferences.setMockInitialValues({});

      expect(await _stored(), _a);
      expect(await _marker.read(), isNull);
    });

    test('troca direta com a gravação do novo id falhando: não fica o antigo',
        () async {
      await _marker.set(_a);
      disk.failIdWrite = true;
      await _marker.set(_b);
      PushRecipientMarker.forgetMemory();

      expect(await _marker.read(), isNull);
      expect(await _stored(), isNot(_a));
    });

    test('sai enquanto o plugin prepara: a releitura impede o aviso', () async {
      await _marker.set(_a);
      final preparing = Completer<void>();
      final release = Completer<Object?>();
      onInitialize = () {
        preparing.complete();
        return release.future;
      };

      final handled = NotificationService.onBackgroundMessage(_dataOnly(_a));
      await preparing.future;
      await _marker.set(null);
      release.complete(true);
      await handled;

      expect(shown(), isEmpty);
    });
  });

  group('troca em andamento', () {
    for (final next in [null, _b]) {
      for (final operation in ['ler', 'escrever']) {
        final what = next == null ? 'saída' : 'troca direta';
        test('$what parada ao $operation: o outro isolate não vê quem sai',
            () async {
          expect(await _marker.set(_a), isFalse);
          final gate = disk.gate = _Gate(operation);
          final switching = _marker.set(next);
          await gate.entered.future;

          // O outro isolate: nada da memória deste, só o disco.
          PushRecipientMarker.forgetMemory();
          expect(await _stored(), _a);
          expect(await _marker.read(), isNull);
          await NotificationService.onBackgroundMessage(_dataOnly(_a));
          expect(shown(), isEmpty);

          gate.release.complete();
          expect(await switching, isTrue);
          PushRecipientMarker.forgetMemory();
          expect(await _marker.read(), next);
          expect(await _sentinelStored(), isFalse);
        });
      }
    }

    test('neste isolate vale já no pedido, mesmo sem a sentinela no disco',
        () async {
      final flags = _useFlags();
      await _marker.set(_a);
      final earlier = _marker.read();
      flags.failSet = true;
      final gate = disk.gate = _Gate('escrever');
      final switching = _marker.set(null);
      expect(await earlier, isNull);
      await gate.entered.future;
      gate.release.complete();
      await switching;
      expect(await _marker.read(), isNull);
    });

    test('começa durante uma leitura: a leitura não devolve quem sai', () async {
      await _marker.set(_a);
      final reading = disk.gate = _Gate('ler');
      final read = _marker.read();
      await reading.entered.future;

      // A troca para antes de apagar o marcador.
      final writing = disk.gate = _Gate('escrever');
      final switching = _marker.set(null);
      await writing.entered.future;
      PushRecipientMarker.forgetMemory();
      reading.release.complete();
      expect(await read, isNull);

      writing.release.complete();
      await switching;
    });

    test('trocas em fila: a sentinela só sai no fim da última', () async {
      final flags = _useFlags();
      await _marker.set(_a);
      flags.operations.clear();
      await Future.wait([_marker.set(_b), _marker.set(null)]);
      expect(flags.operations, ['gravar', 'gravar', 'tirar']);
      expect(await _marker.read(), isNull);
      expect(await _sentinelStored(), isFalse);
    });

    test('não dá para tirar a sentinela: fica sem push até a próxima gravação',
        () async {
      final flags = _useFlags();
      await _marker.set(_a);
      flags.failRemove = true;
      await _marker.set(_b);

      expect(await _stored(), _b);
      expect(await _marker.read(), isNull);
      PushRecipientMarker.forgetMemory();
      expect(await _marker.read(), isNull);
      await NotificationService.onBackgroundMessage(_dataOnly(_b));
      expect(shown(), isEmpty);

      // A sentinela que sobrou não faz a mesma conta parecer outra.
      flags.failRemove = false;
      expect(await _marker.set(_b), isFalse);
      expect(await _marker.read(), _b);
      expect(await _sentinelStored(), isFalse);
    });

    test('gravar a sentinela falha: a troca é feita do mesmo jeito', () async {
      final flags = _useFlags();
      flags.failSet = true;
      await _marker.set(_a);
      expect(await _marker.read(), _a);
    });
  });

  testWidgets('abre com o marcador que não pôde ser apagado: corrige',
      (tester) async {
    await _marker.set(_a);
    disk
      ..failRemove = true
      ..failWrite = true;
    await _marker.set(null);
    PushRecipientMarker.forgetMemory();
    disk
      ..failRemove = false
      ..failWrite = false;
    calls.clear();

    await _openRoot(tester, _Auth(_b));

    expect(await _marker.read(), _b);
    expect(await _stored(), _b);
    expect(cancels(), 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('limpeza que falhou na troca é repetida na próxima abertura',
      (tester) async {
    final auth = _Auth(_a);
    await _openRoot(tester, auth);
    onCancelAll = () async => throw PlatformException(code: 'ficticio');
    auth.emit(AuthChangeEvent.signedIn, _b);
    await tester.pump();
    expect(cancels(), 1);
    await tester.pumpWidget(const SizedBox());

    // Reaberto com a mesma conta: a limpeza ficou por fazer.
    onCancelAll = () async => null;
    await _openRoot(tester, _Auth(_b));
    await tester.pump();
    expect(cancels(), 2);
    await tester.pumpWidget(const SizedBox());

    // Feita: a abertura seguinte não repete.
    await _openRoot(tester, _Auth(_b));
    await tester.pump();
    expect(cancels(), 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('abre logado em conta diferente da do marcador: limpa a barra',
      (tester) async {
    await _marker.set(_a);
    calls.clear();
    await _openRoot(tester, _Auth(_b));
    await tester.pump();
    expect(cancels(), 1);
    await tester.pumpWidget(const SizedBox());
  });

  test('o app novo registra o aparelho com o formato 2', () async {
    // O servidor é local e falso.
    final blocked = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = blocked);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final sent = Completer<Object?>();
    server.listen((request) async {
      sent.complete(jsonDecode(await utf8.decoder.bind(request).join()));
      request.response.statusCode = 201;
      await request.response.close();
    });
    final client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'chave-ficticia',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);

    await PushTokenRepository(client: client).upsertToken('token-ficticio');

    final body = await sent.future;
    final row = (body is List ? body.single : body) as Map;
    expect(row['push_format'], 2);
    expect(row['token'], 'token-ficticio');
  });

  group('SessionScope', () {
    testWidgets('grava na entrada e apaga na saída', (tester) async {
      final auth = _Auth();
      await _openRoot(tester, auth);

      auth.emit(AuthChangeEvent.signedIn, _a);
      await tester.pump();
      expect(await _marker.read(), _a);
      await NotificationService.onForegroundMessage(_dataOnly(_a));
      expect(shown(), hasLength(1));

      auth.emit(AuthChangeEvent.signedOut, null);
      await tester.pump();
      expect(await _marker.read(), isNull);
      await NotificationService.onForegroundMessage(_dataOnly(_a));
      expect(shown(), hasLength(1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('troca direta: passa a valer só quem entrou', (tester) async {
      final auth = _Auth(_a);
      await _openRoot(tester, auth);
      expect(await _marker.read(), _a);

      auth.emit(AuthChangeEvent.signedIn, _b);
      await tester.pump();
      expect(await _marker.read(), _b);
      await NotificationService.onForegroundMessage(_dataOnly(_a));
      expect(shown(), isEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('saída e troca limpam a barra; entrada não', (tester) async {
      final auth = _Auth();
      await _openRoot(tester, auth);
      calls.clear();

      auth.emit(AuthChangeEvent.signedIn, _a);
      await tester.pump();
      auth.emit(AuthChangeEvent.tokenRefreshed, _a);
      await tester.pump();
      expect(cancels(), 0);

      auth.emit(AuthChangeEvent.signedIn, _b);
      await tester.pump();
      expect(cancels(), 1);

      auth.emit(AuthChangeEvent.signedOut, null);
      await tester.pump();
      expect(cancels(), 2);
      await tester.pumpWidget(const SizedBox());
    });

    for (final hangs in [false, true]) {
      testWidgets(
          'limpar a barra ${hangs ? 'não termina' : 'falha'}: a saída segue',
          (tester) async {
        final auth = _Auth(_a);
        await _openRoot(tester, auth);
        final never = Completer<Object?>();
        onCancelAll = hangs
            ? () => never.future
            : () async => throw PlatformException(code: 'ficticio');

        auth.emit(AuthChangeEvent.signedOut, null);
        await tester.pump();
        auth.emit(AuthChangeEvent.signedIn, _b);
        await tester.pump();

        // A da saída e, na entrada seguinte, a repetição do que não terminou.
        expect(cancels(), 2);
        expect(await _marker.read(), _b);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('aberto sem sessão: apaga o que tiver ficado', (tester) async {
      await _marker.set(_a);
      await _openRoot(tester, _Auth());
      expect(await _marker.read(), isNull);
      expect(cancels(), 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('aberto já logado: grava', (tester) async {
      await _openRoot(tester, _Auth(_a));
      expect(await _marker.read(), _a);
      expect(cancels(), 0);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
