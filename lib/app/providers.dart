import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/date_range.dart';
import '../data/db/app_database.dart';
import '../data/db/demo_seeder.dart';
import '../data/models/category.dart';
import '../data/models/order.dart';
import '../data/models/product.dart';
import '../data/models/sale.dart';
import '../data/models/staff.dart';
import '../data/models/stock_movement.dart';
import '../data/models/store_settings.dart';
import '../data/repositories/backup_repository.dart';
import '../data/repositories/open_order_repository.dart';
import '../data/repositories/product_repository.dart';
import '../data/repositories/report_repository.dart';
import '../data/repositories/sale_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/staff_repository.dart';
import '../data/repositories/stock_repository.dart';

// ---------------------------------------------------------------------------
// Infrastruktur (di-override di main.dart)
// ---------------------------------------------------------------------------

final databaseProvider = Provider<AppDatabase>((ref) => throw UnimplementedError('override di main()'));
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('override di main()'));

// ---------------------------------------------------------------------------
// Repository
// ---------------------------------------------------------------------------

final productRepositoryProvider = Provider((ref) => ProductRepository(ref.watch(databaseProvider).db));
final stockRepositoryProvider = Provider((ref) => StockRepository(ref.watch(databaseProvider).db));
final saleRepositoryProvider = Provider((ref) => SaleRepository(ref.watch(databaseProvider).db));
final staffRepositoryProvider = Provider((ref) => StaffRepository(ref.watch(databaseProvider).db));
final openOrderRepositoryProvider = Provider((ref) => OpenOrderRepository(ref.watch(databaseProvider).db));
final reportRepositoryProvider = Provider((ref) => ReportRepository(ref.watch(databaseProvider).db));
final settingsRepositoryProvider = Provider((ref) => SettingsRepository(ref.watch(prefsProvider)));
final backupRepositoryProvider = Provider((ref) => BackupRepository(ref.watch(databaseProvider).db));
final demoSeederProvider = Provider((ref) => DemoSeeder(ref.watch(databaseProvider).db, ref.watch(prefsProvider)));

// ---------------------------------------------------------------------------
// Versi data: setiap mutasi memanggil bump() → semua query di bawah dimuat ulang.
// Sederhana dan aman untuk skala data kafe.
// ---------------------------------------------------------------------------

class DataVersion extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final dataVersionProvider = NotifierProvider<DataVersion, int>(DataVersion.new);

// ---------------------------------------------------------------------------
// Pengaturan toko
// ---------------------------------------------------------------------------

class SettingsNotifier extends Notifier<StoreSettings> {
  @override
  StoreSettings build() => ref.watch(settingsRepositoryProvider).load();

