import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/launcher.dart';
import '../../core/utils/phone.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/order_widgets.dart';
import '../../data/models/order.dart';
import '../../domain/nota.dart';
import 'order_actions.dart';
import 'payment_sheet.dart';
import 'wa_sheet.dart';
import '../../../core/print/printer_settings_screen.dart';
import '../../../core/print/thermal_printer.dart';
import '../../data/models/store_settings.dart';

/// Cetak nota ke printer thermal Bluetooth (pengaturan printer dibuka bila belum ada).
Future<void> printNota(BuildContext context, LaundryOrder o, StoreSettings store) async {
  final c = await ThermalPrinter.load();
  if (!c.ready) {
    if (context.mounted) await PrinterSettingsScreen.open(context);
    return;
  }
  try {
    await ThermalPrinter.printText((w) => NotaBuilder.withWidth(w, () => NotaBuilder.build(o, store)));
    if (context.mounted) showSnack(context, 'Nota dicetak');
  } catch (e) {
    if (context.mounted) showSnack(context, '$e', error: true);
  }
}

class OrderDetailScreen extends ConsumerWidget {
  const OrderDetailScreen({super.key, required this.orderId});
  final int orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = ref.watch(orderDetailProvider(orderId));
    return order.when(
      loading: () => Scaffold(appBar: AppBar(), body: const LoadingState()),
      error: (e, _) => Scaffold(appBar: AppBar(), body: ErrorState(error: e)),
      data: (o) => o == null
          ? Scaffold(appBar: AppBar(), body: const ErrorState(error: 'Nota tidak ditemukan'))
          : _Detail(order: o),
    );
  }
}

enum _Menu { print, share, preview, due, note, pieces, revert, cancel }

class _Detail extends ConsumerWidget {
  const _Detail({required this.order});
  final LaundryOrder order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = order;
    final store = ref.watch(settingsProvider);
    final palette = context.palette;
    final now = DateTime.now();
    final next = o.status.next;

    Future<void> run(Future<void> Function() task, {String? done}) async {
      try {
        await task();
        ref.read(dataVersionProvider.notifier).bump();
        if (done != null && context.mounted) showSnack(context, done);
      } catch (e) {
        if (context.mounted) showSnack(context, friendlyError(e), error: true);
      }
    }

