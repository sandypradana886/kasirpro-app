import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/business/business.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../app/providers.dart';
import '../../core/widgets/common.dart';
import '../../data/models/staff.dart';
import '../../domain/cart.dart';
import '../../domain/discount.dart';
import 'cart_controller.dart';
import 'discount_sheet.dart';

/// Ubah jumlah, harga manual, diskon, pengerja, dan catatan satu item.
/// Harga di bawah modal tetap diizinkan (mis. obral), tetapi diberi peringatan.
Future<void> showLineEditSheet(BuildContext context, CartLine line) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _LineEditSheet(line: line),
  );
}

class _LineEditSheet extends ConsumerStatefulWidget {
  const _LineEditSheet({required this.line});
  final CartLine line;

  @override
  ConsumerState<_LineEditSheet> createState() => _LineEditSheetState();
}

class _LineEditSheetState extends ConsumerState<_LineEditSheet> {
  late final _qty = TextEditingController(text: qtyText(widget.line.qty));
  late final _price = TextEditingController(text: thousands(widget.line.unitPrice));
  late final _note = TextEditingController(text: widget.line.note ?? '');
  late Discount _discount = widget.line.discount;
  late int? _staffId = widget.line.staffId;
  String? _error;

  @override
  void dispose() {
    _qty.dispose();
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  /// Menambah/menghapus catatan cepat ke kolom catatan (dipisah koma).
  void _toggleQuick(String q) {
    final parts = _note.text.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
    final i = parts.indexWhere((x) => x.toLowerCase() == q.toLowerCase());
    if (i >= 0) {
      parts.removeAt(i);
    } else {
      parts.add(q);
    }
    setState(() => _note.text = parts.join(', '));
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.line.product;
    final qty = parseQty(_qty.text) ?? 0;
    final price = parseMoney(_price.text);
    final preview = widget.line.copyWith(qty: qty <= 0 ? 0 : qty, unitPrice: price, discount: _discount);
    final palette = context.palette;
    final staff = (ref.watch(staffListProvider).valueOrNull ?? const <Staff>[])
        .where((st) => st.isActive || st.id == widget.line.staffId)
        .toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(context).bottom + Space.xl),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ProductAvatar(name: product.name, color: product.categoryColor, imagePath: product.imagePath),
                const SizedBox(width: Space.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(product.name, style: context.text.titleMedium),
                      Text('Harga normal ${rupiah(product.sellPrice)} · modal ${rupiah(product.costPrice)}',
                          style: TextStyle(color: palette.muted, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.xl),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _qty,
                    keyboardType: TextInputType.numberWithOptions(decimal: product.allowsDecimal),
                    inputFormatters: [QtyInputFormatter(allowDecimal: product.allowsDecimal)],
                    decoration: InputDecoration(labelText: 'Jumlah', suffixText: product.unit),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: Space.m),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _price,
                    keyboardType: TextInputType.number,
                    inputFormatters: const [ThousandsInputFormatter()],
                    decoration: InputDecoration(
                      labelText: 'Harga satuan',
                      prefixText: 'Rp ',
                      suffixIcon: price != product.sellPrice
                          ? IconButton(
                              tooltip: 'Kembalikan harga normal',
                              icon: const Icon(Icons.restart_alt_rounded),
                              onPressed: () => setState(() => _price.text = thousands(product.sellPrice)),
                            )
                          : null,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            if (price > 0 && price < product.costPrice) ...[
              const SizedBox(height: Space.s),
              Row(children: [
                Icon(Icons.warning_amber_rounded, size: 18, color: palette.warning),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                      'Harga di bawah modal — transaksi ini rugi ${rupiah(product.costPrice - price)}/${product.unit}.',
                      style: TextStyle(color: palette.warning, fontSize: 13, fontWeight: FontWeight.w600)),
                ),
              ]),
            ],
            if (biz.hasStaff) ...[
              const SizedBox(height: Space.l),
              Text('Dikerjakan oleh', style: context.text.titleSmall),
              const SizedBox(height: Space.s),
              if (staff.isEmpty)
                Text('Belum ada ${biz.staffLower}. Tambahkan lewat Lainnya → ${biz.staffTitle} & komisi.',
                    style: TextStyle(color: palette.muted, fontSize: 13))
              else
                Wrap(
                  spacing: Space.s,
                  runSpacing: Space.xs,
                  children: [
                    ChoiceChip(
                      label: const Text('Tidak ada'),
                      selected: _staffId == null,
                      onSelected: (_) => setState(() => _staffId = null),
                    ),
                    for (final st in staff)
                      ChoiceChip(
                        label:
                            Text(st.commissionPercent > 0 ? '${st.name} · ${qtyText(st.commissionPercent)}%' : st.name),
                        selected: _staffId == st.id,
                        onSelected: (_) => setState(() => _staffId = st.id),
                      ),
                  ],
                ),
            ],
            const SizedBox(height: Space.l),
            TextField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Catatan',
                hintText: biz.notePlaceholder,
                prefixIcon: const Icon(Icons.sticky_note_2_outlined),
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (biz.quickNotes.isNotEmpty) ...[
              const SizedBox(height: Space.s),
              Wrap(
                spacing: Space.s,
                runSpacing: Space.xs,
                children: [
                  for (final q in biz.quickNotes)
                    FilterChip(
                      label: Text(q),
                      selected: _note.text.toLowerCase().split(',').map((x) => x.trim()).contains(q.toLowerCase()),
                      onSelected: (_) => _toggleQuick(q),
                    ),
                ],
              ),
            ],
            const SizedBox(height: Space.s),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.sell_outlined),
              title: const Text('Diskon item'),
              subtitle: Text(_discount.isNone ? 'Tidak ada' : _discount.describe()),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final d = await showDiscountSheet(context,
                    title: 'Diskon ${product.name}', base: preview.gross, initial: _discount);
                if (d != null) setState(() => _discount = d);
              },
            ),
            const Divider(),
            const SizedBox(height: Space.s),
            AmountRow(label: 'Subtotal item', value: rupiah(preview.net), emphasize: true),
            if (_error != null) ...[
              const SizedBox(height: Space.s),
              Text(_error!, style: TextStyle(color: palette.danger, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: Space.l),
            Row(
              children: [
                IconButton.outlined(
                  tooltip: 'Hapus dari keranjang',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(TouchSize.primary, TouchSize.primary),
                    foregroundColor: palette.danger,
                  ),
                  onPressed: () {
                    ref.read(cartProvider.notifier).remove(product.id!);
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
                const SizedBox(width: Space.m),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      final cart = ref.read(cartProvider.notifier);
                      final err = cart.updateLine(product.id!,
                          qty: qty, unitPrice: price, discount: _discount, note: _note.text);
                      if (err == null && _staffId != widget.line.staffId) {
                        cart.setLineStaff(product.id!, staff.where((st) => st.id == _staffId).firstOrNull);
                      }
                      if (err != null) {
                        setState(() => _error = err);
                      } else {
                        Navigator.pop(context);
                      }
                    },
                    child: const Text('Simpan perubahan'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
