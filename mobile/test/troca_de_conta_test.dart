// Troca de conta sem fechar o app: a conta seguinte não pode ver dado da
// anterior. Tudo fictício; nenhum acesso a servidor.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:terapia_esquema/core/session/session_scope.dart';
import 'package:terapia_esquema/features/auth/data/auth_repository.dart';
import 'package:terapia_esquema/features/auth/data/login_prefs_store.dart';
import 'package:terapia_esquema/features/auth/providers/auth_providers.dart';
import 'package:terapia_esquema/features/daily_monitors/data/daily_monitors_repository.dart';
import 'package:terapia_esquema/features/daily_monitors/providers/daily_monitors_providers.dart';
import 'package:terapia_esquema/features/mental_map/data/mental_map_repository.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_case_map.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_case_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_clinical_core.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_data.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_genogram_summary.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_history_links.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_therapy_plan.dart';
import 'package:terapia_esquema/features/mental_map/domain/mental_map_validation_summary.dart';
import 'package:terapia_esquema/features/mental_map/providers/mental_map_providers.dart';
import 'package:terapia_esquema/features/profile/data/profile_repository.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/profile/providers/profile_providers.dart';

const _ana = 'ana@ficticio.test';
const _bia = 'bia@ficticio.test';
const _xis = 'xis@ficticio.test';
const _ypsilon = 'ypsilon@ficticio.test';
const _patientCtx = StaffMentalMapContext(
  role: ProfileRole.psychologist,
  patientId: 'paciente-ficticio',
);

const _profiles = {
  _ana: ('Ana', ProfileRole.patient),
  _bia: ('Bia', ProfileRole.patient),
  _xis: ('Xis', ProfileRole.psychologist),
  _ypsilon: ('Ypsilon', ProfileRole.psychologist),
};

Session _session(String email) => Session(
      accessToken: 'token-ficticio',
      tokenType: 'bearer',
      user: User(
        id: email,
        email: email,
        appMetadata: const {},
        userMetadata: const {},
        aud: 'authenticated',
        createdAt: '2026-01-01T00:00:00Z',
      ),
    );

/// Como o Supabase (ReplaySubject): quem passa a escutar recebe **todos** os
/// eventos anteriores, não só o último.
class _Auth extends Fake implements AuthRepository {
  final _events = StreamController<AuthState>.broadcast(sync: true);
  final _history = <AuthState>[
    const AuthState(AuthChangeEvent.initialSession, null),
  ];
  AuthState get _last => _history.last;

  void emit(AuthChangeEvent event, String? email) {
    _history.add(AuthState(event, email == null ? null : _session(email)));
    _events.add(_last);
  }

  @override
  Stream<AuthState> get authStateChanges => Stream.multi((out) {
        _history.forEach(out.add);
        final sub = _events.stream.listen(out.add);
        out.onCancel = sub.cancel;
      });

  @override
  Session? get currentSession => _last.session;

  @override
  bool get hasSession => currentSession != null;

  String? get email => currentSession?.user.id;

  @override
  Future<Session> signInWithEmail({
    required String email,
    required String password,
  }) async {
    emit(AuthChangeEvent.signedIn, email);
    return currentSession!;
  }

  @override
  Future<void> signOut() async => emit(AuthChangeEvent.signedOut, null);
}

class _Profiles extends Fake implements ProfileRepository {
  _Profiles(this.auth);
  final _Auth auth;

  @override
  Future<UserProfile> fetchCurrentProfile() async {
    final email = auth.email!;
    final (name, role) = _profiles[email]!;
    return UserProfile(
      id: email,
      clinicId: 'clinica-ficticia',
      role: role,
      fullName: name,
      email: email,
      isActive: true,
    );
  }
}

class _Monitors extends Fake implements DailyMonitorsRepository {
  _Monitors(this.auth);
  final _Auth auth;

  @override
  Future<String> getPatientIdForCurrentProfile() async =>
      'id-de-${_profiles[auth.email]!.$1}';
}

MentalMapData _data(String label) => MentalMapData(
      patientName: label,
      caseMap: MentalCaseMap.empty,
      caseSummary: MentalMapCaseSummary.empty,
      validationSummary: MentalMapValidationSummary.empty,
      clinicalCore: MentalMapClinicalCore.empty,
      historyLinks: MentalMapHistoryLinks.empty,
      therapyPlan: MentalMapTherapyPlan.empty,
      questionnaires: const [],
      activeProblems: const [],
      activeGoals: const [],
      recentMonitors: const [],
      recentTimelineEvents: const [],
      genogram: MentalMapGenogramSummary.empty,
    );

class _Maps extends Fake implements MentalMapRepository {
  _Maps(this.auth);
  final _Auth auth;

  /// Resposta da próxima leitura de quem está nesta chave.
  final pending = <String, Completer<MentalMapData>>{};
  final failing = <String>{};

  Future<MentalMapData> _answer(String label) async {
    final email = auth.email!;
    if (failing.contains(email)) {
      throw StateError('falha ficticia de ${_profiles[email]!.$1}');
    }
    return pending[email]?.future ?? Future.value(_data(label));
  }

  @override
  Future<MentalMapData> loadMyMentalMap() =>
      _answer('mapa de ${_profiles[auth.email]!.$1}');

