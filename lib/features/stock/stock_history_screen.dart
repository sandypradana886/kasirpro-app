import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/widgets/common.dart';
import 'stock_widgets.dart';

/// Riwayat semua barang masuk/keluar (300 catatan terakhir).
class StockHistoryScreen extends ConsumerWidget {
  const StockHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movements = ref.watch(movementsProvider(null));
    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat stok')),
      body: movements.when(
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(movementsProvider(null))),
        data: (list) => list.isEmpty
            ? const EmptyState(
                icon: Icons.swap_vert_rounded,
                title: 'Belum ada pergerakan stok',
                message: 'Penjualan, barang masuk, dan penyesuaian stok akan tercatat di sini.',
              )
            : ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, __) => const Divider(indent: 72),
                itemBuilder: (_, i) => MovementTile(movement: list[i], showProduct: true),
              ),
      ),
    );
  }
}
