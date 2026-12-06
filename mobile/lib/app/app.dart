import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../core/ui/theme.dart';
import '../core/ui/widgets.dart';
import '../features/auth/auth_screen.dart';
import '../features/passenger/passenger_screens.dart';
import '../features/driver/driver_screens.dart';
import '../features/admin/admin_screens.dart';
import '../features/carpool/carpool_screens.dart';
import 'providers.dart';

String homeFor(AppRole role) => switch (role) {
  AppRole.passenger => '/passenger',
  AppRole.driver => '/driver',
  AppRole.admin => '/admin/accounts',
};
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.listen(revisionsProvider, (_, _) {
    final repo = ref.read(repositoryProvider);
    if (ref.read(sessionProvider) != null && repo.currentUser?.active != true) {
      ref.read(sessionProvider.notifier).restore(null);
    }
    refresh.value++;
  });
  final router = GoRouter(
    initialLocation: const bool.fromEnvironment('BRAG_CARPOOL_MODE')
        ? '/carpool'
        : '/login',
    refreshListenable: refresh,
    redirect: (context, state) {
      final user = ref.read(sessionProvider), path = state.uri.path;
      // Xe ghép xác thực với backend thật; phần preview của TV5 giữ phiên riêng.
      if (path == '/carpool') return null;
      final auth = path == '/login' || path == '/register';
      if (user == null) return auth ? null : '/login';
      final home = homeFor(user.role);
      if (auth || !path.startsWith('/${user.role.name}')) return home;
      return null;
    },
    routes: [
      GoRoute(path: '/carpool', builder: (_, _) => const CarpoolHome()),
      GoRoute(path: '/login', builder: (_, _) => const AuthScreen()),
      GoRoute(
        path: '/register',
        builder: (_, _) => const AuthScreen(register: true),
      ),
      GoRoute(
        path: '/passenger',
        builder: (_, _) => const PassengerHome(),
        routes: [
          GoRoute(
            path: 'confirm',
            builder: (_, state) => state.extra is BookingDraft
                ? FareConfirmation(state.extra! as BookingDraft)
                : const PassengerHome(),
          ),
          GoRoute(
            path: 'ride/:id',
            builder: (_, state) => PassengerRide(state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(path: '/driver', builder: (_, _) => const DriverHome()),
      GoRoute(
        path: '/admin/accounts',
        builder: (_, _) => const AdminAccounts(),
        routes: [
          GoRoute(path: 'create', builder: (_, _) => const CreateDriver()),
          GoRoute(
            path: ':id',
            builder: (_, state) => AccountDetail(state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: '/admin/rides',
        builder: (_, _) => const AdminRides(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, state) => AdminRideDetail(state.pathParameters['id']!),
          ),
        ],
      ),
    ],
    errorBuilder: (context, _) => BragPage(
      title: 'Không tìm thấy trang',
      child: EmptyState(
        'Trang không tồn tại',
        'Quay lại trang chính để tiếp tục.',
        action: ActionButton(
          label: 'Về trang chính',
          onPressed: () async => context.go(
            ref.read(sessionProvider) == null
                ? '/login'
                : homeFor(ref.read(sessionProvider)!.role),
          ),
        ),
      ),
    ),
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

class BragApp extends ConsumerWidget {
  const BragApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'Brag',
    debugShowCheckedModeBanner: false,
    theme: bragTheme(),
    locale: const Locale('vi'),
    supportedLocales: const [Locale('vi'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    routerConfig: ref.watch(routerProvider),
  );
}
