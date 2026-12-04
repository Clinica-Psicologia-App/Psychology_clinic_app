import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/onboarding_store.dart';

final onboardingStoreProvider = Provider<OnboardingStore>((ref) {
  return const OnboardingStore();
});

/// Valor já lido, passado de uma conta para a seguinte (nulo: ler do disco).
final onboardingSeedProvider = Provider<bool?>((_) => null);

/// Estado do onboarding: `AsyncLoading` enquanto lê o disco, depois
/// `AsyncData(true|false)` indicando se já foi visto.
final onboardingSeenProvider =
    StateNotifierProvider<OnboardingController, AsyncValue<bool>>((ref) {
  final seed = ref.read(onboardingSeedProvider);
  final controller =
      OnboardingController(ref.read(onboardingStoreProvider), seed: seed);
  if (seed == null) controller.load();
  return controller;
});

class OnboardingController extends StateNotifier<AsyncValue<bool>> {
  OnboardingController(this._store, {bool? seed})
      : super(seed == null
            ? const AsyncValue.loading()
            : AsyncValue.data(seed));

  final OnboardingStore _store;

  Future<void> load() async {
    final seen = await _store.hasSeen();
    if (mounted) state = AsyncValue.data(seen);
  }

  Future<void> markSeen() async {
    await _store.markSeen();
    if (mounted) state = const AsyncValue.data(true);
  }
}
