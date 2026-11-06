import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/order_widgets.dart';
import '../../data/models/order.dart';
import '../../data/repositories/order_repository.dart';
import '../../domain/payment_calc.dart';

/// Pilihan cara bayar di lembar pembayaran.
enum PayOption {
  later('Bayar nanti', Icons.schedule_rounded),
  partial('DP', Icons.pie_chart_outline_rounded),
  full('Lunas', Icons.check_circle_outline_rounded);

  const PayOption(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Situasi pembayaran.
enum PaySheetMode {
  /// Saat menerima cucian: bayar nanti / DP / lunas.
  intake,

  /// Tambah pembayaran dari detail nota: lunasi / sebagian.
  payment,

  /// Saat cucian diambil: lunasi / sebagian / bayar nanti (piutang).
  pickup,
}

class PaySheetResult {
  const PaySheetResult({this.payment, this.allowDebt = false});

  /// null = tidak ada uang diterima sekarang.
  final PaymentInput? payment;

  /// Pickup: pelanggan membawa cucian dengan sisa tagihan (piutang).
  final bool allowDebt;
}

Future<PaySheetResult?> showPaySheet(
  BuildContext context, {
  required PaySheetMode mode,
  required int total,
  required int remaining,
  String? subtitle,
}) {
  return showModalBottomSheet<PaySheetResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (_) => _PaySheet(mode: mode, total: total, remaining: remaining, subtitle: subtitle),
  );
}

class _PaySheet extends StatefulWidget {
  const _PaySheet({required this.mode, required this.total, required this.remaining, this.subtitle});

  final PaySheetMode mode;
  final int total;
  final int remaining;
  final String? subtitle;

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  late PayOption _option = widget.mode == PaySheetMode.intake ? PayOption.later : PayOption.full;
  PaymentMethod _method = PaymentMethod.cash;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  List<PayOption> get _options => switch (widget.mode) {
        PaySheetMode.intake => PayOption.values,
        PaySheetMode.payment => const [PayOption.partial, PayOption.full],
        PaySheetMode.pickup => const [PayOption.later, PayOption.partial, PayOption.full],
      };

  String _optionLabel(PayOption o) => switch ((widget.mode, o)) {
        (PaySheetMode.intake, PayOption.partial) => 'DP',
        (PaySheetMode.intake, PayOption.full) => 'Lunas',
        (PaySheetMode.pickup, PayOption.later) => 'Bayar nanti',
        (_, PayOption.partial) => 'Sebagian',
        (_, PayOption.full) => 'Lunasi',
        _ => o.label,
      };

  bool get _cashFull => _option == PayOption.full && _method == PaymentMethod.cash;

  void _submit() {
    final typed = parseMoney(_amount.text);
    final remaining = widget.remaining;
    PaymentInput? payment;
    switch (_option) {
      case PayOption.later:
        payment = null;
      case PayOption.partial:
        if (typed <= 0) return _fail('Isi nominal yang dibayar.');
        if (typed >= remaining) {
          return _fail('Nominal sama dengan / melebihi sisa. Pilih "${_optionLabel(PayOption.full)}".');
        }
        payment = PaymentInput(amount: typed, method: _method, note: _note.text.trim());
      case PayOption.full:
        if (_cashFull && typed > 0 && typed < remaining) {
          return _fail('Uang diterima kurang ${rupiah(remaining - typed)}.');
        }
        payment = PaymentInput(amount: remaining, method: _method, note: _note.text.trim());
    }
    HapticFeedback.mediumImpact();
    Navigator.pop(
      context,
      PaySheetResult(payment: payment, allowDebt: widget.mode == PaySheetMode.pickup && _option != PayOption.full),
    );
  }

