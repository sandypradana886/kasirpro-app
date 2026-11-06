import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/units.dart';
import '../../data/models/product.dart';
import '../../data/models/stock_movement.dart';

class MovementTile extends StatelessWidget {
  const MovementTile({super.key, required this.movement, this.showProduct = false});

  final StockMovement movement;
  final bool showProduct;

  @override
  Widget build(BuildContext context) {
    final m = movement;
    final palette = context.palette;
    final up = m.qtyChange > 0;
    final icon = switch (m.type) {
      MovementType.sale => Icons.shopping_bag_outlined,
      MovementType.inbound => Icons.move_to_inbox_rounded,
      MovementType.outbound => Icons.outbox_rounded,
      MovementType.opname => Icons.fact_check_outlined,
      MovementType.voidSale => Icons.undo_rounded,
      MovementType.initial => Icons.flag_outlined,
    };
    final color = up ? palette.success : palette.danger;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: up ? palette.successSoft : palette.dangerSoft,
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(showProduct ? m.productName : m.type.label, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          if (showProduct) m.type.label,
          dateTimeText(m.createdAt),
          if (m.note != null && m.note!.isNotEmpty) m.note!,
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('${up ? '+' : ''}${qtyText(m.qtyChange)}',
              style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 15)),
          Text('sisa ${qtyText(m.stockAfter)}', style: TextStyle(color: palette.muted, fontSize: 12)),
        ],
      ),
    );
  }
}

/// Lembar penyesuaian stok: barang masuk, barang keluar, atau stok opname.
Future<bool> showStockAdjustSheet(BuildContext context, Product product) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _StockAdjustSheet(product: product),
  );
  return result ?? false;
}

class _StockAdjustSheet extends ConsumerStatefulWidget {
  const _StockAdjustSheet({required this.product});
  final Product product;

  @override
  ConsumerState<_StockAdjustSheet> createState() => _StockAdjustSheetState();
}

class _StockAdjustSheetState extends ConsumerState<_StockAdjustSheet> {
  StockAdjustMode _mode = StockAdjustMode.inbound;
  final _qty = TextEditingController();
  final _reason = TextEditingController(text: 'Belanja stok');
  String? _error;
  bool _saving = false;

  static const _reasons = {
    StockAdjustMode.inbound: ['Belanja stok', 'Kiriman supplier', 'Produksi sendiri'],
    StockAdjustMode.outbound: ['Rusak / kedaluwarsa', 'Dipakai sendiri', 'Hilang', 'Retur ke pemasok'],
    StockAdjustMode.opname: ['Hitung ulang stok', 'Koreksi salah input'],
  };

  @override
  void dispose() {
    _qty.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final qty = parseQty(_qty.text);
    if (qty == null) {
      setState(() => _error = 'Isi jumlahnya dulu.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(stockRepositoryProvider).adjust(
            productId: widget.product.id!,
            mode: _mode,
            qty: qty,
            reason: _reason.text,
            allowNegative: ref.read(settingsProvider).allowNegativeStock,
          );
      ref.read(dataVersionProvider.notifier).bump();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final decimal = Units.allowsDecimal(p.unit);
    final qty = parseQty(_qty.text);
    final after = qty == null
        ? null
        : roundQty(switch (_mode) {
            StockAdjustMode.inbound => p.stock + qty,
            StockAdjustMode.outbound => p.stock - qty,
            StockAdjustMode.opname => qty,
          });
    final palette = context.palette;

    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(context).bottom + Space.xl),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Sesuaikan stok', style: context.text.titleLarge),
            Text('${p.name} · stok sekarang ${qtyText(p.stock)} ${p.unit}', style: TextStyle(color: palette.muted)),
            const SizedBox(height: Space.l),
            SegmentedButton<StockAdjustMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: StockAdjustMode.inbound, label: Text('Masuk'), icon: Icon(Icons.add_rounded)),
                ButtonSegment(value: StockAdjustMode.outbound, label: Text('Keluar'), icon: Icon(Icons.remove_rounded)),
                ButtonSegment(
                    value: StockAdjustMode.opname, label: Text('Opname'), icon: Icon(Icons.fact_check_outlined)),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() {
                _mode = s.first;
                _reason.text = _reasons[_mode]!.first;
                _error = null;
              }),
            ),
            const SizedBox(height: Space.s),
            Text(
              switch (_mode) {
                StockAdjustMode.inbound => 'Tambah stok saat barang datang.',
                StockAdjustMode.outbound => 'Kurangi stok yang keluar bukan karena dijual.',
                StockAdjustMode.opname => 'Isi jumlah hasil hitung fisik. Stok akan diganti dengan angka ini.',
              },
              style: TextStyle(color: palette.muted, fontSize: 13),
            ),
            const SizedBox(height: Space.l),
            TextField(
              controller: _qty,
              autofocus: true,
              keyboardType: TextInputType.numberWithOptions(decimal: decimal),
              inputFormatters: [QtyInputFormatter(allowDecimal: decimal)],
              style: context.text.headlineSmall,
              decoration: InputDecoration(
                labelText: _mode == StockAdjustMode.opname ? 'Jumlah stok fisik' : 'Jumlah',
                suffixText: p.unit,
              ),
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: Space.m),
            TextField(
              controller: _reason,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Alasan / keterangan *'),
            ),
            const SizedBox(height: Space.s),
            Wrap(spacing: Space.s, runSpacing: Space.s, children: [
              for (final r in _reasons[_mode]!)
                ActionChip(label: Text(r), onPressed: () => setState(() => _reason.text = r)),
            ]),
            if (after != null) ...[
              const SizedBox(height: Space.l),
              Container(
                padding: const EdgeInsets.all(Space.m),
                decoration: BoxDecoration(
                  color: after < 0 ? palette.dangerSoft : context.colors.surfaceContainer,
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                child: Row(children: [
                  Text('${qtyText(p.stock)} → ', style: const TextStyle(fontSize: 16)),
                  Text('${qtyText(after)} ${p.unit}',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800, color: after < 0 ? palette.danger : null)),
                ]),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: Space.s),
              Text(_error!, style: TextStyle(color: palette.danger, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: Space.l),
            FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Menyimpan…' : 'Simpan')),
          ],
        ),
      ),
    );
  }
}
