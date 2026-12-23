import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/sale.dart';
import '../../domain/payment_calc.dart';
import 'cart_controller.dart';
import 'cart_sheet.dart';

/// Lembar pembayaran = langkah konfirmasi terakhir.
/// Menampilkan total, metode, uang diterima, dan kembalian sebelum
/// transaksi disimpan.
Future<void> showPaymentSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _PaymentSheet(),
  );
}

class _PaymentSheet extends ConsumerStatefulWidget {
  const _PaymentSheet();

  @override
  ConsumerState<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends ConsumerState<_PaymentSheet> {
  PaymentMethod _method = PaymentMethod.cash;
  final _cash = TextEditingController();
  final _note = TextEditingController();
  bool _showNote = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _cash.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final cart = ref.read(cartProvider);
    final cashReceived = parseMoney(_cash.text);
    if (!PaymentCalc.isSufficient(_method, cart.total, cashReceived)) {
      HapticFeedback.heavyImpact();
      setState(
          () => _error = 'Uang diterima kurang ${rupiah(PaymentCalc.shortage(_method, cart.total, cashReceived))}.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final router = GoRouter.of(context);
    final navigator = Navigator.of(context);
    try {
      final saleId = await ref.read(saleRepositoryProvider).checkout(
            cart: cart,
            method: _method,
            cashReceived: cashReceived,
            allowNegativeStock: ref.read(settingsProvider).allowNegativeStock,
            note: _note.text,
          );
      HapticFeedback.mediumImpact();
      ref.read(cartProvider.notifier).clear();
      ref.read(dataVersionProvider.notifier).bump();
      navigator.pop();
      router.push(Routes.saleSuccess(saleId));
    } catch (e) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() {
        _saving = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final total = cart.total;
    final cashReceived = parseMoney(_cash.text);
    final isCash = _method == PaymentMethod.cash;
    final change = PaymentCalc.change(_method, total, cashReceived);
    final shortage = PaymentCalc.shortage(_method, total, cashReceived);
    final palette = context.palette;
    final enough = !isCash || (cashReceived > 0 && shortage == 0);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Total bayar', style: TextStyle(color: palette.muted, fontWeight: FontWeight.w600)),
            Text(rupiah(total), style: context.text.displaySmall?.copyWith(fontSize: 38)),
            Text(
              '${cart.lineCount} item · ${qtyText(cart.totalQty)} qty'
              '${cart.totalDiscount > 0 ? ' · hemat ${rupiah(cart.totalDiscount)}' : ''}'
              '${cart.serviceAmount > 0 ? ' · layanan ${rupiah(cart.serviceAmount)}' : ''}'
              '${cart.taxAmount > 0 ? ' · pajak ${rupiah(cart.taxAmount)}' : ''}',
              style: TextStyle(color: palette.muted),
            ),
            const SizedBox(height: Space.s),
            Align(
              alignment: Alignment.centerLeft,
              child: ActionChip(
                avatar: const Icon(Icons.smartphone_rounded),
                label: Text(cart.info.describe()),
                onPressed: () => editOrderInfo(context, ref),
              ),
            ),
            const SizedBox(height: Space.xl),
            Text('Metode pembayaran', style: context.text.titleSmall),
            const SizedBox(height: Space.s),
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
            const SizedBox(height: Space.xl),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: isCash
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _cash,
                          autofocus: true,
                          keyboardType: TextInputType.number,
                          inputFormatters: const [ThousandsInputFormatter()],
                          style: context.text.headlineSmall,
                          decoration: const InputDecoration(labelText: 'Uang diterima', prefixText: 'Rp '),
                          onChanged: (_) => setState(() => _error = null),
                        ),
                        const SizedBox(height: Space.m),
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(minimumSize: const Size(0, TouchSize.primary)),
                          onPressed: _saving || cart.isEmpty
                              ? null
                              : () {
                                  _cash.text = thousands(total);
                                  _submit();
                                },
                          icon: const Icon(Icons.bolt_rounded),
                          label: const Text('Uang pas, langsung selesai'),
                        ),
                        const SizedBox(height: Space.s),
                        Wrap(
                          spacing: Space.s,
                          runSpacing: Space.s,
                          children: [
                            for (final v in PaymentCalc.quickCashOptions(total).skip(1))
                              ActionChip(
                                label: Text(rupiah(v)),
                                onPressed: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _cash.text = thousands(v);
                                    _error = null;
                                  });
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: Space.l),
                        _ChangeBox(
                          label: cashReceived == 0 ? 'Kembalian' : (shortage > 0 ? 'Kurang' : 'Kembalian'),
                          amount: shortage > 0 && cashReceived > 0 ? shortage : change,
                          tone: cashReceived == 0 ? Tone.neutral : (shortage > 0 ? Tone.danger : Tone.success),
                        ),
                      ],
                    )
                  : Container(
                      padding: const EdgeInsets.all(Space.l),
                      decoration: BoxDecoration(
                        color: palette.infoSoft,
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline_rounded, color: palette.info),
                          const SizedBox(width: Space.m),
                          Expanded(
                            child: Text(
                              'Pastikan dana ${rupiah(total)} sudah masuk lewat ${_method.label}. '
                              'Aplikasi hanya mencatat metode pembayaran, tidak memeriksa saldo.',
                              style: TextStyle(color: palette.info, fontSize: 13.5),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: Space.m),
            if (_showNote)
              TextField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                decoration:
                    const InputDecoration(labelText: 'Catatan (opsional)', hintText: 'mis. bayar pakai voucher'),
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _showNote = true),
                  icon: const Icon(Icons.edit_note_rounded),
                  label: const Text('Tambah catatan'),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: Space.s),
              Text(_error!, style: TextStyle(color: palette.danger, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: Space.l),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, TouchSize.hero + 4)),
              onPressed: _saving || !enough || cart.isEmpty ? null : _submit,
              icon: _saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Icon(Icons.check_circle_rounded),
              label: Text(_saving ? 'Menyimpan…' : 'Selesaikan transaksi'),
            ),
          ],
        ),
      ),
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
    final icon = switch (method) {
      PaymentMethod.cash => Icons.payments_outlined,
      PaymentMethod.transfer => Icons.account_balance_outlined,
      PaymentMethod.qris => Icons.qr_code_2_rounded,
    };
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
            child: Column(
              children: [
                Icon(icon, color: selected ? context.colors.onPrimaryContainer : context.palette.muted),
                const SizedBox(height: 4),
                Text(method.label,
                    style: TextStyle(
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? context.colors.onPrimaryContainer : null,
                    )),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChangeBox extends StatelessWidget {
  const _ChangeBox({required this.label, required this.amount, required this.tone});

  final String label;
  final int amount;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (bg, fg) = switch (tone) {
      Tone.success => (p.successSoft, p.success),
      Tone.danger => (p.dangerSoft, p.danger),
      _ => (context.colors.surfaceContainer, p.muted),
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.m + 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.md)),
      child: Row(
        children: [
          Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 16)),
          const Spacer(),
          AnimatedAmount(
            value: amount,
            format: rupiah,
            style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 26),
          ),
        ],
      ),
    );
  }
}
