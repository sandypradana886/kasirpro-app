import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'providers.dart';

/// Kerangka 5 tab. Tab Cucian menampilkan badge jumlah cucian siap diambil
/// agar tidak ada yang terlupa dikabari.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(orderCountsProvider).valueOrNull;
    final late = counts?.late ?? 0;
    final badge = late > 0 ? late : (counts?.ready ?? 0);

    Widget ordersIcon(IconData icon) => Badge(
          isLabelVisible: badge > 0,
          backgroundColor: late > 0 ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary,
          label: Text('$badge'),
          child: Icon(icon),
        );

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
            icon: ordersIcon(Icons.local_laundry_service_outlined),
            selectedIcon: ordersIcon(Icons.local_laundry_service_rounded),
            label: 'Cucian',
          ),
          const NavigationDestination(
            icon: Icon(Icons.people_alt_outlined),
            selectedIcon: Icon(Icons.people_alt_rounded),
            label: 'Pelanggan',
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
