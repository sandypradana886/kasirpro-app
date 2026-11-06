import 'package:flutter/material.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../domain/discount.dart';

/// Input diskon nominal / persen. Mengembalikan Discount.none() bila dihapus.
Future<Discount?> showDiscountSheet(
  BuildContext context, {
  required String title,
  required int base,
  required Discount initial,
}) {
  return showModalBottomSheet<Discount>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _DiscountSheet(title: title, base: base, initial: initial),
  );
}

class _DiscountSheet extends StatefulWidget {
  const _DiscountSheet({required this.title, required this.base, required this.initial});

  final String title;
  final int base;
  final Discount initial;

  @override
  State<_DiscountSheet> createState() => _DiscountSheetState();
}

class _DiscountSheetState extends State<_DiscountSheet> {
  late DiscountType _type = widget.initial.type;
  late final TextEditingController _c = TextEditingController(
    text: widget.initial.isNone
        ? ''
        : (widget.initial.type == DiscountType.nominal ? thousands(widget.initial.value) : '${widget.initial.value}'),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  int get _value => parseMoney(_c.text);

  Discount get _discount => _type == DiscountType.percent ? Discount.percent(_value) : Discount.nominal(_value);

  String? get _error {
    if (_c.text.isEmpty) return null;
    if (_type == DiscountType.percent && _value > 100) return 'Maksimal 100%';
    if (_type == DiscountType.nominal && _value > widget.base) return 'Melebihi ${rupiah(widget.base)}';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final amount = _discount.amountFor(widget.base);
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(context).bottom + Space.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: context.text.titleLarge),
          Text('Dari ${rupiah(widget.base)}', style: TextStyle(color: context.palette.muted)),
          const SizedBox(height: Space.l),
          SegmentedButton<DiscountType>(
            segments: const [
              ButtonSegment(value: DiscountType.nominal, label: Text('Rupiah (Rp)')),
              ButtonSegment(value: DiscountType.percent, label: Text('Persen (%)')),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() {
              _type = s.first;
              _c.clear();
            }),
          ),
          const SizedBox(height: Space.l),
          TextField(
            controller: _c,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              if (_type == DiscountType.nominal)
                const ThousandsInputFormatter()
              else
                const ThousandsInputFormatter(maxDigits: 3),
            ],
            style: context.text.headlineSmall,
            decoration: InputDecoration(
              prefixText: _type == DiscountType.nominal ? 'Rp ' : null,
              suffixText: _type == DiscountType.percent ? '%' : null,
              labelText: 'Besar diskon',
              errorText: _error,
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (_type == DiscountType.percent) ...[
            const SizedBox(height: Space.m),
            Wrap(spacing: Space.s, children: [
              for (final pct in const [5, 10, 15, 20])
                ActionChip(label: Text('$pct%'), onPressed: () => setState(() => _c.text = '$pct')),
            ]),
          ],
          const SizedBox(height: Space.m),
          AmountRowLite(label: 'Potongan', value: '-${rupiah(amount)}'),
          AmountRowLite(label: 'Setelah diskon', value: rupiah(widget.base - amount), bold: true),
          const SizedBox(height: Space.l),
          Row(
            children: [
              if (!widget.initial.isNone) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, const Discount.none()),
                    child: const Text('Hapus diskon'),
                  ),
                ),
                const SizedBox(width: Space.m),
              ],
              Expanded(
                child: FilledButton(
                  onPressed: _error == null ? () => Navigator.pop(context, _discount) : null,
                  child: const Text('Terapkan'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class AmountRowLite extends StatelessWidget {
  const AmountRowLite({super.key, required this.label, required this.value, this.bold = false});
  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: bold ? 17 : 15, fontWeight: bold ? FontWeight.w800 : FontWeight.w500);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Expanded(child: Text(label, style: style.copyWith(color: bold ? null : context.palette.muted))),
        Text(value, style: style),
      ]),
    );
  }
}
