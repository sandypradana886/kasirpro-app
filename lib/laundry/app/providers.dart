import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/date_range.dart';
import '../data/db/app_database.dart';
import '../data/db/demo_seeder.dart';
import '../data/models/customer.dart';
import '../data/models/expense.dart';
import '../data/models/order.dart';
import '../data/models/service.dart';
import '../data/models/store_settings.dart';
import '../data/repositories/backup_repository.dart';
import '../data/repositories/customer_repository.dart';
import '../data/repositories/expense_repository.dart';
import '../data/repositories/order_repository.dart';
import '../data/repositories/report_repository.dart';
import '../data/repositories/service_repository.dart';
import '../data/repositories/settings_repository.dart';

// ---------------------------------------------------------------------------
// Infrastruktur (di-override di main.dart)
// ---------------------------------------------------------------------------

final databaseProvider = Provider<AppDatabase>((ref) => throw UnimplementedError('override di main()'));
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('override di main()'));

// ---------------------------------------------------------------------------
// Repository
// ---------------------------------------------------------------------------

final serviceRepositoryProvider = Provider((ref) => ServiceRepository(ref.watch(databaseProvider).db));
final customerRepositoryProvider = Provider((ref) => CustomerRepository(ref.watch(databaseProvider).db));
final orderRepositoryProvider = Provider((ref) => OrderRepository(ref.watch(databaseProvider).db));
final expenseRepositoryProvider = Provider((ref) => ExpenseRepository(ref.watch(databaseProvider).db));
final reportRepositoryProvider = Provider((ref) => ReportRepository(ref.watch(databaseProvider).db));
final settingsRepositoryProvider = Provider((ref) => SettingsRepository(ref.watch(prefsProvider)));
final backupRepositoryProvider = Provider((ref) => BackupRepository(ref.watch(databaseProvider).db));
final demoSeederProvider = Provider((ref) => DemoSeeder(ref.watch(databaseProvider).db, ref.watch(prefsProvider)));

// ---------------------------------------------------------------------------
// Versi data: setiap mutasi memanggil bump() → semua query di bawah dimuat ulang.
// ---------------------------------------------------------------------------

class DataVersion extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final dataVersionProvider = NotifierProvider<DataVersion, int>(DataVersion.new);

// ---------------------------------------------------------------------------
// Pengaturan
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

/// Filter tab Cucian — global agar Beranda bisa membuka tab Cucian
/// langsung pada filter tertentu (mis. "Terlambat").
class OrdersFilter extends Notifier<OrderFilter> {
  @override
  OrderFilter build() => OrderFilter.active;

  void set(OrderFilter f) => state = f;
}

final ordersFilterProvider = NotifierProvider<OrdersFilter, OrderFilter>(OrdersFilter.new);

// ---------------------------------------------------------------------------
// Query
// ---------------------------------------------------------------------------

final servicesProvider = FutureProvider.autoDispose<List<LaundryService>>((ref) {
  ref.watch(dataVersionProvider);
  return ref.watch(serviceRepositoryProvider).list();
});

final allServicesProvider = FutureProvider.autoDispose<List<LaundryService>>((ref) {
  ref.watch(dataVersionProvider);
  return ref.watch(serviceRepositoryProvider).list(activeOnly: false);
});

final orderListProvider = FutureProvider.autoDispose.family<List<LaundryOrder>, OrderQuery>((ref, q) {
  ref.watch(dataVersionProvider);
  return ref.watch(orderRepositoryProvider).list(q);
});

final orderDetailProvider = FutureProvider.autoDispose.family<LaundryOrder?, int>((ref, id) {
  ref.watch(dataVersionProvider);
  return ref.watch(orderRepositoryProvider).get(id);
});

final orderCountsProvider = FutureProvider.autoDispose<OrderCounts>((ref) {
  ref.watch(dataVersionProvider);
  final days = ref.watch(settingsProvider.select((s) => s.reminderDays));
  return ref.watch(orderRepositoryProvider).counts(reminderDays: days);
});

final customerSearchProvider =
    FutureProvider.autoDispose.family<List<CustomerSummary>, ({String text, bool debtOnly})>((ref, q) {
  ref.watch(dataVersionProvider);
  return ref.watch(customerRepositoryProvider).search(q.text, withDebtOnly: q.debtOnly);
});

final customerSummaryProvider = FutureProvider.autoDispose.family<CustomerSummary?, int>((ref, id) {
  ref.watch(dataVersionProvider);
  return ref.watch(customerRepositoryProvider).summary(id);
});

final reportProvider = FutureProvider.autoDispose.family<ReportSummary, DayRange>((ref, range) {
  ref.watch(dataVersionProvider);
  return ref.watch(reportRepositoryProvider).summary(range);
});

final outstandingProvider = FutureProvider.autoDispose<({int amount, int count})>((ref) {
  ref.watch(dataVersionProvider);
  return ref.watch(reportRepositoryProvider).outstanding();
});

final expensesProvider = FutureProvider.autoDispose.family<List<Expense>, DayRange>((ref, range) {
  ref.watch(dataVersionProvider);
  return ref.watch(expenseRepositoryProvider).list(range);
});

// ---------------------------------------------------------------------------
// Beranda
// ---------------------------------------------------------------------------

class DashboardData {
  const DashboardData({
    required this.counts,
    required this.today,
    required this.week,
    required this.outstanding,
    required this.outstandingCount,
    required this.urgent,
    required this.waiting,
  });

  final OrderCounts counts;
  final ReportSummary today;
  final ReportSummary week;
  final int outstanding;
  final int outstandingCount;

  /// Cucian yang harus segera dikerjakan (terlambat / tenggat terdekat).
  final List<LaundryOrder> urgent;

  /// Cucian siap yang belum diambil (paling lama dulu).
  final List<LaundryOrder> waiting;
}

final dashboardProvider = FutureProvider.autoDispose<DashboardData>((ref) async {
  ref.watch(dataVersionProvider);
  final reminderDays = ref.watch(settingsProvider.select((s) => s.reminderDays));
  final orders = ref.watch(orderRepositoryProvider);
  final reports = ref.watch(reportRepositoryProvider);
  final now = DateTime.now();

  final counts = await orders.counts(reminderDays: reminderDays, now: now);
  final today = await reports.summary(ReportPeriod.today.rangeFor(now)!, topLimit: 0);
  final week = await reports.summary(ReportPeriod.last7.rangeFor(now)!, topLimit: 0);
  final debt = await reports.outstanding();
  final inProgress = await orders.list(const OrderQuery(filter: OrderFilter.active, limit: 60), now: now);
  final urgent = inProgress.where((o) => o.status != OrderStatus.ready).take(5).toList();
  final waiting = await orders.list(const OrderQuery(filter: OrderFilter.ready, limit: 5), now: now);

  return DashboardData(
    counts: counts,
    today: today,
    week: week,
    outstanding: debt.amount,
    outstandingCount: debt.count,
    urgent: urgent,
    waiting: waiting,
  );
});