  Future<void> save(StoreSettings settings) async {
    await ref.read(settingsRepositoryProvider).save(settings);
    state = settings;
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, StoreSettings>(SettingsNotifier.new);

class DemoFlag extends Notifier<bool> {
  @override
  bool build() => ref.watch(demoSeederProvider).isDemoActive;

  Future<void> set(bool value) async {
    await ref.read(prefsProvider).setBool(DemoSeeder.demoActiveKey, value);
    state = value;
  }
}

final demoActiveProvider = NotifierProvider<DemoFlag, bool>(DemoFlag.new);

// ---------------------------------------------------------------------------
// Query
// ---------------------------------------------------------------------------

final categoriesProvider = FutureProvider.autoDispose<List<ProductCategory>>((ref) {
  ref.watch(dataVersionProvider);
  return ref.watch(productRepositoryProvider).categories();
});

final productListProvider = FutureProvider.autoDispose.family<List<Product>, ProductQuery>((ref, query) {
  ref.watch(dataVersionProvider);
  final minStock = ref.watch(settingsProvider.select((s) => s.defaultMinStock));
  return ref.watch(productRepositoryProvider).list(query, defaultMinStock: minStock);
});

final productByIdProvider = FutureProvider.autoDispose.family<Product?, int>((ref, id) {
  ref.watch(dataVersionProvider);
  return ref.watch(productRepositoryProvider).get(id);
});

final lowStockProvider = FutureProvider.autoDispose<List<Product>>((ref) {
  ref.watch(dataVersionProvider);
  final minStock = ref.watch(settingsProvider.select((s) => s.defaultMinStock));
  return ref.watch(productRepositoryProvider).lowStock(defaultMinStock: minStock);
});

final salesListProvider = FutureProvider.autoDispose.family<List<Sale>, SaleQuery>((ref, query) {
  ref.watch(dataVersionProvider);
  return ref.watch(saleRepositoryProvider).list(query);
});

/// Karyawan (semua, aktif dulu).
final staffListProvider = FutureProvider.autoDispose<List<Staff>>((ref) {
  ref.watch(dataVersionProvider);
  return ref.watch(staffRepositoryProvider).list();
});

/// Rekap komisi karyawan per periode laporan.
final commissionProvider = FutureProvider.autoDispose.family<List<StaffCommission>, DayRange>((ref, range) {
  ref.watch(dataVersionProvider);
  return ref.watch(staffRepositoryProvider).commissions(range);
});

/// Antrian (transaksi belum dibayar), urut dari yang paling lama menunggu.
final openOrdersProvider = FutureProvider.autoDispose<List<OpenOrder>>((ref) {
  ref.watch(dataVersionProvider);
  return ref.watch(openOrderRepositoryProvider).list();
});

final saleDetailProvider = FutureProvider.autoDispose.family<Sale?, int>((ref, id) {
  ref.watch(dataVersionProvider);
  return ref.watch(saleRepositoryProvider).get(id);
});

final reportProvider = FutureProvider.autoDispose.family<ReportSummary, DayRange>((ref, range) {
  ref.watch(dataVersionProvider);
  return ref.watch(reportRepositoryProvider).summary(range);
});

final movementsProvider = FutureProvider.autoDispose.family<List<StockMovement>, int?>((ref, productId) {
  ref.watch(dataVersionProvider);
  return ref.watch(stockRepositoryProvider).movements(productId: productId);
});

/// Filter tab Produk — disimpan global agar Beranda bisa membuka
/// tab Produk langsung dengan filter "stok menipis".
class ProductsFilter extends Notifier<ProductQuery> {
  @override
  ProductQuery build() => const ProductQuery();

  void set(ProductQuery q) => state = q;
}

final productsFilterProvider = NotifierProvider<ProductsFilter, ProductQuery>(ProductsFilter.new);

// ---------------------------------------------------------------------------
// Beranda
// ---------------------------------------------------------------------------

class DashboardData {
  const DashboardData({
    required this.today,
    required this.yesterdayRevenue,
    required this.week,
    required this.lowStock,
    required this.lowStockCount,
  });

  final ReportSummary today;
  final int yesterdayRevenue;
  final ReportSummary week;
  final List<Product> lowStock;
  final int lowStockCount;

  /// Persentase perubahan omzet vs kemarin. null bila kemarin Rp0.
  double? get changeVsYesterday =>
      yesterdayRevenue == 0 ? null : (today.revenue - yesterdayRevenue) * 100 / yesterdayRevenue;
}

final dashboardProvider = FutureProvider.autoDispose<DashboardData>((ref) async {
  ref.watch(dataVersionProvider);
  final minStock = ref.watch(settingsProvider.select((s) => s.defaultMinStock));
  final reports = ref.watch(reportRepositoryProvider);
  final products = ref.watch(productRepositoryProvider);
  final now = DateTime.now();

  final today = await reports.summary(ReportPeriod.today.rangeFor(now)!, topLimit: 3);
  final yesterday = await reports.summary(ReportPeriod.yesterday.rangeFor(now)!, topLimit: 0);
  final week = await reports.summary(ReportPeriod.last7.rangeFor(now)!, topLimit: 3);
  final low = await products.lowStock(defaultMinStock: minStock, limit: 5);
  final lowCount = await products.countLowStock(defaultMinStock: minStock);

  return DashboardData(
    today: today,
    yesterdayRevenue: yesterday.revenue,
    week: week,
    lowStock: low,
    lowStockCount: lowCount,
  );
});