  void _fail(String msg) {
    HapticFeedback.heavyImpact();
    setState(() => _error = msg);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final remaining = widget.remaining;
    final typed = parseMoney(_amount.text);
    final paidBefore = widget.total - remaining;

    final submitLabel = switch (widget.mode) {
      PaySheetMode.intake => 'Simpan nota',
      PaySheetMode.payment => 'Simpan pembayaran',
      PaySheetMode.pickup => 'Serahkan cucian',
    };

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(paidBefore > 0 ? 'Sisa tagihan' : 'Total tagihan',
                style: TextStyle(color: palette.muted, fontWeight: FontWeight.w600)),
            Text(rupiah(remaining), style: context.text.displaySmall?.copyWith(fontSize: 36)),
            if (paidBefore > 0)
              Text('Total ${rupiah(widget.total)} · sudah dibayar ${rupiah(paidBefore)}',
                  style: TextStyle(color: palette.muted))
            else if (widget.subtitle != null)
              Text(widget.subtitle!, style: TextStyle(color: palette.muted)),
            const SizedBox(height: Space.l),
            SegmentedButton<PayOption>(
              showSelectedIcon: false,
              segments: [
                for (final o in _options)
                  ButtonSegment(value: o, label: Text(_optionLabel(o)), icon: Icon(o.icon, size: 18)),
              ],
              selected: {_option},
              onSelectionChanged: (v) => setState(() {
                _option = v.first;
                _amount.clear();
                _error = null;
              }),
            ),
            const SizedBox(height: Space.l),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _option == PayOption.later ? _laterInfo(context) : _payFields(context, typed),
            ),
            if (_error != null) ...[
              const SizedBox(height: Space.m),
              Text(_error!, style: TextStyle(color: palette.danger, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: Space.l),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, TouchSize.hero + 4)),
              onPressed: _submit,
              icon: const Icon(Icons.check_circle_rounded),
              label: Text(submitLabel),
            ),
          ],
        ),
      ),
    );
  }

  Widget _laterInfo(BuildContext context) {
    final palette = context.palette;
    final text = widget.mode == PaySheetMode.pickup
        ? 'Cucian diserahkan dan sisa ${rupiah(widget.remaining)} dicatat sebagai piutang. '
            'Tagihan tetap muncul di filter "Belum lunas" dan di halaman pelanggan.'
        : 'Pelanggan membayar saat mengambil cucian. Nota tercatat "Belum bayar".';
    return Container(
      padding: const EdgeInsets.all(Space.l),
      decoration: BoxDecoration(color: palette.warningSoft, borderRadius: BorderRadius.circular(Radii.md)),
      child: Row(children: [
        Icon(Icons.info_outline_rounded, color: palette.warning),
        const SizedBox(width: Space.m),
        Expanded(child: Text(text, style: TextStyle(color: palette.warning, fontSize: 13.5))),
      ]),
    );
  }

  Widget _payFields(BuildContext context, int typed) {
    final palette = context.palette;
    final remaining = widget.remaining;
    final partial = _option == PayOption.partial;
    final quick = partial ? PaymentCalc.dpOptions(remaining) : PaymentCalc.quickCashOptions(remaining);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (final m in PaymentMethod.values) ...[
              if (m != PaymentMethod.values.first) const SizedBox(width: Space.s),
              Expanded(
                child: _MethodButton(
                  method: m,
                  selected: m == _method,
                  onTap: () => setState(() {
                    _method = m;
                    _error = null;
                  }),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: Space.l),
        if (partial || _cashFull) ...[
          TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            inputFormatters: const [ThousandsInputFormatter()],
            style: context.text.headlineSmall,
            decoration: InputDecoration(
              labelText:
                  partial ? (widget.mode == PaySheetMode.intake ? 'Nominal DP' : 'Nominal dibayar') : 'Uang diterima',
              prefixText: 'Rp ',
              helperText: _cashFull ? 'Kosongkan bila uang pas' : null,
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
          const SizedBox(height: Space.m),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final (i, v) in quick.indexed)
                ActionChip(
                  label: Text(!partial && i == 0 ? 'Uang pas' : rupiah(v)),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _amount.text = thousands(v);
                      _error = null;
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: Space.l),
        ],
        if (_cashFull && typed > 0)
          _ResultBox(
            label: typed < remaining ? 'Kurang' : 'Kembalian',
            amount: typed < remaining ? remaining - typed : PaymentCalc.change(typed, remaining),
            tone: typed < remaining ? Tone.danger : Tone.success,
          )
        else if (partial && typed > 0 && typed < remaining)
          _ResultBox(label: 'Sisa setelah bayar', amount: remaining - typed, tone: Tone.warning)
        else if (_method != PaymentMethod.cash)
          Container(
            padding: const EdgeInsets.all(Space.m),
            decoration: BoxDecoration(color: palette.infoSoft, borderRadius: BorderRadius.circular(Radii.md)),
            child: Text(
              'Pastikan dana sudah masuk lewat ${_method.label}. Aplikasi hanya mencatat, tidak memeriksa saldo.',
              style: TextStyle(color: palette.info, fontSize: 13),
            ),
          ),
      ],
    );
  }
}

class _MethodButton extends StatelessWidget {
  const _MethodButton({required this.method, required this.selected, required this.onTap});

  final PaymentMethod method;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: selected ? context.colors.primaryContainer : context.colors.surface,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: selected ? context.colors.primary : context.palette.line, width: selected ? 2 : 1),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.md),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.m),
            child: Column(children: [
              Icon(methodIcon(method), color: selected ? context.colors.onPrimaryContainer : context.palette.muted),
              const SizedBox(height: 4),
              Text(method.label,
                  style: TextStyle(
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? context.colors.onPrimaryContainer : null,
                  )),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ResultBox extends StatelessWidget {
  const _ResultBox({required this.label, required this.amount, required this.tone});

  final String label;
  final int amount;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (bg, fg) = switch (tone) {
      Tone.success => (p.successSoft, p.success),
      Tone.danger => (p.dangerSoft, p.danger),
      Tone.warning => (p.warningSoft, p.warning),
      _ => (context.colors.surfaceContainer, p.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.m + 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.md)),
      child: Row(children: [
        Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 16)),
        const Spacer(),
        AnimatedAmount(
            value: amount, format: rupiah, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 24)),
      ]),
    );
  }
}
