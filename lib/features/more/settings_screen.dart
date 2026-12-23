import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/business/business.dart';
import '../../app/providers.dart';
import '../../core/receipt/logo_field.dart';
import '../../core/receipt/receipt_card.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/store_settings.dart';
import '../../domain/receipt.dart';
import 'more_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late StoreSettings _s = ref.read(settingsProvider);
  late final _name = TextEditingController(text: _s.storeName);
  late final _address = TextEditingController(text: _s.address);
  late final _phone = TextEditingController(text: _s.phone);
  late final _footer = TextEditingController(text: _s.receiptFooter);
  late final _minStock = TextEditingController(text: qtyText(_s.defaultMinStock));
  late final _service = TextEditingController(text: _s.servicePercent == 0 ? '' : qtyText(_s.servicePercent));
  late final _tax = TextEditingController(text: _s.taxPercent == 0 ? '' : qtyText(_s.taxPercent));

  @override
  void dispose() {
    for (final c in [_name, _address, _phone, _footer, _minStock, _service, _tax]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      showSnack(context, 'Nama ${biz.storeNoun} wajib diisi.', error: true);
      return;
    }
    final min = parseQty(_minStock.text);
    if (min == null || min < 0) {
      showSnack(context, 'Stok minimum tidak valid.', error: true);
      return;
    }
    final service = _service.text.trim().isEmpty ? 0.0 : parseQty(_service.text);
    final tax = _tax.text.trim().isEmpty ? 0.0 : parseQty(_tax.text);
    if (service == null || service < 0 || service > 30) {
      showSnack(context, 'Biaya layanan harus 0–30%.', error: true);
      return;
    }
    if (tax == null || tax < 0 || tax > 30) {
      showSnack(context, 'Pajak harus 0–30%.', error: true);
      return;
    }
    await ref.read(settingsProvider.notifier).save(_s.copyWith(
          servicePercent: service,
          taxPercent: tax,
          storeName: _name.text.trim(),
          address: _address.text.trim(),
          phone: _phone.text.trim(),
          receiptFooter: _footer.text.trim(),
          defaultMinStock: min,
        ));
    if (mounted) showSnack(context, 'Pengaturan disimpan');
  }

  /// Tema & toggle langsung diterapkan supaya terasa responsif.
  Future<void> _applyNow(StoreSettings next) async {
    setState(() => _s = next);
    await ref.read(settingsProvider.notifier).save(ref.read(settingsProvider).copyWith(
          themePref: next.themePref,
          allowNegativeStock: next.allowNegativeStock,
          showAddressOnReceipt: next.showAddressOnReceipt,
          logo: next.logo,
        ));
  }

  /// Contoh struk dengan isian yang sedang diketik (belum perlu disimpan).
  void _previewReceipt() {
    final store = _s.copyWith(
      storeName: _name.text.trim(),
      address: _address.text.trim(),
      phone: _phone.text.trim(),
      receiptFooter: _footer.text.trim(),
    );
    showReceiptSheet(context, ReceiptBuilder.doc(ReceiptBuilder.sample(), store), biz.brand.primary);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    Widget title(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.xs, Space.xl, 0, Space.s),
          child: Text(t, style: context.text.titleSmall?.copyWith(color: palette.muted)),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
        children: [
          title('Profil ${biz.storeNoun}'),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: 'Nama ${biz.storeNoun} *'),
          ),
          const SizedBox(height: Space.m),
          TextField(
            controller: _address,
            textCapitalization: TextCapitalization.sentences,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Alamat'),
          ),
          const SizedBox(height: Space.m),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Nomor telepon / WhatsApp'),
          ),
          title(biz.serviceCharge ? 'Biaya & pajak' : 'Pajak'),
          Row(
            children: [
              if (biz.serviceCharge) ...[
                Expanded(
                  child: TextField(
                    controller: _service,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: const [QtyInputFormatter(allowDecimal: true)],
                    decoration: const InputDecoration(labelText: 'Biaya layanan', suffixText: '%', hintText: '0'),
                  ),
                ),
                const SizedBox(width: Space.m),
              ],
              Expanded(
                child: TextField(
                  controller: _tax,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: const [QtyInputFormatter(allowDecimal: true)],
                  decoration: InputDecoration(
                      labelText: biz.type == BusinessType.kafe ? 'Pajak (PB1)' : 'Pajak',
                      suffixText: '%',
                      hintText: '0'),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s),
          Text(
            'Kosongkan bila tidak dipakai. Pajak dihitung dari subtotal setelah diskon'
            '${biz.serviceCharge ? ' + biaya layanan' : ''}, lalu ditampilkan terpisah di struk.',
            style: TextStyle(color: palette.muted, fontSize: 13),
          ),
          title('Struk'),
          LogoField(value: _s.logo, onChanged: (v) => _applyNow(_s.copyWith(logo: v))),
          const SizedBox(height: Space.m),
          TextField(
            controller: _footer,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Pesan di bawah struk'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tampilkan alamat di struk'),
            value: _s.showAddressOnReceipt,
            onChanged: (v) => _applyNow(_s.copyWith(showAddressOnReceipt: v)),
          ),
          OutlinedButton.icon(
            onPressed: _previewReceipt,
            icon: const Icon(Icons.visibility_outlined),
            label: const Text('Lihat contoh struk'),
          ),
          title('Stok'),
          TextField(
            controller: _minStock,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: const [QtyInputFormatter(allowDecimal: true)],
            decoration: InputDecoration(
              labelText: 'Batas stok menipis (default)',
              helperText: 'Untuk ${biz.itemNoun} yang stoknya dilacak dan tidak punya batas sendiri.',
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Izinkan stok minus'),
            subtitle: Text('Jika aktif, ${biz.itemNoun} berstok tetap bisa dijual walau stok di aplikasi sudah habis. '
                'Disarankan tetap nonaktif.'),
            value: _s.allowNegativeStock,
            onChanged: (v) async {
              if (v) {
                final ok = await confirmAction(
                  context,
                  title: 'Izinkan stok minus?',
                  message: 'Stok di aplikasi bisa menjadi tidak sesuai dengan barang di gudang. '
                      'Lakukan stok opname secara berkala bila fitur ini aktif.',
                  confirmLabel: 'Izinkan',
                  icon: Icons.warning_amber_rounded,
                );
                if (!ok) return;
              }
              _applyNow(_s.copyWith(allowNegativeStock: v));
            },
          ),
          title('Tampilan'),
          SegmentedButton<ThemePref>(
            segments: const [
              ButtonSegment(value: ThemePref.light, label: Text('Terang'), icon: Icon(Icons.light_mode_outlined)),
              ButtonSegment(value: ThemePref.dark, label: Text('Gelap'), icon: Icon(Icons.dark_mode_outlined)),
              ButtonSegment(value: ThemePref.system, label: Text('Sistem'), icon: Icon(Icons.phone_android_rounded)),
            ],
            selected: {_s.themePref},
            onSelectionChanged: (v) => _applyNow(_s.copyWith(themePref: v.first)),
          ),
          title('Mata uang'),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.currency_exchange_rounded),
            title: Text('Rupiah (IDR) — Rp12.500'),
            subtitle: Text('Saat ini hanya Rupiah tanpa desimal yang didukung.'),
          ),
          title('Aplikasi'),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.info_outline_rounded),
            title: Text('Versi aplikasi'),
            subtitle: Text(appVersion),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.m),
          child: FilledButton(onPressed: _save, child: const Text('Simpan pengaturan')),
        ),
      ),
    );
  }
}
