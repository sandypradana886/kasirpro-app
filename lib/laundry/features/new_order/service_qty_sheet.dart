import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/service.dart';
import '../../domain/pricing.dart';

/// Hasil lembar jumlah. [remove] = hapus baris dari nota.
class QtyResult {
  const QtyResult({this.line, this.remove = false});
  final DraftLine? line;
  final bool remove;
}

/// Input berat (kg/m²) atau jumlah (pcs/pasang/set) untuk satu layanan,
/// dengan pratinjau harga dan aturan minimal.
Future<QtyResult?> showServiceQtySheet(BuildContext context, {required LaundryService service, DraftLine? existing}) {
  return showModalBottomSheet<QtyResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _QtySheet(service: service, existing: existing),
  );
}

class _QtySheet extends StatefulWidget {
  const _QtySheet({required this.service, this.existing});
  final LaundryService service;
  final DraftLine? existing;

  @override
  State<_QtySheet> createState() => _QtySheetState();
}

class _QtySheetState extends State<_QtySheet> {
  late final bool _decimal = widget.service.unit.decimal;
  late final _qty = TextEditingController(
    text: widget.existing == null ? (_decimal ? '' : '1') : qtyText(widget.existing!.qty),
  );
  late final _note = TextEditingController(text: widget.existing?.note ?? '');

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  double get _value => parseQty(_qty.text) ?? 0;

  void _set(double v) {
    HapticFeedback.selectionClick();
    setState(() => _qty.text = qtyText(v < 0 ? 0 : v));
  }

  void _save() {
    if (_value <= 0) {
      HapticFeedback.heavyImpact();
      return;
    }
    Navigator.pop(
        context, QtyResult(line: DraftLine(service: widget.service, qty: roundQty(_value), note: _note.text.trim())));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.service;
    final palette = context.palette;
    final line = DraftLine(service: s, qty: _value);
    final unit = s.unit.label;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.name, style: context.text.titleLarge),
            Text(
              '${rupiah(s.price)} / $unit · ${s.durationLabel}'
              '${s.minQty > 0 ? ' · minimal ${qtyText(s.minQty)} $unit' : ''}',
              style: TextStyle(color: palette.muted),
            ),
            const SizedBox(height: Space.xl),
            if (_decimal)
              TextField(
                controller: _qty,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: const [QtyInputFormatter(allowDecimal: true)],
                style: context.text.headlineMedium,
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  labelText: s.unit == ServiceUnit.kg ? 'Berat hasil timbang' : 'Luas',
                  suffixText: unit,
                  hintText: '0',
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _save(),
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.filledTonal(
                    iconSize: 28,
                    onPressed: () => _set(_value - 1 < 1 ? 1 : _value - 1),
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  SizedBox(
                    width: 120,
                    child: TextField(
                      controller: _qty,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [QtyInputFormatter(allowDecimal: false)],
                      textAlign: TextAlign.center,
                      style: context.text.headlineMedium,
                      decoration: InputDecoration(
                        suffixText: unit,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  IconButton.filled(
                    iconSize: 28,
                    onPressed: () => _set(_value + 1),
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
            const SizedBox(height: Space.m),
            Wrap(
              spacing: Space.s,
              runSpacing: Space.s,
              alignment: WrapAlignment.center,
              children: [
                for (final v in _decimal ? const [1.0, 2.0, 3.0, 4.0, 5.0, 7.0, 10.0] : const [1.0, 2.0, 3.0, 4.0, 5.0])
                  ChoiceChip(
                    label: Text('${qtyText(v)} $unit'),
                    selected: _value == v,
                    onSelected: (_) => _set(v),
                  ),
              ],
            ),
            const SizedBox(height: Space.l),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(Space.l),
              decoration: BoxDecoration(
                color: line.minimumApplied ? palette.warningSoft : context.colors.surfaceContainer,
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Row(children: [
                Expanded(
                  child: Text(
                    line.minimumApplied
                        ? 'Kena minimal: ditagih ${qtyText(line.chargedQty)} $unit'
                        : (_value > 0
                            ? '${qtyText(_value)} $unit × ${rupiah(s.price)}'
                            : 'Isi ${_decimal ? 'berat' : 'jumlah'} dulu'),
                    style: TextStyle(
                      color: line.minimumApplied ? palette.warning : palette.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                AnimatedAmount(
                  value: _value > 0 ? line.lineTotal : 0,
                  format: rupiah,
                  style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ]),
            ),
            const SizedBox(height: Space.m),
            TextField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Keterangan item (opsional)',
                hintText: 'mis. warna biru, merk Nike, ada noda',
              ),
            ),
            const SizedBox(height: Space.l),
            Row(children: [
              if (widget.existing != null) ...[
                IconButton.outlined(
                  tooltip: 'Hapus dari nota',
                  onPressed: () => Navigator.pop(context, const QtyResult(remove: true)),
                  icon: Icon(Icons.delete_outline_rounded, color: palette.danger),
                ),
                const SizedBox(width: Space.s),
              ],
              Expanded(
                child: FilledButton(
                  onPressed: _value > 0 ? _save : null,
                  child: Text(widget.existing == null ? 'Tambahkan' : 'Simpan perubahan'),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
