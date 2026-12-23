import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/print/printer_settings_screen.dart';
import '../../core/print/thermal_printer.dart';
import '../../core/business/business.dart';
import '../../core/receipt/receipt_share.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/sale.dart';
import '../../data/models/store_settings.dart';
import '../../data/repositories/sale_repository.dart';
import '../../domain/receipt.dart';
import '../../laundry/core/utils/phone.dart';
import 'receipt_view.dart';

/// Cetak struk ke printer Bluetooth. Bila belum ada printer, buka pengaturannya.
Future<bool> printReceipt(BuildContext context, Sale sale, StoreSettings store, {bool quiet = false}) async {
  final c = await ThermalPrinter.load();
  if (!c.ready) {
    if (!quiet && context.mounted) await PrinterSettingsScreen.open(context);
    return false;
  }
  try {
    await ThermalPrinter.printReceipt(ReceiptBuilder.doc(sale, store));
    if (context.mounted && !quiet) showSnack(context, 'Struk dicetak');
    return true;
  } catch (e) {
    if (context.mounted) showSnack(context, '$e', error: true);
    return false;
  }
}

/// Cetak teks bebas (tiket dapur/SPK) ke printer Bluetooth.
Future<void> printPlainText(BuildContext context, String Function(int columns) build) async {
  final c = await ThermalPrinter.load();
  if (!c.ready) {
    if (context.mounted) await PrinterSettingsScreen.open(context);
    return;
  }
  try {
    await ThermalPrinter.printText(build);
    if (context.mounted) showSnack(context, 'Terkirim ke printer');
  } catch (e) {
    if (context.mounted) showSnack(context, '$e', error: true);
  }
}

String _hello(Sale sale, String? greetName) {
  final name = sale.info.customer ?? greetName;
  return name == null ? 'Halo 👋' : 'Halo $name 👋';
}

/// Struk lengkap sebagai teks chat.
String receiptMessage(Sale sale, StoreSettings store, {String? greetName}) => '${_hello(sale, greetName)}\n'
    '${sale.isVoided ? 'Transaksi berikut telah dibatalkan:' : 'Terima kasih sudah berbelanja. Berikut struknya:'}\n\n'
    '${ReceiptBuilder.doc(sale, store).whatsApp()}';

/// Keterangan singkat untuk gambar struk (rinciannya sudah ada di gambar).
String receiptCaption(Sale sale, StoreSettings store, {String? greetName}) => '${_hello(sale, greetName)}\n'
    '${sale.isVoided ? 'Transaksi di *${store.storeName}* ini telah dibatalkan.' : 'Terima kasih sudah berbelanja di *${store.storeName}*.'}\n'
    'Struk ${sale.number} · Total *${rupiah(sale.total)}*';

Future<void> openWhatsApp(BuildContext context, String phone, String message) async {
  final number = waNumber(phone);
  if (number == null) {
    showSnack(context, 'Nomor HP tidak valid', error: true);
    return;
  }
  final uri = Uri.parse('https://wa.me/$number?text=${Uri.encodeComponent(message)}');
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok) await Share.share(message);
}

/// Kirim gambar struk ke WhatsApp pelanggan: nomor di transaksi, atau pilih dari
/// pelanggan yang pernah tersimpan / ketik nomor baru (lalu disimpan ke transaksi).
/// [asText] mengirim teks saja lewat tautan resmi wa.me, tanpa gambar.
Future<void> sendReceiptWhatsApp(BuildContext context, WidgetRef ref, Sale sale, StoreSettings store,
    {bool asText = false}) async {
  Future<void> send(String phone, {String? name}) async {
    if (asText) return openWhatsApp(context, phone, receiptMessage(sale, store, greetName: name));
    try {
      await ReceiptShare.whatsApp(context, ReceiptBuilder.doc(sale, store), biz.brand.primary,
          phone: phone, caption: receiptCaption(sale, store, greetName: name));
    } catch (_) {
      // Gambar gagal dibuat: pelanggan tetap menerima struk teks.
      if (context.mounted) await openWhatsApp(context, phone, receiptMessage(sale, store, greetName: name));
    }
  }

  final phone = sale.info.phone;
  if (phone != null && waNumber(phone) != null) return send(phone);
  final repo = ref.read(saleRepositoryProvider);
  final picked = await showModalBottomSheet<SavedCustomer>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CustomerPicker(repo: repo),
  );
  if (picked == null || !context.mounted) return;
  await repo.setCustomer(sale.id, name: sale.info.customer == null ? picked.name : null, phone: picked.phone);
  ref.invalidate(saleDetailProvider(sale.id));
  ref.read(dataVersionProvider.notifier).bump();
  if (context.mounted) await send(picked.phone, name: picked.name);
}

