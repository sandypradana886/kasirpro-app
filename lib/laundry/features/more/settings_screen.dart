import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../../core/receipt/logo_field.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';
import '../../data/models/store_settings.dart';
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
  late final _hours = TextEditingController(text: _s.openHours);
  late final _payInfo = TextEditingController(text: _s.paymentInfo);
  late final _footer = TextEditingController(text: _s.notaFooter);
  late final _kilatPct = TextEditingController(text: '${_s.kilatPercent}');
  late final _kilatH = TextEditingController(text: '${_s.kilatHours}');
  late final _expressPct = TextEditingController(text: '${_s.expressPercent}');
  late final _expressH = TextEditingController(text: '${_s.expressHours}');
  late final _reminder = TextEditingController(text: '${_s.reminderDays}');
  late List<String> _perfumes = List.of(_s.perfumes);

  @override
  void dispose() {
    for (final c in [
      _name,
      _address,
      _phone,
      _hours,
      _payInfo,
      _footer,
      _kilatPct,
      _kilatH,
      _expressPct,
      _expressH,
      _reminder
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  int _int(TextEditingController c, int fallback) => int.tryParse(c.text.trim()) ?? fallback;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      showSnack(context, 'Nama laundry wajib diisi.', error: true);
      return;
    }
    final kilatH = _int(_kilatH, 24);
    final expressH = _int(_expressH, 6);
    if (kilatH <= 0 || expressH <= 0) {
      showSnack(context, 'Durasi kilat/express minimal 1 jam.', error: true);
      return;
    }
    await ref.read(settingsProvider.notifier).save(ref.read(settingsProvider).copyWith(
          storeName: _name.text.trim(),
          address: _address.text.trim(),
          phone: _phone.text.trim(),
          openHours: _hours.text.trim(),
          paymentInfo: _payInfo.text.trim(),
          notaFooter: _footer.text.trim(),
          kilatPercent: _int(_kilatPct, 50).clamp(0, 500),
          kilatHours: kilatH,
          expressPercent: _int(_expressPct, 100).clamp(0, 500),
          expressHours: expressH,
          reminderDays: _int(_reminder, 3).clamp(1, 60),
          perfumes: _perfumes,
        ));
    if (mounted) showSnack(context, 'Pengaturan disimpan');
  }

  /// Tema & toggle langsung diterapkan supaya terasa responsif.
  Future<void> _applyNow(StoreSettings next) async {
    setState(() => _s = next);
    await ref.read(settingsProvider.notifier).save(ref.read(settingsProvider).copyWith(
          themePref: next.themePref,
          showAddressOnNota: next.showAddressOnNota,
          logo: next.logo,
        ));
  }

  Future<void> _addPerfume() async {
    final name =
        await promptText(context, title: 'Tambah parfum', hint: 'mis. Snappy, Ocean Fresh', confirmLabel: 'Tambah');
    if (name != null && !_perfumes.contains(name)) setState(() => _perfumes = [..._perfumes, name]);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    Widget title(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.xs, Space.xl, 0, Space.s),
          child: Text(t, style: context.text.titleSmall?.copyWith(color: palette.muted)),
        );
    Widget numField(TextEditingController c, String label, String suffix) => Expanded(
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: label, suffixText: suffix),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
        children: [
          title('Profil laundry'),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nama laundry *'),
          ),
          const SizedBox(height: Space.m),
          TextField(
            controller: _address,
            textCapitalization: TextCapitalization.sentences,
            maxLines: 2,
            minLines: 1,
            decoration: const InputDecoration(labelText: 'Alamat'),
          ),
          const SizedBox(height: Space.m),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Nomor WhatsApp laundry'),
          ),
          const SizedBox(height: Space.m),
          TextField(
            controller: _hours,
            decoration: const InputDecoration(labelText: 'Jam buka', hintText: '08.00 – 21.00'),
          ),
          title('Nota & pesan WhatsApp'),
          LogoField(value: _s.logo, onChanged: (v) => _applyNow(_s.copyWith(logo: v))),
          const SizedBox(height: Space.m),
          TextField(
            controller: _payInfo,
            maxLines: 3,
            minLines: 1,
            decoration: const InputDecoration(
              labelText: 'Info pembayaran transfer',
              hintText: 'mis. BCA 1234567890 a.n. Siti / QRIS di kasir',
              helperText: 'Disisipkan di pesan tagihan & kabar cucian siap',
            ),
          ),
          const SizedBox(height: Space.m),
          TextField(
            controller: _footer,
            textCapitalization: TextCapitalization.sentences,
            maxLines: 3,
            minLines: 1,
            decoration: const InputDecoration(labelText: 'Ketentuan di bawah nota'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tampilkan alamat di nota'),
            value: _s.showAddressOnNota,
            onChanged: (v) => _applyNow(_s.copyWith(showAddressOnNota: v)),
          ),
          title('Layanan kilat & express'),
          Row(children: [
            numField(_kilatPct, 'Kilat: biaya tambahan', '%'),
            const SizedBox(width: Space.m),
            numField(_kilatH, 'Kilat: selesai dalam', 'jam'),
          ]),
          const SizedBox(height: Space.m),
          Row(children: [
            numField(_expressPct, 'Express: biaya tambahan', '%'),
            const SizedBox(width: Space.m),
            numField(_expressH, 'Express: selesai dalam', 'jam'),
          ]),
          title('Parfum'),
          Wrap(spacing: Space.s, runSpacing: Space.s, children: [
            for (final p in _perfumes)
              InputChip(
                label: Text(p),
                onDeleted: () => setState(() => _perfumes = _perfumes.where((x) => x != p).toList()),
              ),
            ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 18), label: const Text('Tambah'), onPressed: _addPerfume),
          ]),
          title('Pengingat'),
          TextField(
            controller: _reminder,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Ingatkan bila cucian siap belum diambil lebih dari',
              suffixText: 'hari',
            ),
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
