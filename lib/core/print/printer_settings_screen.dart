import 'package:flutter/material.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import 'thermal_printer.dart';

/// Lainnya → Printer struk: pilih printer Bluetooth yang sudah dipasangkan,
/// lebar kertas, cetak otomatis, dan tes cetak.
class PrinterSettingsScreen extends StatefulWidget {
  const PrinterSettingsScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context, rootNavigator: true)
      .push(MaterialPageRoute(builder: (_) => const PrinterSettingsScreen()));

  @override
  State<PrinterSettingsScreen> createState() => _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState extends State<PrinterSettingsScreen> {
  PrinterConfig _c = ThermalPrinter.config.value;
  List<BluetoothInfo>? _devices;
  String? _error;
  bool _loading = true;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _c = await ThermalPrinter.load();
    await _scan();
  }

  Future<void> _scan() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ThermalPrinter.paired();
      if (mounted) setState(() => _devices = list);
    } on PrintException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Daftar perangkat Bluetooth tidak dapat dibaca.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _set(PrinterConfig c) async {
    setState(() => _c = c);
    await ThermalPrinter.save(c);
  }

  Future<void> _test() async {
    setState(() => _testing = true);
    try {
      await ThermalPrinter.testPage(_c);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tes cetak terkirim')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final muted = scheme.onSurfaceVariant;
    final devices = _devices ?? const <BluetoothInfo>[];

    Widget header(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
          child: Text(t, style: text.titleSmall?.copyWith(color: muted, fontWeight: FontWeight.w700)),
        );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Printer struk'),
        actions: [
          IconButton(tooltip: 'Muat ulang', onPressed: _loading ? null : _scan, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(14)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.print_rounded, color: scheme.onPrimaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Untuk printer thermal Bluetooth 58 mm atau 80 mm. Pasangkan (pair) printer dulu di '
                  'Pengaturan → Bluetooth HP, lalu pilih di bawah.',
                  style: TextStyle(color: scheme.onPrimaryContainer, fontSize: 13),
                ),
              ),
            ]),
          ),
          header('Printer'),
          if (_loading)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            _Message(icon: Icons.bluetooth_disabled_rounded, text: _error!, action: 'Coba lagi', onTap: _scan)
          else if (devices.isEmpty)
            _Message(
              icon: Icons.bluetooth_searching_rounded,
              text: 'Belum ada perangkat Bluetooth yang dipasangkan. Nyalakan printer, pasangkan di Pengaturan '
                  'Bluetooth HP (PIN biasanya 0000 atau 1234), lalu kembali ke sini.',
              action: 'Muat ulang',
              onTap: _scan,
            )
          else
            Card(
              margin: EdgeInsets.zero,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14), side: BorderSide(color: scheme.outlineVariant)),
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (final d in devices)
                  ListTile(
                    leading: Icon(_looksLikePrinter(d.name) ? Icons.print_rounded : Icons.bluetooth_rounded),
                    title: Text(d.name.isEmpty ? d.macAdress : d.name),
                    subtitle: Text(d.macAdress, style: TextStyle(color: muted, fontSize: 12)),
                    trailing: _c.mac == d.macAdress
                        ? Icon(Icons.check_circle_rounded, color: scheme.primary)
                        : const Icon(Icons.radio_button_unchecked_rounded),
                    onTap: () => _set(PrinterConfig(
                      mac: d.macAdress,
                      name: d.name,
                      width58: _c.width58,
                      autoPrint: _c.autoPrint,
                      copies: _c.copies,
                    )),
                  ),
              ]),
            ),
          header('Kertas'),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('58 mm'), icon: Icon(Icons.receipt_rounded)),
              ButtonSegment(value: false, label: Text('80 mm'), icon: Icon(Icons.receipt_long_rounded)),
            ],
            selected: {_c.width58},
            onSelectionChanged: (v) => _set(_c.copyWith(width58: v.first)),
          ),
          header('Pencetakan'),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text('Cetak otomatis setelah bayar'),
            subtitle: const Text('Struk langsung tercetak begitu transaksi tersimpan.'),
            value: _c.autoPrint,
            onChanged: _c.ready ? (v) => _set(_c.copyWith(autoPrint: v)) : null,
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text('Jumlah salinan'),
            trailing: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 1, label: Text('1')),
                ButtonSegment(value: 2, label: Text('2')),
              ],
              selected: {_c.copies},
              onSelectionChanged: (v) => _set(_c.copyWith(copies: v.first)),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: !_c.ready || _testing ? null : _test,
            icon: _testing
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.print_rounded),
            label: const Text('Tes cetak'),
          ),
          if (_c.ready)
            TextButton(
              onPressed: () => _set(PrinterConfig(width58: _c.width58, copies: _c.copies)),
              child: const Text('Lupakan printer ini'),
            ),
        ],
      ),
    );
  }

  static bool _looksLikePrinter(String name) =>
      RegExp(r'print|pos|rpp|mtp|bt-?58|bt-?80|thermal|eppos|panda|xprinter|blueprint', caseSensitive: false)
          .hasMatch(name);
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, required this.action, required this.onTap});
  final IconData icon;
  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          border: Border.all(color: scheme.outlineVariant), borderRadius: BorderRadius.circular(14)),
      child: Column(children: [
        Icon(icon, size: 36, color: scheme.onSurfaceVariant),
        const SizedBox(height: 8),
        Text(text, textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: onTap, child: Text(action)),
      ]),
    );
  }
}