class _CustomerPicker extends StatefulWidget {
  const _CustomerPicker({required this.repo});
  final SaleRepository repo;

  @override
  State<_CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<_CustomerPicker> {
  final _query = TextEditingController();
  late final Future<List<SavedCustomer>> _all = widget.repo.savedCustomers();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final q = _query.text.trim().toLowerCase();
    final typedNumber = waNumber(_query.text);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.s),
            child: Text('Kirim struk ke WhatsApp', style: Theme.of(context).textTheme.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.s),
            child: TextField(
              controller: _query,
              autofocus: false,
              keyboardType: TextInputType.text,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Cari nama atau ketik nomor HP',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          if (typedNumber != null)
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFF25D366),
                child: Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
              title: Text('Kirim ke ${prettyPhone(_query.text)}'),
              subtitle: const Text('Nomor disimpan ke transaksi ini'),
              onTap: () => Navigator.pop(context, SavedCustomer(phone: _query.text.trim())),
            ),
          Expanded(
            child: FutureBuilder<List<SavedCustomer>>(
              future: _all,
              builder: (context, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
                final list = snap.data!
                    .where((c) =>
                        q.isEmpty ||
                        (c.name?.toLowerCase().contains(q) ?? false) ||
                        (digits.length >= 3 && c.phone.replaceAll(RegExp(r'[^0-9]'), '').contains(digits)))
                    .toList();
                if (snap.data!.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(Space.xl),
                    child: Text(
                      'Belum ada pelanggan dengan nomor HP. Ketik nomor di atas; nomor itu akan tersimpan '
                      'dan muncul di sini lain kali.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final c = list[i];
                    final initial = (c.name ?? '#').characters.first.toUpperCase();
                    return ListTile(
                      leading: CircleAvatar(child: Text(initial)),
                      title: Text(c.name ?? prettyPhone(c.phone)),
                      subtitle: Text([
                        if (c.name != null) prettyPhone(c.phone),
                        '${c.visits}× transaksi',
                      ].join(' · ')),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.pop(context, c),
                    );
                  },
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

/// Tombol aksi di bawah pratinjau struk: Cetak, WhatsApp, Bagikan, Salin.
class ReceiptActions extends ConsumerWidget {
  const ReceiptActions({super.key, required this.sale, required this.store});
  final Sale sale;
  final StoreSettings store;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phone = sale.info.phone;
    return Column(children: [
      Row(children: [
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, TouchSize.primary)),
            onPressed: () => printReceipt(context, sale, store),
            icon: const Icon(Icons.print_rounded),
            label: const Text('Cetak'),
          ),
        ),
        const SizedBox(width: Space.s),
        Expanded(
          child: FilledButton.tonalIcon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, TouchSize.primary)),
            onPressed: () => sendReceiptWhatsApp(context, ref, sale, store),
            icon: const Icon(Icons.chat_rounded),
            label: const Text('WhatsApp', maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ]),
      if (phone != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('WhatsApp ke ${sale.info.customer ?? prettyPhone(phone)} (${prettyPhone(phone)})',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
      const SizedBox(height: Space.s),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => shareReceipt(context, sale, store),
            icon: const Icon(Icons.share_rounded),
            label: const Text('Bagikan', maxLines: 1),
          ),
        ),
        const SizedBox(width: Space.s),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => copyReceipt(context, sale, store),
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Salin teks'),
          ),
        ),
      ]),
      TextButton(
        onPressed: () => sendReceiptWhatsApp(context, ref, sale, store, asText: true),
        child: const Text('Kirim WhatsApp sebagai teks saja'),
      ),
    ]);
  }
}