    Future<void> onMenu(_Menu m) async {
      final repo = ref.read(orderRepositoryProvider);
      switch (m) {
        case _Menu.print:
          await printNota(context, o, store);
        case _Menu.share:
          await shareNota(o, store);
        case _Menu.preview:
          await _showNotaPreview(context, NotaBuilder.build(o, store));
        case _Menu.due:
          final picked = await pickDateTime(context, o.dueAt);
          if (picked != null) await run(() => repo.updateDetails(o.id, dueAt: picked), done: 'Estimasi selesai diubah');
        case _Menu.note:
          final text = await promptText(context,
              title: 'Catatan nota', initial: o.note, hint: 'mis. noda di kerah, jangan diperas');
          if (text != null) await run(() => repo.updateDetails(o.id, note: text), done: 'Catatan disimpan');
        case _Menu.pieces:
          final text = await promptText(context,
              title: 'Jumlah potong', initial: o.pieceCount?.toString() ?? '', hint: 'mis. 24');
          if (text != null) {
            final n = int.tryParse(text.replaceAll(RegExp(r'[^0-9]'), ''));
            await run(() => repo.updateDetails(o.id, pieceCount: n, clearPieces: n == null),
                done: 'Jumlah potong disimpan');
          }
        case _Menu.revert:
          await revertOrder(context, ref, o.id);
        case _Menu.cancel:
          final reason = await promptText(
            context,
            title: 'Batalkan nota ${o.number}?',
            message: o.paidAmount > 0
                ? 'Uang ${rupiah(o.paidAmount)} yang sudah dibayar akan dicatat sebagai pengembalian dana.'
                : 'Nota tetap tersimpan dengan status Dibatalkan.',
            hint: 'Alasan pembatalan',
            confirmLabel: 'Batalkan nota',
            destructive: true,
            suggestions: const ['Pelanggan batal', 'Salah input', 'Diganti nota baru'],
          );
          if (reason != null) await run(() => repo.cancel(o.id, reason: reason), done: 'Nota dibatalkan');
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(o.number),
        actions: [
          IconButton(
            tooltip: 'Cetak nota',
            onPressed: () => printNota(context, o, store),
            icon: const Icon(Icons.print_outlined),
          ),
          IconButton(
            tooltip: 'Kirim WhatsApp',
            onPressed: () => showWaSheet(context, o, store),
            icon: const Icon(Icons.chat_outlined),
          ),
          PopupMenuButton<_Menu>(
            onSelected: onMenu,
            itemBuilder: (_) => [
              const PopupMenuItem(
                  value: _Menu.preview,
                  child: ListTile(leading: Icon(Icons.receipt_long_outlined), title: Text('Lihat nota'))),
              const PopupMenuItem(
                  value: _Menu.share,
                  child: ListTile(leading: Icon(Icons.share_outlined), title: Text('Bagikan nota'))),
              if (o.status.isActive) ...[
                const PopupMenuItem(
                    value: _Menu.due,
                    child: ListTile(leading: Icon(Icons.event_outlined), title: Text('Ubah estimasi selesai'))),
                const PopupMenuItem(
                    value: _Menu.pieces,
                    child: ListTile(leading: Icon(Icons.checkroom_outlined), title: Text('Ubah jumlah potong'))),
              ],
              const PopupMenuItem(
                  value: _Menu.note,
                  child: ListTile(leading: Icon(Icons.edit_note_rounded), title: Text('Ubah catatan'))),
              if (o.status.previous != null)
                PopupMenuItem(
                  value: _Menu.revert,
                  child: ListTile(
                      leading: const Icon(Icons.undo_rounded),
                      title: Text('Kembalikan ke "${o.status.previous!.label}"')),
                ),
              if (o.status.isActive)
                PopupMenuItem(
                  value: _Menu.cancel,
                  child: ListTile(
                    leading: Icon(Icons.block_rounded, color: palette.danger),
                    title: Text('Batalkan nota', style: TextStyle(color: palette.danger)),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
        children: [
          _CustomerCard(order: o),
          const SizedBox(height: Space.m),
          if (o.status == OrderStatus.cancelled)
            _Banner(
              color: palette.dangerSoft,
              fg: palette.danger,
              icon: Icons.block_rounded,
              text: 'Dibatalkan ${o.cancelledAt == null ? '' : dateTimeText(o.cancelledAt!)}'
                  '${(o.cancelReason ?? '').isEmpty ? '' : ' · ${o.cancelReason}'}',
            )
          else
            _StatusTimeline(order: o),
          if (o.isLate(now)) ...[
            const SizedBox(height: Space.m),
            _Banner(
              color: palette.dangerSoft,
              fg: palette.danger,
              icon: Icons.warning_amber_rounded,
              text: 'Terlambat ${durationShort(now.difference(o.dueAt))} dari estimasi '
                  '(${relativeDay(o.dueAt, now)}). Kabari pelanggan atau ubah estimasi.',
            ),
          ],
          const SizedBox(height: Space.l),
          const SectionHeader(title: 'Rincian cucian'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, item) in o.items.indexed) ...[
                  if (i > 0) const Divider(height: Space.l),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.serviceName, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(
                              '${qtyText(item.chargedQty)} ${item.unit.label} × ${rupiah(item.unitPrice)}'
                              '${item.hasMinimumApplied ? '  (berat ${qtyText(item.qty)} ${item.unit.label}, kena minimal)' : ''}',
                              style: TextStyle(color: palette.muted, fontSize: 13),
                            ),
                            if (item.note.isNotEmpty)
                              Text(item.note, style: TextStyle(color: palette.muted, fontSize: 13)),
                          ],
                        ),
                      ),
                      Text(rupiah(item.lineTotal), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ],
                const Divider(height: Space.xl),
                _InfoRow(icon: Icons.bolt_rounded, label: 'Layanan', value: o.speed.label),
                _InfoRow(icon: Icons.login_rounded, label: 'Diterima', value: dateTimeText(o.createdAt)),
                _InfoRow(icon: Icons.event_available_rounded, label: 'Estimasi selesai', value: dateTimeText(o.dueAt)),
                if (o.pieceCount != null && o.pieceCount! > 0)
                  _InfoRow(icon: Icons.checkroom_rounded, label: 'Jumlah', value: '${o.pieceCount} potong'),
                if (o.perfume.isNotEmpty) _InfoRow(icon: Icons.spa_outlined, label: 'Parfum', value: o.perfume),
                if (o.note.isNotEmpty) _InfoRow(icon: Icons.sticky_note_2_outlined, label: 'Catatan', value: o.note),
              ],
            ),
          ),
          const SizedBox(height: Space.l),
          SectionHeader(title: 'Pembayaran', trailing: PaymentPill(order: o)),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AmountRow(label: 'Subtotal', value: rupiah(o.subtotal)),
                if (o.speedFee > 0) AmountRow(label: 'Biaya ${o.speed.label.toLowerCase()}', value: rupiah(o.speedFee)),
                if (o.discountAmount > 0)
                  AmountRow(label: 'Diskon', value: '−${rupiah(o.discountAmount)}', valueColor: palette.success),
                if (o.deliveryFee > 0) AmountRow(label: 'Antar/jemput', value: rupiah(o.deliveryFee)),
                const Divider(height: Space.l),
                AmountRow(label: 'Total', value: rupiah(o.total), emphasize: true),
                if (o.payments.isNotEmpty) ...[
                  const SizedBox(height: Space.s),
                  for (final p in o.payments)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        Icon(p.isRefund ? Icons.undo_rounded : methodIcon(p.method), size: 18, color: palette.muted),
                        const SizedBox(width: Space.s),
                        Expanded(
                          child: Text(
                            '${p.isRefund ? 'Pengembalian' : p.method.label} · ${dateTimeText(p.createdAt)}'
                            '${p.note.isNotEmpty && !p.isRefund ? ' · ${p.note}' : ''}',
                            style: TextStyle(color: palette.muted, fontSize: 13),
                          ),
                        ),
                        Text(
                          p.isRefund ? '−${rupiah(-p.amount)}' : rupiah(p.amount),
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: p.isRefund ? palette.danger : palette.success),
                        ),
                      ]),
                    ),
                ],
                if (o.status != OrderStatus.cancelled) ...[
                  const Divider(height: Space.l),
                  Row(children: [
                    Text(o.remaining > 0 ? 'Sisa bayar' : 'Status', style: context.text.titleMedium),
                    const Spacer(),
                    Text(
                      o.remaining > 0 ? rupiah(o.remaining) : 'LUNAS',
                      style: context.text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: o.remaining > 0 ? palette.warning : palette.success,
                      ),
                    ),
                  ]),
                ],
                if (o.remaining > 0 && o.status != OrderStatus.cancelled) ...[
                  const SizedBox(height: Space.m),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final r = await showPaySheet(context,
                          mode: PaySheetMode.payment, total: o.total, remaining: o.remaining);
                      if (r?.payment == null) return;
                      await run(
                        () => ref.read(orderRepositoryProvider).addPayment(o.id, r.payment!),
                        done: 'Pembayaran ${rupiah(r!.payment!.amount)} dicatat',
                      );
                    },
                    icon: const Icon(Icons.add_card_rounded),
                    label: const Text('Terima pembayaran'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: next == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.m),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, TouchSize.hero)),
                  onPressed: () => advanceOrder(context, ref, o),
                  icon: Icon(statusIcon(next)),
                  label: Text(
                    next == OrderStatus.done && o.remaining > 0
                        ? 'Ambil & bayar ${rupiah(o.remaining)}'
                        : next.actionLabel,
                  ),
                ),
              ),
            ),
    );
  }
}

