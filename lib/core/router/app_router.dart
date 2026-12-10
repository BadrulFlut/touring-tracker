import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/splash_screen.dart';
import '../../features/discover/discover_screen.dart';
import '../../features/groups/group_detail_screen.dart';
import '../../features/groups/groups_screen.dart';
import '../../features/home/home_map_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/route/route_planner_screen.dart';
import '../../features/tourings/create_touring_screen.dart';
import '../../features/tourings/my_tourings_screen.dart';
import '../../features/tourings/touring_detail_screen.dart';
import '../../features/tracking/live_map_screen.dart';

abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const home = '/home';
  static const groups = '/groups';
  static const tourings = '/tourings';
  static const discover = '/discover';
  static const profile = '/profile';

  static String group(String id) => '/groups/$id';
  static String newTouring(String groupId) => '/groups/$groupId/new-touring';
  static String touring(String id) => '/tourings/$id';
  static String live(String id) => '/live/$id';

  /// Peta langsung dalam mode riding (navigasi).
  static String ride(String id) => '/live/$id?ride=1';
  static String route(String id) => '/route/$id';
}

final _rootNavigatorKey = GlobalKey<NavigatorState>();

/// Tanpa tab bar: peta adalah layar utama, layar lain dibuka di atasnya.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(authStateProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    observers: [_UnfocusObserver()],
    navigatorKey: _rootNavigatorKey,
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authStateProvider);
      final loc = state.matchedLocation;
      if (auth.isLoading && !auth.hasValue) return loc == Routes.splash ? null : Routes.splash;
      final signedIn = auth.value != null;
      if (!signedIn) return loc == Routes.login ? null : Routes.login;
      if (loc == Routes.login || loc == Routes.splash || loc == '/') return Routes.home;
      return null;
    },
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(path: Routes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(path: Routes.home, builder: (_, _) => const HomeMapScreen()),
      GoRoute(
        path: Routes.groups,
        builder: (_, _) => const GroupsScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, s) => GroupDetailScreen(groupId: s.pathParameters['id']!),
            routes: [
              GoRoute(path: 'new-touring', builder: (_, s) => CreateTouringScreen(groupId: s.pathParameters['id']!)),
            ],
          ),
        ],
      ),
      GoRoute(
        path: Routes.tourings,
        builder: (_, _) => const MyTouringsScreen(),
        routes: [
          GoRoute(path: ':id', builder: (_, s) => TouringDetailScreen(touringId: s.pathParameters['id']!)),
        ],
      ),
      GoRoute(
        path: '/live/:id',
        builder: (_, s) => LiveMapScreen(
          touringId: s.pathParameters['id']!,
          ride: s.uri.queryParameters['ride'] == '1',
        ),
      ),
      GoRoute(path: '/route/:id', builder: (_, s) => RoutePlannerScreen(touringId: s.pathParameters['id']!)),
      GoRoute(path: Routes.discover, builder: (_, _) => const DiscoverScreen()),
      GoRoute(path: Routes.profile, builder: (_, _) => const ProfileScreen()),
    ],
  );
});


/// Tutup keyboard setiap kali pindah halaman. Keyboard yang muncul/hilang saat halaman berisi peta
/// sedang dibuka/ditutup mengubah ukuran platform view peta di tengah transisi — sumber crash di
/// sebagian HP.
class _UnfocusObserver extends NavigatorObserver {
  void _unfocus() => FocusManager.instance.primaryFocus?.unfocus();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _unfocus();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _unfocus();
}
