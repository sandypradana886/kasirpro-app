import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';
import '../../data/repositories/order_repository.dart';
import 'order_tile.dart';

/// Tab Cucian: semua nota, dikelompokkan per status. Default "Semua aktif"
/// diurutkan menurut tenggat sehingga yang paling mendesak selalu di atas.
class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _text = '';

  static const _chips = [
    OrderFilter.active,
    OrderFilter.received,
    OrderFilter.washing,
    OrderFilter.ready,
    OrderFilter.late,
    OrderFilter.unpaid,
    OrderFilter.done,
    OrderFilter.cancelled,
  ];

  @override
  void dispose() {
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(ordersFilterProvider);
    final counts = ref.watch(orderCountsProvider).valueOrNull;
    final query = OrderQuery(filter: _text.isEmpty ? filter : OrderFilter.all, text: _text);
    final orders = ref.watch(orderListProvider(query));
    final now = DateTime.now();
    final palette = context.palette;

    return Scaffold(
      appBar: AppBar(title: const Text('Cucian')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-orders',
        onPressed: () => context.push(Routes.newOrder()),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Terima cucian'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.s),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Cari nota, nama, atau nomor HP',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Hapus pencarian',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          setState(() => _text = '');
                        },
                      ),
              ),
              onChanged: (t) {
                setState(() {});
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 250), () {
                  if (mounted) setState(() => _text = t.trim());
                });
              },
            ),
          ),
          if (_text.isEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Space.page),
                children: [
                  for (final f in _chips)
                    Padding(
                      padding: const EdgeInsets.only(right: Space.s),
                      child: ChoiceChip(
                        selected: filter == f,
                        onSelected: (_) => ref.read(ordersFilterProvider.notifier).set(f),
                        label: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(f.label),
                          if (counts != null && counts.of(f) > 0) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: f == OrderFilter.late
                                    ? palette.danger
                                    : (filter == f ? context.colors.onPrimary : context.colors.primary),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text('${counts.of(f)}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: f == OrderFilter.late
                                        ? Colors.white
                                        : (filter == f ? context.colors.primary : context.colors.onPrimary),
                                  )),
                            ),
                          ],
                        ]),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: orders.when(
              loading: () => const LoadingState(),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(orderListProvider(query))),
              data: (list) {
                if (list.isEmpty) {
                  return EmptyState(
                    icon: _text.isNotEmpty ? Icons.search_off_rounded : Icons.local_laundry_service_outlined,
                    title: _text.isNotEmpty ? 'Tidak ditemukan' : _emptyTitle(filter),
                    message: _text.isNotEmpty
                        ? 'Coba nomor nota, nama, atau 4 digit nomor HP.'
                        : 'Cucian baru masuk lewat tombol "Terima cucian".',
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async => ref.read(dataVersionProvider.notifier).bump(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, 100),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: Space.s),
                    itemBuilder: (_, i) => OrderTile(order: list[i], now: now),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _emptyTitle(OrderFilter f) => switch (f) {
        OrderFilter.active => 'Belum ada cucian aktif',
        OrderFilter.late => 'Tidak ada yang terlambat 👍',
        OrderFilter.unpaid => 'Semua nota sudah lunas',
        OrderFilter.ready => 'Belum ada cucian siap diambil',
        _ => 'Belum ada nota "${f.label}"',
      };
}
