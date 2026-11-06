import 'package:flutter/material.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/product.dart';

/// Lembar input jumlah. Untuk kg/liter tersedia pilihan cepat
/// (¼, ½, 1, 2) karena sembako curah sering dijual pecahan.
Future<double?> showQtySheet(BuildContext context, {required Product product, double initial = 1}) {
  return showModalBottomSheet<double>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _QtySheet(product: product, initial: initial <= 0 ? 1 : initial),
  );
}

class _QtySheet extends StatefulWidget {
  const _QtySheet({required this.product, required this.initial});

  final Product product;
  final double initial;

  @override
  State<_QtySheet> createState() => _QtySheetState();
}

class _QtySheetState extends State<_QtySheet> {
  late final TextEditingController _c = TextEditingController(text: qtyText(widget.initial));

  double? get _value => parseQty(_c.text);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  String? get _error {
    final v = _value;
    if (v == null || v <= 0) return 'Masukkan jumlah lebih dari 0';
    if (!widget.product.allowsDecimal && v != v.roundToDouble()) return 'Harus bilangan bulat';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final v = _value;
    final presets = p.allowsDecimal ? const [0.25, 0.5, 1.0, 2.0] : const [1.0, 2.0, 5.0, 10.0];
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(context).bottom + Space.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(p.name, style: context.text.titleLarge),
          Text('${rupiah(p.sellPrice)} / ${p.unit} · stok ${qtyText(p.stock)} ${p.unit}',
              style: TextStyle(color: context.palette.muted)),
          const SizedBox(height: Space.l),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final q in presets)
                ChoiceChip(
                  label: Text('${qtyText(q)} ${p.unit}'),
                  selected: v == q,
                  onSelected: (_) => setState(() => _c.text = qtyText(q)),
                ),
            ],
          ),
          const SizedBox(height: Space.l),
          TextField(
            controller: _c,
            autofocus: true,
            keyboardType: TextInputType.numberWithOptions(decimal: p.allowsDecimal),
            inputFormatters: [QtyInputFormatter(allowDecimal: p.allowsDecimal)],
            style: context.text.headlineSmall,
            decoration: InputDecoration(
              labelText: 'Jumlah',
              suffixText: p.unit,
              errorText: _c.text.isEmpty ? null : _error,
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (_error == null) Navigator.pop(context, _value);
            },
          ),
          const SizedBox(height: Space.m),
          if (v != null && _error == null)
            Text('Subtotal ${rupiah((p.sellPrice * v).round())}',
                textAlign: TextAlign.end, style: context.text.titleMedium),
          const SizedBox(height: Space.l),
          FilledButton(
            onPressed: _error == null ? () => Navigator.pop(context, _value) : null,
            child: const Text('Simpan jumlah'),
          ),
        ],
      ),
    );
  }
}
