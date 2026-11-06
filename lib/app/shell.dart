import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/business/business.dart';
import '../features/pos/cart_controller.dart';

/// Kerangka 5 tab. Tab Kasir menampilkan badge jumlah item di keranjang
/// sehingga transaksi yang tertunda tidak terlupa saat pindah tab.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartLines = ref.watch(cartProvider.select((c) => c.lineCount));
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) {
          HapticFeedback.selectionClick();
          shell.goBranch(i, initialLocation: i == shell.currentIndex);
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard_rounded),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: cartLines > 0,
              label: Text('$cartLines'),
              child: const Icon(Icons.point_of_sale_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: cartLines > 0,
              label: Text('$cartLines'),
              child: const Icon(Icons.point_of_sale_rounded),
            ),
            label: 'Kasir',
          ),
          NavigationDestination(
            icon: Icon(biz.itemsTabIcon),
            selectedIcon: Icon(biz.itemsTabIconActive),
            label: biz.itemsTab,
          ),
          const NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            selectedIcon: Icon(Icons.insights_rounded),
            label: 'Laporan',
          ),
          const NavigationDestination(
            icon: Icon(Icons.menu_rounded),
            selectedIcon: Icon(Icons.menu_open_rounded),
            label: 'Lainnya',
          ),
        ],
      ),
    );
  }
}
