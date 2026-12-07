import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../demo/demo_mode.dart';
import '../../demo/fakes/demo_mental_map_repositories.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/error_mapper.dart';
import '../../daily_monitors/providers/daily_monitors_providers.dart';
import '../../patient_infographic/providers/own_infographic_providers.dart';
import '../../profile/domain/profile_role.dart';
import '../data/mental_map_repository.dart';
import '../domain/mental_case_map.dart';
import '../domain/mental_map_data.dart';
import '../domain/mental_map_tree.dart';
import '../domain/mental_map_tree_builder.dart';

/// A lista autorizada do infográfico, lida de novo a cada carga do mapa: uma
/// autorização retirada não fica guardada.
final authorizedTimelineReaderProvider = Provider<AuthorizedTimelineReader>(
  (ref) => (patientId) =>
      ref.refresh(ownInfographicTimelineProvider(patientId).future),
);

final mentalMapRepositoryProvider = Provider<MentalMapRepository>((ref) {
  if (ref.watch(demoModeProvider)) return buildDemoMentalMapRepository();
  return MentalMapRepository(
    authorizedTimeline: ref.watch(authorizedTimelineReaderProvider),
  );
});

final myMentalMapProvider =
    AsyncNotifierProvider<MyMentalMapNotifier, MentalMapData>(
  MyMentalMapNotifier.new,
);

class MyMentalMapNotifier extends AsyncNotifier<MentalMapData> {
  @override
  Future<MentalMapData> build() async {
    return ref.read(mentalMapRepositoryProvider).loadMyMentalMap();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(mentalMapRepositoryProvider).loadMyMentalMap(),
    );
  }
}

class StaffMentalMapContext {
  const StaffMentalMapContext({
    required this.role,
    required this.patientId,
  });

  final ProfileRole role;
  final String patientId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StaffMentalMapContext &&
          role == other.role &&
          patientId == other.patientId;

  @override
  int get hashCode => Object.hash(role, patientId);
}

final staffMentalMapProvider =
    FutureProvider.family<MentalMapData, StaffMentalMapContext>(
  (ref, ctx) {
    return ref.read(mentalMapRepositoryProvider).loadForPatient(ctx.patientId);
  },
);

/// Acesso negado ou sessão que não vale mais.
const _accessCodes = {
  AppExceptionCodes.forbidden,
  AppExceptionCodes.unauthorized,
  AppExceptionCodes.sessionExpired,
};

/// Código da recusa que chegou com um mapa já carregado. O Riverpod guarda o
/// valor anterior em qualquer erro ou nova tentativa; por isso a recusa vale
/// até uma carga com sucesso.
String? _denial(
  AsyncValue<Object?> map,
  List<AsyncValue<Object?>> sources,
  String? before,
) {
  if (sources.every((s) => !s.isLoading && !s.hasError)) return null;
  if (map.hasValue) {
    for (final source in sources) {
      if (!source.hasError) continue;
      final code = mapToAppException(source.error!).code;
      if (_accessCodes.contains(code)) return code;
    }
  }
  return before;
}

/// O que a tela da paciente recebe no lugar do mapa quando o acesso é negado.
class MapAccessDenied implements Exception {
  const MapAccessDenied(this.code, {required this.retrying});
  final String code;
  final bool retrying;
}

/// Recusa de acesso ao mapa da paciente (null = pode mostrar).
final myMapDenialProvider =
    NotifierProvider<MyMapDenialNotifier, String?>(MyMapDenialNotifier.new);

class MyMapDenialNotifier extends Notifier<String?> {
  String? _code;

  @override
  String? build() {
    final id = ref.watch(myPatientIdProvider);
    final map = ref.watch(myMentalMapProvider);
    return _code = _denial(map, [id, map], _code);
  }
}

/// Recusa de acesso à ficha aberta pela equipe (null = pode mostrar).
final staffMapDenialProvider = NotifierProvider.family<StaffMapDenialNotifier,
    String?, StaffMentalMapContext>(StaffMapDenialNotifier.new);

class StaffMapDenialNotifier
    extends FamilyNotifier<String?, StaffMentalMapContext> {
  String? _code;

  @override
  String? build(StaffMentalMapContext arg) {
    final map = ref.watch(staffMentalMapProvider(arg));
    return _code = _denial(map, [map], _code);
  }
}

/// Tudo o que a tela da paciente recebe: a árvore já restrita e um centro sem
/// demandas, objetivos ou check-in. Nada de [MentalMapData] segue adiante.
class PatientMentalMapView {
  const PatientMentalMapView({
    required this.tree,
    required this.center,
    this.refreshFailed = false,
  });

  factory PatientMentalMapView.from(
    MentalMapData data, {
    bool refreshFailed = false,
  }) {
    final center = data.caseMap.center;
    return PatientMentalMapView(
      tree: buildMentalMapTree(data, role: ProfileRole.patient),
      refreshFailed: refreshFailed,
      center: MentalCaseMapCenter(
        patientName: center.patientName,
        initials: center.initials,
        avatarType: center.avatarType,
        photoUrl: center.photoUrl,
        avatarConfig: center.avatarConfig,
        activeProblemsLabel: '',
        activeGoalsLabel: '',
        lastCheckInLabel: '',
      ),
    );
  }

  final MentalMapTreeNode tree;
  final MentalCaseMapCenter center;

  /// A última atualização falhou: o mapa na tela é o anterior.
  final bool refreshFailed;
}

final patientMentalMapViewProvider =
    Provider<AsyncValue<PatientMentalMapView>>((ref) {
  // Acesso negado numa atualização: nada do mapa anterior segue adiante.
  final denied = ref.watch(myMapDenialProvider);
  if (denied != null) {
    final retrying = ref.watch(myPatientIdProvider).isLoading ||
        ref.watch(myMentalMapProvider).isLoading;
    return AsyncValue.error(
        MapAccessDenied(denied, retrying: retrying), StackTrace.empty);
  }
  // Falha ao identificar a paciente, sem identificação anterior: o mesmo
  // estado de erro do mapa.
  final id = ref.watch(myPatientIdProvider);
  final idFailed = id.hasError && !id.isLoading;
  if (idFailed && !id.hasValue) {
    return AsyncValue.error(id.error!, StackTrace.empty);
  }
  final map = ref.watch(myMentalMapProvider);
  final data = map.valueOrNull;
  if (data != null) {
    // Com mapa anterior a falha não some: a tela avisa.
    return AsyncValue.data(PatientMentalMapView.from(data,
        refreshFailed: idFailed || (map.hasError && !map.isLoading)));
  }
  if (map.hasError && !map.isLoading) {
    return AsyncValue.error(map.error!, map.stackTrace ?? StackTrace.empty);
  }
  return const AsyncValue.loading();
});

/// Puxar para atualizar (e "Tentar novamente") da paciente.
Future<void> refreshPatientMentalMap(WidgetRef ref) =>
    ref.read(myMentalMapProvider.notifier).refresh();
