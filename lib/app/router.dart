import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/dashboard/dashboard_screen.dart';
import '../features/more/backup_screen.dart';
import '../features/more/categories_screen.dart';
import '../features/more/more_screen.dart';
import '../features/more/settings_screen.dart';
import '../features/pos/pos_screen.dart';
import '../features/pos/sale_success_screen.dart';
import '../features/products/product_detail_screen.dart';
import '../features/products/product_form_screen.dart';
import '../features/products/products_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/sales/sale_detail_screen.dart';
import '../features/sales/sales_history_screen.dart';
import '../features/staff/staff_screen.dart';
import '../features/stock/stock_history_screen.dart';
import 'shell.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

abstract final class Routes {
  static const home = '/';
  static const pos = '/kasir';
  static const products = '/produk';
  static const reports = '/laporan';
  static const more = '/lainnya';

  static const productNew = '/produk/baru';
  static String product(int id) => '/produk/$id';
  static String productEdit(int id) => '/produk/$id/ubah';
  static String saleSuccess(int id) => '/kasir/selesai/$id';
  static const sales = '/transaksi';
  static String sale(int id) => '/transaksi/$id';
  static const stock = '/stok';
  static const settings = '/pengaturan';
  static const categories = '/kategori';
  static const backup = '/backup';
  static const staff = '/karyawan';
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
          GoRoute(path: Routes.pos, builder: (_, __) => const PosScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: Routes.products, builder: (_, __) => const ProductsScreen()),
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
      path: Routes.productNew,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(s, const ProductFormScreen()),
    ),
    GoRoute(
      path: '/produk/:id',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(s, ProductDetailScreen(productId: _id(s))),
      routes: [
        GoRoute(
          path: 'ubah',
          parentNavigatorKey: rootNavigatorKey,
          pageBuilder: (_, s) => _page(s, ProductFormScreen(productId: _id(s))),
        ),
      ],
    ),
    GoRoute(
      path: '/kasir/selesai/:id',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => CustomTransitionPage(
        key: s.pageKey,
        child: SaleSuccessScreen(saleId: _id(s)),
        transitionsBuilder: (_, a, __, child) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(a), child: child),
        ),
      ),
    ),
    GoRoute(
      path: Routes.sales,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(s, const SalesHistoryScreen()),
      routes: [
        GoRoute(
          path: ':id',
          parentNavigatorKey: rootNavigatorKey,
          pageBuilder: (_, s) => _page(s, SaleDetailScreen(saleId: _id(s))),
        ),
      ],
    ),
    GoRoute(
      path: Routes.stock,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(s, const StockHistoryScreen()),
    ),
    GoRoute(
      path: Routes.settings,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(s, const SettingsScreen()),
    ),
    GoRoute(
      path: Routes.categories,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(s, const CategoriesScreen()),
    ),
    GoRoute(
      path: Routes.staff,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(s, const StaffScreen()),
    ),
    GoRoute(
      path: Routes.backup,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (_, s) => _page(s, const BackupScreen()),
    ),
  ],
);