class _CustomerCard extends ConsumerWidget {
  const _CustomerCard({required this.order});
  final LaundryOrder order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = order;
    final hasPhone = waNumber(o.customerPhone) != null;
    return AppCard(
      onTap: o.customerId == null ? null : () => context.push(Routes.customer(o.customerId!)),
      padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.s, Space.m),
      child: Row(children: [
        InitialAvatar(name: o.customerName, color: colorForName(o.customerName)),
        const SizedBox(width: Space.m),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(o.customerName, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            Text(hasPhone ? prettyPhone(o.customerPhone) : 'Nomor HP belum diisi',
                style: TextStyle(color: context.palette.muted)),
          ]),
        ),
        if (hasPhone) ...[
          IconButton(
              tooltip: 'Telepon',
              onPressed: () => callPhone(context, o.customerPhone),
              icon: const Icon(Icons.call_outlined)),
          IconButton(
            tooltip: 'WhatsApp',
            onPressed: () => showWaSheet(context, o, ref.read(settingsProvider)),
            icon: const Icon(Icons.chat_rounded, color: Color(0xFF128C7E)),
          ),
        ],
      ]),
    );
  }
}

/// Garis waktu 4 langkah: Antrian → Diproses → Siap → Diambil.
class _StatusTimeline extends StatelessWidget {
  const _StatusTimeline({required this.order});
  final LaundryOrder order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    const steps = [OrderStatus.received, OrderStatus.washing, OrderStatus.ready, OrderStatus.done];
    final current = steps.indexOf(o.status);
    final palette = context.palette;
    final primary = context.colors.primary;

