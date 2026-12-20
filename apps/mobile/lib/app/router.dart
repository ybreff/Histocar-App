import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/presentation/pages/login_page.dart';
import '../features/auth/presentation/pages/splash_page.dart';
import '../features/auth/presentation/pages/workshop_selection_page.dart';
import '../features/customers/presentation/pages/customer_detail_page.dart';
import '../features/dashboard/presentation/pages/summary_page.dart';
import '../features/notifications/presentation/pages/notifications_page.dart';
import '../features/orders/presentation/pages/new_order_page.dart';
import '../features/orders/presentation/pages/order_detail_page.dart';
import '../features/orders/presentation/pages/orders_page.dart';
import '../features/search/presentation/pages/search_page.dart';
import '../features/vehicles/presentation/pages/vehicle_detail_page.dart';
import 'app_shell.dart';
import 'providers.dart';
import '../features/auth/domain/entities/auth_state.dart';

abstract final class AppRoutes {
  static const splash = '/splash';
  static const login = '/login';
  static const workshop = '/workshop';
  static const orders = '/orders';
  static const search = '/search';
  static const notifications = '/notifications';
  static const summary = '/summary';
  static const newOrder = '/orders/new';
  static String order(String id) => '/orders/$id';
}

/// Decide a dónde va el usuario según su sesión. Pura: testeable.
String? redirectForAuth(AuthState auth, String location) {
  const publicRoutes = {AppRoutes.splash, AppRoutes.login, AppRoutes.workshop};
  switch (auth) {
    case AuthUnknown() || AuthRestoreFailed():
      return location == AppRoutes.splash ? null : AppRoutes.splash;
    case AuthUnauthenticated():
      return location == AppRoutes.login ? null : AppRoutes.login;
    case AuthSelectingWorkshop():
      return location == AppRoutes.workshop ? null : AppRoutes.workshop;
    case AuthAuthenticated():
      return publicRoutes.contains(location) ? AppRoutes.orders : null;
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(sessionManagerProvider);
  final router = GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: session.state,
    redirect: (context, state) =>
        redirectForAuth(session.state.value, state.matchedLocation),
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashPage(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: AppRoutes.workshop,
        builder: (context, state) => const WorkshopSelectionPage(),
      ),
      // Pestañas con barra inferior. Cada una conserva su estado.
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.orders,
                builder: (context, state) => const OrdersPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.search,
                builder: (context, state) => const SearchPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.notifications,
                builder: (context, state) => const NotificationsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.summary,
                builder: (context, state) => const SummaryPage(),
              ),
            ],
          ),
        ],
      ),
      // Pantallas a pantalla completa (sin barra inferior). `new` va antes de `:id`.
      GoRoute(
        path: AppRoutes.newOrder,
        builder: (context, state) =>
            NewOrderPage(initialPlate: state.uri.queryParameters['plate']),
      ),
      GoRoute(
        path: '/customers/:id',
        builder: (context, state) =>
            CustomerDetailPage(customerId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/vehicles/:id',
        builder: (context, state) =>
            VehicleDetailPage(vehicleId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/orders/:id',
        builder: (context, state) => OrderDetailPage(
          orderId: state.pathParameters['id']!,
          initialTab: state.uri.queryParameters['tab'],
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