  @override
  Future<MentalMapData> loadForPatient(String patientId) =>
      _answer('ficha vista por ${_profiles[auth.email]!.$1}');
}

/// O que as telas observam: sem perfil, nada de dado é lido.
class _Screen extends ConsumerWidget {
  const _Screen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(authControllerProvider).valueOrNull;
    if (profile == null) return const Text('entrar');
    if (profile.role == ProfileRole.patient) {
      return Column(
        children: [
          _show('mapa', ref.watch(myMentalMapProvider), (d) => d.patientName),
          _show('id', ref.watch(myPatientIdProvider), (id) => id),
        ],
      );
    }
    return _show(
      'ficha',
      ref.watch(staffMentalMapProvider(_patientCtx)),
      (d) => d.patientName,
    );
  }

  static Widget _show<T>(
    String name,
    AsyncValue<T> value,
    String Function(T) label,
  ) =>
      Text(
        value.when(
          data: label,
          error: (e, _) => '$name: erro $e',
          loading: () => '$name: carregando',
        ),
      );
}

class _App {
  _App(this.tester) {
    maps = _Maps(auth);
  }

  final WidgetTester tester;
  final auth = _Auth();
  late final _Maps maps;

  /// A raiz do app como em main.dart.
  Future<void> open() {
    SharedPreferences.setMockInitialValues({});
    return tester.pumpWidget(
      SessionScope(
        auth: auth,
        loginPrefs: _LoginPrefs(),
        forgetDeviceToken: () async {},
        overrides: [
          profileRepositoryProvider.overrideWithValue(_Profiles(auth)),
          dailyMonitorsRepositoryProvider.overrideWithValue(_Monitors(auth)),
          mentalMapRepositoryProvider.overrideWithValue(maps),
        ],
        child: const MaterialApp(home: _Screen()),
      ),
    );
  }

  AuthController get _controller => ProviderScope.containerOf(
        tester.element(find.byType(_Screen)),
      ).read(authControllerProvider.notifier);

  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> signIn(String email) async {
    await _controller.signIn(email, 'senha-ficticia');
    await settle();
  }

  Future<void> signOut() async {
    await _controller.signOut();
    await settle();
  }
}

void _expectOnlyBia() {
  expect(find.textContaining('Ana'), findsNothing);
  expect(find.text('mapa de Bia'), findsOneWidget);
  expect(find.text('id-de-Bia'), findsOneWidget);
}

void main() {
  group('paciente A sai e paciente B entra no mesmo app', () {
    testWidgets('A com o mapa pronto', (tester) async {
      final app = _App(tester);
      await app.open();
      await app.signIn(_ana);
      expect(find.text('mapa de Ana'), findsOneWidget);

      await app.signOut();
      expect(find.text('entrar'), findsOneWidget);
      await app.signIn(_bia);

      _expectOnlyBia();
    });

    testWidgets('A com o mapa ainda carregando', (tester) async {
      final app = _App(tester);
      final late = Completer<MentalMapData>();
      app.maps.pending[_ana] = late;
      await app.open();
      await app.signIn(_ana);
      expect(find.text('mapa: carregando'), findsOneWidget);

      await app.signOut();
      await app.signIn(_bia);
      // A resposta de A só chega depois que B já entrou.
      late.complete(_data('mapa de Ana'));
      await app.settle();

      _expectOnlyBia();
    });

    testWidgets('A com o mapa em erro', (tester) async {
      final app = _App(tester);
      app.maps.failing.add(_ana);
      await app.open();
      await app.signIn(_ana);
      expect(find.textContaining('falha ficticia de Ana'), findsOneWidget);

      await app.signOut();
      await app.signIn(_bia);

      _expectOnlyBia();
    });

    testWidgets('sessão de A encerrada pelo servidor', (tester) async {
      final app = _App(tester);
      await app.open();
      await app.signIn(_ana);

      app.auth.emit(AuthChangeEvent.signedOut, null);
      await app.settle();
      await app.signIn(_bia);

      _expectOnlyBia();
    });

    testWidgets('troca direta de A para B, sem saída', (tester) async {
      final app = _App(tester);
      await app.open();
      await app.signIn(_ana);

      app.auth.emit(AuthChangeEvent.signedIn, _bia);
      await app.settle();

      _expectOnlyBia();
    });
  });

  testWidgets('psicóloga Y não recebe a ficha guardada da psicóloga X',
      (tester) async {
    final app = _App(tester);
    // Y não tem vínculo: o servidor recusaria a leitura.
    app.maps.failing.add(_ypsilon);
    await app.open();
    await app.signIn(_xis);
    expect(find.text('ficha vista por Xis'), findsOneWidget);

    await app.signOut();
    await app.signIn(_ypsilon);

    expect(find.text('ficha vista por Xis'), findsNothing);
    expect(find.textContaining('falha ficticia de Ypsilon'), findsOneWidget);
  });
}

/// O e-mail lembrado, em memória (o de verdade grava no aparelho).
class _LoginPrefs implements LoginPrefsStore {
  String? email = 'conta-a@ficticio.test';
  int clears = 0;

  @override
  Future<Directory> Function() get directory => throw UnimplementedError();

  @override
  Future<String?> lastEmail() async => email;

  @override
  Future<void> saveLastEmail(String value) async => email = value;

  @override
  Future<void> clear() async {
    clears++;
    email = null;
  }
}
