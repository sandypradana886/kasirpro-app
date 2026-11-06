import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/customers/customer_detail_screen.dart';
import '../features/customers/customers_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/expenses/expenses_screen.dart';
import '../features/more/backup_screen.dart';
import '../features/more/more_screen.dart';
import '../features/more/services_screen.dart';
import '../features/more/settings_screen.dart';
import '../features/new_order/new_order_screen.dart';
import '../features/orders/order_detail_screen.dart';
import '../features/orders/order_success_screen.dart';
import '../features/orders/orders_screen.dart';
import '../features/reports/reports_screen.dart';
import 'shell.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

abstract final class Routes {
  static const home = '/';
  static const orders = '/cucian';
  static const customers = '/pelanggan';
  static const reports = '/laporan';
  static const more = '/lainnya';

  /// Terima cucian baru; [customerId] mengisi pelanggan otomatis.
  static String newOrder({int? customerId}) => customerId == null ? '/terima' : '/terima?pelanggan=$customerId';
  static String order(int id) => '/nota/$id';
  static String orderSuccess(int id) => '/nota/$id/berhasil';
  static String customer(int id) => '/pelanggan/$id';
  static const expenses = '/pengeluaran';
  static const services = '/layanan';
  static const settings = '/pengaturan';
  static const backup = '/backup';
}

/// Halaman detail memakai transisi geser + fade ringan.
CustomTransitionPage<void> _page(GoRouterState state, Widget child) => CustomTransitionPage(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      transitionsBuilder: (context, animation, secondary, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(curved),
            child: child,
          ),
        );
      },
    );

int _id(GoRouterState s) => int.tryParse(s.pathParameters['id'] ?? '') ?? -1;

final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: Routes.home,
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: Routes.home, builder: (_, __) => const DashboardScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: Routes.orders, builder: (_, __) => const OrdersScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: Routes.customers, builder: (_, __) => const CustomersScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: Routes.reports, builder: (_, __) => const ReportsScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: Routes.more, builder: (_, __) => const MoreScreen()),
        ]),
      ],
    ),
    // Layar penuh (tanpa bottom nav)
    GoRoute(
      path: '/terima',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(
        s,
        NewOrderScreen(customerId: int.tryParse(s.uri.queryParameters['pelanggan'] ?? '')),
      ),
    ),
    GoRoute(
      path: '/nota/:id',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(s, OrderDetailScreen(orderId: _id(s))),
      routes: [
        GoRoute(
          path: 'berhasil',
          parentNavigatorKey: rootNavigatorKey,
          pageBuilder: (_, s) => CustomTransitionPage(
            key: s.pageKey,
            child: OrderSuccessScreen(orderId: _id(s)),
            transitionsBuilder: (_, a, __, child) => FadeTransition(
              opacity: a,
              child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(a), child: child),
            ),
          ),
        ),
      ],
    ),
    GoRoute(
      path: '/pelanggan/:id',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(s, CustomerDetailScreen(customerId: _id(s))),
    ),
    GoRoute(
      path: Routes.expenses,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(s, const ExpensesScreen()),
    ),
    GoRoute(
      path: Routes.services,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(s, const ServicesScreen()),
    ),
    GoRoute(
      path: Routes.settings,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(s, const SettingsScreen()),
    ),
    GoRoute(
      path: Routes.backup,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(s, const BackupScreen()),
    ),
  ],
);