    String? timeOf(OrderStatus s) => switch (s) {
          OrderStatus.received => timeAndDay(o.createdAt),
          OrderStatus.ready => o.readyAt == null ? null : timeAndDay(o.readyAt!),
          OrderStatus.done => o.pickedUpAt == null ? null : timeAndDay(o.pickedUpAt!),
          _ => null,
        };

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: Space.s, vertical: Space.l),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, s) in steps.indexed)
            Expanded(
              child: Column(children: [
                Row(children: [
                  Expanded(
                      child: Container(
                          height: 3, color: i == 0 ? Colors.transparent : (i <= current ? primary : palette.line))),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i <= current ? primary : context.colors.surfaceContainer,
                      border: i == current ? Border.all(color: context.colors.primaryContainer, width: 4) : null,
                    ),
                    child:
                        Icon(statusIcon(s), size: 17, color: i <= current ? context.colors.onPrimary : palette.muted),
                  ),
                  Expanded(
                    child: Container(
                        height: 3,
                        color: i == steps.length - 1 ? Colors.transparent : (i < current ? primary : palette.line)),
                  ),
                ]),
                const SizedBox(height: 6),
                Text(
                  s == OrderStatus.ready ? 'Siap' : s.label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: i == current ? FontWeight.w800 : FontWeight.w600,
                    color: i <= current ? null : palette.muted,
                  ),
                ),
                if (timeOf(s) != null && i <= current)
                  Text(timeOf(s)!, style: TextStyle(fontSize: 11, color: palette.muted), textAlign: TextAlign.center),
              ]),
            ),
        ],
      ),
    );
  }
}

String timeAndDay(DateTime d) => '${dayMonth(d)} ${timeText(d)}';

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: context.palette.muted),
          const SizedBox(width: Space.s),
          SizedBox(width: 118, child: Text(label, style: TextStyle(color: context.palette.muted))),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.color, required this.fg, required this.icon, required this.text});
  final Color color;
  final Color fg;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(Space.m),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(Radii.md)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: fg, size: 20),
          const SizedBox(width: Space.m),
          Expanded(child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 13.5))),
        ]),
      );
}

Future<void> _showNotaPreview(BuildContext context, String text) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Container(
          padding: const EdgeInsets.all(Space.l),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(Radii.md),
            border: Border.all(color: ctx.palette.line),
          ),
          child: Text(text,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.35, color: Colors.black)),
        ),
      ),
    );

/// Pilih tanggal lalu jam.
Future<DateTime?> pickDateTime(BuildContext context, DateTime initial) async {
  final now = DateTime.now();
  final date = await showDatePicker(
    context: context,
    initialDate: initial.isBefore(now) ? now : initial,
    firstDate: DateTime(now.year, now.month, now.day - 30),
    lastDate: DateTime(now.year + 1),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
    builder: (ctx, child) => MediaQuery(data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true), child: child!),
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}
