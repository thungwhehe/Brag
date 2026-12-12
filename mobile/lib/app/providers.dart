import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/data/traffic_service.dart';
import '../features/carpool/carpool_repository.dart';
import '../core/data/api_brag_repository.dart';
import '../core/data/brag_repository.dart';
import '../core/data/goong_service.dart';
import '../core/data/mock_brag_repository.dart';
import '../core/models.dart';
import '../core/data/preview_repository.dart';
import '../core/data/secure_session_store.dart';

final repositoryProvider = Provider<BragRepository>((ref) {
  // Set BRAG_API_URL (e.g. http://localhost:8080) to use the real backend.
  const apiUrl = String.fromEnvironment('BRAG_API_URL');
  const shared = bool.fromEnvironment('BRAG_SHARED_PREVIEW');
  final BragRepository repo = apiUrl.isNotEmpty
      ? ApiBragRepository(
          baseUrl: apiUrl,
          store: const SecureSessionStore('brag_api_session'),
        )
      : shared && kIsWeb
      ? PreviewRepository(
          Uri.base.resolve('/preview-api').toString(),
          const SecureSessionStore('brag_preview_session'),
        )
      : MockBragRepository(store: const SecureSessionStore());
  ref.onDispose(repo.dispose);
  return repo;
});
final revisionsProvider = StreamProvider<int>((ref) async* {
  yield 0;
  yield* ref.watch(repositoryProvider).changes;
});
final dataProvider = Provider<({BragRepository repo, int revision})>((ref) {
  final revision = ref.watch(revisionsProvider).value ?? 0;
  return (repo: ref.watch(repositoryProvider), revision: revision);
});
final mapTilesProvider = Provider<bool>(
  (ref) => const bool.fromEnvironment('MAP_TILES', defaultValue: true),
);
final driverSimulationProvider = Provider<bool>((ref) {
  if (!const bool.fromEnvironment('BRAG_DRIVER_SIMULATION')) return false;
  final repo = ref.watch(repositoryProvider);
  return ref.watch(mapTilesProvider) &&
      (repo is MockBragRepository ||
          repo is PreviewRepository ||
          repo is ApiBragRepository);
});
final sessionProvider = NotifierProvider<SessionController, Account?>(
  SessionController.new,
);

class SessionController extends Notifier<Account?> {
  @override
  Account? build() => null;
  void restore(Account? user) {
    state = user;
  }

  Future<void> login(String email, String password) async {
    state = await ref.read(repositoryProvider).login(email, password);
  }

  Future<void> logout() async {
    await ref.read(repositoryProvider).logout();
    state = null;
  }
}

// Shared maps use the authenticated transport of the screen that owns them.
final trafficServiceProvider = Provider.family<TrafficService, bool>((
  ref,
  carpool,
) {
  if (carpool) {
    final repo = ref.watch(carpoolRepositoryProvider);
    return TrafficService(repo is ApiCarpoolRepository ? repo.http : null);
  }
  final repo = ref.watch(repositoryProvider);
  return TrafficService(repo is ApiBragRepository ? repo.http : null);
});

final goongProvider = Provider<GoongService>((ref) {
  final service = GoongService();
  ref.onDispose(service.dispose);
  return service;
});
