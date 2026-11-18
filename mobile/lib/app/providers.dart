import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/data/brag_repository.dart';
import '../core/data/goong_service.dart';
import '../core/data/mock_brag_repository.dart';
import '../core/models.dart';

final repositoryProvider = Provider<BragRepository>((ref) {
  final repo = MockBragRepository();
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

final goongProvider = Provider<GoongService>((ref) {
  final service = GoongService();
  ref.onDispose(service.dispose);
  return service;
});
