import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/business_switch.dart';
import '../../core/business/business.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import 'setup.dart';

enum _Step { profile, start, settings, done }

/// Wizard penyiapan usaha (sekali per jenis usaha): profil → cara mulai →
/// pajak & karyawan → tips. Hasilnya diterapkan oleh BootApp.
class SetupWizard extends StatefulWidget {
  const SetupWizard({super.key, required this.onDone});

  final Future<void> Function(SetupResult result) onDone;

  @override
  State<SetupWizard> createState() => _SetupWizardState();
}

class _SetupWizardState extends State<SetupWizard> {
  final biz = Biz.current;
  final _page = PageController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _staffName = TextEditingController();
  final _commission = TextEditingController(text: '30');
  final _tax = TextEditingController(text: '10');
  final _service = TextEditingController(text: '5');
  final _staff = <(String, double)>[];

  bool _useDemo = true;
  bool _taxOn = false;
  bool _serviceOn = false;
  bool _finishing = false;
  String? _nameError;
  int _index = 0;

  List<_Step> get _steps => [
        _Step.profile,
        _Step.start,
        if (!biz.isLaundry) _Step.settings,
        _Step.done,
      ];

  _Step get _current => _steps[_index];

  @override
  void initState() {
    super.initState();
    if (biz.type == BusinessType.salon) _commission.text = '35';
    if (biz.type == BusinessType.bengkel) _commission.text = '20';
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _address, _staffName, _commission, _tax, _service]) {
      c.dispose();
    }
    _page.dispose();
    super.dispose();
  }

  void _go(int i) {
    FocusScope.of(context).unfocus();
    setState(() => _index = i);
    _page.animateToPage(i, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  void _next() {
    if (_current == _Step.profile && _name.text.trim().isEmpty) {
      HapticFeedback.heavyImpact();
      setState(() => _nameError = 'Nama ${biz.storeNoun} wajib diisi — tampil di struk.');
      return;
    }
    if (_current == _Step.done) {
      _finish();
      return;
    }
    HapticFeedback.selectionClick();
    _go(_index + 1);
  }

  void _addStaff() {
    final name = _staffName.text.trim();
    if (name.isEmpty) return;
    final pct = (parseQty(_commission.text) ?? 0).clamp(0, 100).toDouble();
    setState(() {
      _staff.add((name, pct));
      _staffName.clear();
    });
  }

  Future<void> _finish() async {
    if (_finishing) return;
    if (_staffName.text.trim().isNotEmpty) _addStaff();
    setState(() => _finishing = true);
    HapticFeedback.mediumImpact();
    await widget.onDone(SetupResult(
      storeName: _name.text.trim(),
      phone: _phone.text.trim(),
      address: _address.text.trim(),
      useDemo: _useDemo,
      taxPercent: _taxOn ? (parseQty(_tax.text) ?? 0).clamp(0, 30).toDouble() : 0,
      servicePercent: biz.serviceCharge && _serviceOn ? (parseQty(_service.text) ?? 0).clamp(0, 30).toDouble() : 0,
      staff: _useDemo ? const [] : List.of(_staff),
    ));
  }

  Future<void> _changeBusiness() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(BusinessSwitch.prefKey);
    BusinessSwitch.reload.value++;
  }

  @override
  Widget build(BuildContext context) {
    final c = biz.brand.primary;
    final last = _current == _Step.done;
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _index > 0) _go(_index - 1);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.page, Space.m, Space.page, 0),
                child: Row(
                  children: [
                    Text('Langkah ${_index + 1} dari ${_steps.length}',
                        style: TextStyle(color: context.palette.muted, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    if (_index == 0)
                      TextButton.icon(
                        onPressed: _changeBusiness,
                        icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                        label: const Text('Ganti jenis usaha'),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.page),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: (_index + 1) / _steps.length),
                    duration: const Duration(milliseconds: 300),
                    builder: (_, v, __) => LinearProgressIndicator(
                      value: v,
                      minHeight: 6,
                      color: c,
                      backgroundColor: c.withValues(alpha: 0.12),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _page,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (final s in _steps)
                      switch (s) {
                        _Step.profile => _profile(),
                        _Step.start => _start(),
                        _Step.settings => _settings(),
                        _Step.done => _done(),
                      },
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.m),
            child: Row(
              children: [
                if (_index > 0)
                  Padding(
                    padding: const EdgeInsets.only(right: Space.s),
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(96, TouchSize.hero)),
                      onPressed: _finishing ? null : () => _go(_index - 1),
                      child: const Text('Kembali'),
                    ),
                  ),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, TouchSize.hero)),
                    onPressed: _finishing ? null : _next,
                    icon: _finishing
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                          )
                        : Icon(last ? Icons.rocket_launch_rounded : Icons.arrow_forward_rounded),
                    label: Text(_finishing ? 'Menyiapkan…' : (last ? 'Mulai pakai KasirPro' : 'Lanjut')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------

  Widget _page0(String title, String subtitle, List<Widget> children, {IconData? icon}) => ListView(
        padding: const EdgeInsets.fromLTRB(Space.page, Space.xl, Space.page, Space.xl),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [biz.brand.primary, biz.brand.primaryDark]),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon ?? biz.icon, color: Colors.white, size: 28),
            ),
          ),
          const SizedBox(height: Space.l),
          Text(title, style: context.text.headlineSmall),
          const SizedBox(height: Space.xs),
          Text(subtitle, style: TextStyle(color: context.palette.muted, height: 1.45)),
          const SizedBox(height: Space.xl),
          ...children,
        ],
      );

  Widget _profile() => _page0(
        'Kenalkan ${biz.storeNoun} Anda',
        'Mode ${biz.title}. Nama dan kontak ini tampil di struk — bisa diubah kapan saja di Pengaturan.',
        [
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Nama ${biz.storeNoun} *',
              hintText: 'mis. ${biz.defaultStoreName.replaceAll('Saya', 'Berkah')}',
              errorText: _nameError,
              prefixIcon: Icon(biz.icon),
            ),
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
          ),
          const SizedBox(height: Space.m),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'No. HP / WhatsApp (opsional)',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: Space.m),
          TextField(
            controller: _address,
            textCapitalization: TextCapitalization.sentences,
            maxLines: 2,
            minLines: 1,
            decoration: const InputDecoration(
              labelText: 'Alamat (opsional)',
              prefixIcon: Icon(Icons.place_outlined),
            ),
          ),
        ],
      );

  Widget _start() => _page0(
        'Mau mulai bagaimana?',
        'Data contoh membantu mengenal aplikasi. Kapan pun bisa dihapus dari Lainnya → Backup & data.',
        [
          _ChoiceCard(
            selected: _useDemo,
            icon: Icons.auto_awesome_rounded,
            title: 'Coba dengan data contoh',
            badge: 'Disarankan',
            lines: [
              'Sudah ada ${biz.itemNoun}, transaksi, dan laporan',
              if (biz.hasStaff) 'Sudah ada ${biz.staffLower} & rekap komisi',
              'Cocok untuk belajar sebelum dipakai sungguhan',
            ],
            onTap: () => setState(() => _useDemo = true),
          ),
          const SizedBox(height: Space.m),
          _ChoiceCard(
            selected: !_useDemo,
            icon: Icons.edit_note_rounded,
            title: 'Mulai dari kosong',
            lines: [
              if (biz.isLaundry)
                'Daftar layanan & harga umum laundry sudah disiapkan'
              else
                'Tambahkan ${biz.itemNoun} Anda sendiri',
              'Laporan langsung mencerminkan usaha Anda',
            ],
            onTap: () => setState(() => _useDemo = false),
          ),
        ],
        icon: Icons.flag_rounded,
      );

  Widget _settings() {
    final palette = context.palette;
    return _page0(
      'Pengaturan cepat',
      'Isi yang perlu saja — semuanya bisa diubah nanti di Lainnya → Pengaturan.',
      [
        _SwitchCard(
          icon: Icons.receipt_long_outlined,
          title: biz.type == BusinessType.kafe ? 'Kenakan pajak PB1' : 'Kenakan pajak',
          subtitle: 'Ditambahkan otomatis ke total & tampil terpisah di struk.',
          value: _taxOn,
          onChanged: (v) => setState(() => _taxOn = v),
          field: _percentField(_tax, 'Pajak'),
        ),
        if (biz.serviceCharge) ...[
          const SizedBox(height: Space.m),
          _SwitchCard(
            icon: Icons.room_service_outlined,
            title: 'Kenakan biaya layanan',
            subtitle: 'Service charge dari subtotal setelah diskon.',
            value: _serviceOn,
            onChanged: (v) => setState(() => _serviceOn = v),
            field: _percentField(_service, 'Biaya layanan'),
          ),
        ],
        if (biz.hasStaff) ...[
          const SizedBox(height: Space.xl),
          Text('${biz.staffTitle} & komisi', style: context.text.titleMedium),
          const SizedBox(height: 2),
          Text(
            _useDemo
                ? 'Data contoh sudah berisi ${biz.staffLower}. Anda bisa menambah ${biz.staffLower} sendiri nanti di Lainnya.'
                : 'Tambahkan ${biz.staffLower} agar setiap jasa tercatat siapa yang mengerjakan dan komisinya.',
            style: TextStyle(color: palette.muted, fontSize: 13),
          ),
          if (!_useDemo) ...[
            const SizedBox(height: Space.m),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _staffName,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(labelText: 'Nama ${biz.staffLower}'),
                    onSubmitted: (_) => _addStaff(),
                  ),
                ),
                const SizedBox(width: Space.s),
                Expanded(flex: 2, child: _percentField(_commission, 'Komisi')),
                const SizedBox(width: Space.s),
                IconButton.filled(
                  style: IconButton.styleFrom(minimumSize: const Size(52, 56)),
                  tooltip: 'Tambah',
                  onPressed: _addStaff,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            const SizedBox(height: Space.s),
            Wrap(
              spacing: Space.s,
              runSpacing: Space.xs,
              children: [
                for (final (i, s) in _staff.indexed)
                  InputChip(
                    avatar: CircleAvatar(child: Text(s.$1.characters.first.toUpperCase())),
                    label: Text('${s.$1} · ${qtyText(s.$2)}%'),
                    onDeleted: () => setState(() => _staff.removeAt(i)),
                  ),
              ],
            ),
          ],
        ],
      ],
      icon: Icons.tune_rounded,
    );
  }

  Widget _percentField(TextEditingController c, String label) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: const [QtyInputFormatter(allowDecimal: true)],
        decoration: InputDecoration(labelText: label, suffixText: '%'),
      );

  Widget _done() {
    final tips = _tips();
    return _page0(
      'Siap dipakai!',
      '${_name.text.trim().isEmpty ? biz.defaultStoreName : _name.text.trim()} siap mencatat transaksi. Beberapa hal yang memudahkan:',
      [
        for (final (icon, text) in tips)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.m),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: biz.brand.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: biz.brand.primary, size: 22),
                ),
                const SizedBox(width: Space.m),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: Text(text, style: const TextStyle(height: 1.4)),
                  ),
                ),
              ],
            ),
          ),
      ],
      icon: Icons.check_rounded,
    );
  }

  List<(IconData, String)> _tips() => [
        if (!_useDemo && !biz.isLaundry)
          (biz.itemsTabIcon, 'Tambahkan ${biz.itemNoun} pertama Anda di tab ${biz.itemsTab}.'),
        ...switch (biz.type) {
          BusinessType.warung => [
              (Icons.qr_code_scanner_rounded, 'Di Kasir, ketuk ikon pindai untuk memasukkan barang lewat barcode.'),
              (Icons.inventory_2_outlined, 'Stok berkurang otomatis; Beranda memberi tahu barang yang menipis.'),
            ],
          BusinessType.kafe => [
              (
                Icons.table_restaurant_outlined,
                'Isi meja lalu tekan "Simpan pesanan" — bayar belakangan saat pelanggan selesai.'
              ),
              (
                Icons.soup_kitchen_outlined,
                'Bagikan tiket dapur dari keranjang; catatan seperti "less sugar" ikut tercetak.'
              ),
            ],
          BusinessType.salon => [
              (
                Icons.content_cut_rounded,
                'Pilih stylist utama di info pelanggan — komisi tiap layanan dihitung otomatis.'
              ),
              (
                Icons.event_seat_outlined,
                'Pelanggan yang sedang dilayani bisa disimpan di Antrian dan dibayar setelah selesai.'
              ),
            ],
          BusinessType.bengkel => [
              (Icons.pin_outlined, 'Isi plat, KM, dan keluhan, lalu bagikan SPK & estimasi ke pelanggan.'),
              (Icons.search_rounded, 'Cari riwayat servis per plat di Riwayat transaksi.'),
            ],
          BusinessType.cell => [
              (
                Icons.phonelink_setup_outlined,
                'Untuk servis HP, aktifkan "Servis HP" di info pelanggan lalu bagikan tanda terima.'
              ),
              (Icons.sticky_note_2_outlined, 'Catat nomor tujuan pulsa di catatan item agar mudah dicek.'),
            ],
          BusinessType.laundry => [
              (Icons.add_circle_outline_rounded, 'Terima cucian dari tombol di Beranda; status & sisa bayar tercatat.'),
              (Icons.chat_outlined, 'Kirim kabar cucian siap ke pelanggan lewat WhatsApp dengan sekali ketuk.'),
            ],
        },
        (Icons.cloud_upload_outlined, 'Buat backup rutin dari Lainnya → Backup & data agar data aman.'),
      ];
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.lines,
    required this.onTap,
    this.badge,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final List<String> lines;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final c = Biz.current.brand.primary;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: selected ? Color.alphaBlend(c.withValues(alpha: 0.07), context.colors.surface) : context.colors.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: selected ? c : context.palette.line, width: selected ? 2 : 1),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.lg),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.all(Space.l),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: c, size: 28),
                const SizedBox(width: Space.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: Space.s,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(title, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                          if (badge != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                  color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
                              child:
                                  Text(badge!, style: TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w700)),
                            ),
                        ],
                      ),
                      const SizedBox(height: Space.s),
                      for (final l in lines)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.check_rounded, size: 16, color: context.palette.success),
                              const SizedBox(width: 6),
                              Expanded(child: Text(l, style: TextStyle(color: context.palette.muted, fontSize: 13.5))),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                    color: selected ? c : context.palette.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SwitchCard extends StatelessWidget {
  const _SwitchCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    required this.field,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Widget field;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: context.palette.line),
      ),
      padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.s, Space.s),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, color: Biz.current.brand.primary),
              const SizedBox(width: Space.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(subtitle, style: TextStyle(color: context.palette.muted, fontSize: 12.5)),
                  ],
                ),
              ),
              Switch(value: value, onChanged: onChanged),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            child: value
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(40, Space.s, Space.s, Space.s),
                    child: SizedBox(width: double.infinity, child: field),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
