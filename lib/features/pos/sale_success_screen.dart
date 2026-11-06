import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/sale.dart';
import '../../core/print/thermal_printer.dart';
import '../../data/models/store_settings.dart';
import '../../domain/receipt.dart';
import '../sales/receipt_actions.dart';
import '../sales/receipt_view.dart';

/// Layar setelah transaksi berhasil. Kembalian ditampilkan paling besar
/// karena itulah yang dibutuhkan kasir saat itu juga.
class SaleSuccessScreen extends ConsumerStatefulWidget {
  const SaleSuccessScreen({super.key, required this.saleId});
  final int saleId;

  @override
  ConsumerState<SaleSuccessScreen> createState() => _SaleSuccessScreenState();
}

class _SaleSuccessScreenState extends ConsumerState<SaleSuccessScreen> {
  bool _autoPrintDone = false;

  /// Cetak otomatis sekali begitu data transaksi termuat (bila diaktifkan).
  Future<void> _autoPrint(Sale s, StoreSettings store) async {
    if (_autoPrintDone) return;
    _autoPrintDone = true;
    final c = await ThermalPrinter.load();
    if (!c.ready || !c.autoPrint || !mounted) return;
    await printReceipt(context, s, store, quiet: true);
  }

  @override
  Widget build(BuildContext context) {
    final saleId = widget.saleId;
    final sale = ref.watch(saleDetailProvider(saleId));
    final store = ref.watch(settingsProvider);

    // go() mengganti tumpukan halaman sehingga layar ini tertutup.
    void newSale() => context.go(Routes.pos);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
          IconButton(tooltip: 'Tutup', onPressed: newSale, icon: const Icon(Icons.close_rounded)),
        ],
      ),
      body: sale.when(
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(error: e),
        data: (s) {
          if (s == null) return const ErrorState(error: 'Transaksi tidak ditemukan');
          WidgetsBinding.instance.addPostFrameCallback((_) => _autoPrint(s, store));
          final palette = context.palette;
          return ListView(
            padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
            children: [
              Center(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 520),
                  curve: Curves.elasticOut,
                  builder: (_, v, child) => Transform.scale(scale: v, child: child),
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: palette.successSoft,
                    child: Icon(Icons.check_rounded, size: 48, color: palette.success),
                  ),
                ),
              ),
              const SizedBox(height: Space.l),
              Text('Transaksi berhasil', textAlign: TextAlign.center, style: context.text.headlineSmall),
              Text('${s.number} · ${timeText(s.createdAt)}',
                  textAlign: TextAlign.center, style: TextStyle(color: palette.muted)),
              Text(s.info.describe(), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: Space.xl),
              AppCard(
                child: Column(
                  children: [
                    AmountRow(label: 'Total transaksi', value: rupiah(s.total)),
                    AmountRow(label: 'Dibayar (${s.paymentMethod.label})', value: rupiah(s.paidAmount)),
                    if (s.paymentMethod == PaymentMethod.cash) ...[
                      const Divider(height: Space.xl),
                      Row(
                        children: [
                          Text('Kembalian', style: context.text.titleMedium),
                          const Spacer(),
                          Text(rupiah(s.changeAmount),
                              style: context.text.headlineMedium?.copyWith(color: palette.success)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: Space.l),
              ReceiptPaper(text: ReceiptBuilder.build(s, store)),
              const SizedBox(height: Space.l),
              ReceiptActions(sale: s, store: store),
            ],
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.xl, Space.s, Space.xl, Space.l),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, TouchSize.hero)),
            onPressed: newSale,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Transaksi baru'),
          ),
        ),
      ),
    );
  }
}
