import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/business/business.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/order.dart';
import '../../data/models/staff.dart';

/// Hasil lembar info: info baru + data karyawan utama (untuk komisi).
typedef OrderInfoResult = ({OrderInfo info, Staff? staff});

/// Mengisi identitas transaksi. Bagian yang tampil mengikuti jenis usaha:
/// meja (kafe), kendaraan (bengkel), perangkat (konter HP), pelanggan, dan
/// karyawan utama. Mengembalikan null bila dibatalkan.
Future<OrderInfoResult?> showOrderInfoSheet(BuildContext context, OrderInfo initial, {String? requireReason}) {
  return showModalBottomSheet<OrderInfoResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _OrderInfoSheet(initial: initial, requireReason: requireReason),
  );
}

class _OrderInfoSheet extends ConsumerStatefulWidget {
  const _OrderInfoSheet({required this.initial, this.requireReason});
  final OrderInfo initial;

  /// Bila diisi, identitas wajib (mis. untuk menyimpan transaksi).
  final String? requireReason;

  @override
  ConsumerState<_OrderInfoSheet> createState() => _OrderInfoSheetState();
}

class _OrderInfoSheetState extends ConsumerState<_OrderInfoSheet> {
  final biz = Biz.current;
  late OrderType _type = widget.initial.type;
  late final _table = TextEditingController(text: widget.initial.tableLabel ?? '');
  late final _plate = TextEditingController(text: widget.initial.plateNumber ?? '');
  late final _vehicle = TextEditingController(text: widget.initial.vehicleName ?? '');
  late final _km =
      TextEditingController(text: widget.initial.odometer == null ? '' : thousands(widget.initial.odometer!));
  late final _device = TextEditingController(text: widget.initial.deviceName ?? '');
  late final _imei = TextEditingController(text: widget.initial.deviceImei ?? '');
  late final _accessories = TextEditingController(text: widget.initial.accessories ?? '');
  late final _complaint = TextEditingController(text: widget.initial.complaint ?? '');
  late final _name = TextEditingController(text: widget.initial.customerName ?? '');
  late final _phone = TextEditingController(text: widget.initial.customerPhone ?? '');
  late int? _staffId = widget.initial.staffId;

  /// Konter HP: bagian perangkat hanya untuk servis (jual pulsa tidak perlu).
  late bool _service = widget.initial.hasDevice || (biz.device && widget.requireReason != null);
  String? _error;

  @override
  void dispose() {
    for (final c in [_table, _plate, _vehicle, _km, _device, _imei, _accessories, _complaint, _name, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit(List<Staff> staff) {
    final chosen = staff.where((s) => s.id == _staffId).firstOrNull;
    final km = parseMoney(_km.text);
    final withDevice = biz.device && _service;
    final info = OrderInfo(
      type: _type,
      tableLabel: biz.orderType ? _table.text : null,
      plateNumber: biz.vehicle ? _plate.text : null,
      vehicleName: biz.vehicle ? _vehicle.text : null,
      odometer: biz.vehicle && km > 0 ? km : null,
      deviceName: withDevice ? _device.text : null,
      deviceImei: withDevice ? _imei.text : null,
      accessories: withDevice ? _accessories.text : null,
      complaint: biz.vehicle || withDevice ? _complaint.text : null,
      customerName: _name.text,
      customerPhone: _phone.text,
      staffId: chosen?.id,
      staffName: chosen?.name,
    );
    if (widget.requireReason != null && !info.hasIdentity) {
      HapticFeedback.heavyImpact();
      setState(() => _error = biz.orderType
          ? 'Isi nomor meja atau nama pelanggan.'
          : biz.vehicle
              ? 'Isi plat nomor atau nama pelanggan.'
              : biz.device
                  ? 'Isi merk/tipe HP atau nama pelanggan.'
                  : 'Isi nama pelanggan.');
      return;
    }
    Navigator.pop(context, (info: info, staff: chosen));
  }

  Widget _field(TextEditingController c, String label,
          {String? hint,
          IconData? icon,
          bool autofocus = false,
          TextInputType? keyboard,
          TextCapitalization caps = TextCapitalization.sentences,
          List<TextInputFormatter>? formatters,
          int maxLines = 1}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: Space.m),
        child: TextField(
          controller: c,
          autofocus: autofocus,
          keyboardType: keyboard,
          textCapitalization: caps,
          inputFormatters: formatters,
          maxLines: maxLines,
          minLines: 1,
          textInputAction: maxLines > 1 ? TextInputAction.newline : TextInputAction.next,
          decoration: InputDecoration(labelText: label, hintText: hint, prefixIcon: icon == null ? null : Icon(icon)),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final staff = (ref.watch(staffListProvider).valueOrNull ?? const <Staff>[]).where((s) => s.isActive).toList();
    final title = biz.orderType
        ? 'Info pesanan'
        : biz.vehicle
            ? 'Kendaraan & pelanggan'
            : biz.device
                ? 'Pelanggan & servis'
                : biz.hasStaff
                    ? 'Pelanggan & ${biz.staffLower}'
                    : 'Pelanggan';

    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(context).bottom + Space.xl),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: context.text.titleLarge),
            if (widget.requireReason != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(widget.requireReason!, style: TextStyle(color: palette.muted)),
              ),
            const SizedBox(height: Space.l),

            // ---- Kafe: jenis pesanan & meja
            if (biz.orderType) ...[
              SegmentedButton<OrderType>(
                segments: const [
                  ButtonSegment(
                      value: OrderType.dineIn,
                      label: Text('Makan di sini'),
                      icon: Icon(Icons.table_restaurant_outlined)),
                  ButtonSegment(
                      value: OrderType.takeAway, label: Text('Bawa pulang'), icon: Icon(Icons.takeout_dining_outlined)),
                ],
                selected: {_type},
                onSelectionChanged: (v) => setState(() {
                  _type = v.first;
                  _error = null;
                }),
              ),
              const SizedBox(height: Space.l),
              if (_type == OrderType.dineIn)
                _field(_table, 'Nomor meja',
                    hint: 'mis. 4 atau A2',
                    icon: Icons.table_restaurant_outlined,
                    autofocus: widget.initial.table == null,
                    caps: TextCapitalization.characters),
            ],

            // ---- Bengkel: kendaraan
            if (biz.vehicle) ...[
              _field(_plate, 'Plat nomor',
                  hint: 'mis. B 1234 XYZ',
                  icon: Icons.pin_outlined,
                  autofocus: widget.initial.plate == null,
                  caps: TextCapitalization.characters),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                      flex: 3,
                      child: _field(_vehicle, 'Merk / tipe', hint: 'mis. Honda Beat', caps: TextCapitalization.words)),
                  const SizedBox(width: Space.m),
                  Expanded(
                    flex: 2,
                    child: _field(_km, 'KM',
                        hint: '0', keyboard: TextInputType.number, formatters: const [ThousandsInputFormatter()]),
                  ),
                ],
              ),
              _field(_complaint, 'Keluhan',
                  hint: 'mis. rem bunyi, tarikan berat', icon: Icons.report_problem_outlined, maxLines: 2),
            ],

            // ---- Pelanggan
            _field(_name, 'Nama pelanggan${biz.orderType || biz.vehicle || biz.device ? ' (opsional)' : ''}',
                icon: Icons.person_outline_rounded,
                caps: TextCapitalization.words,
                autofocus: !biz.orderType && !biz.vehicle && widget.initial.customer == null),
            _field(_phone, 'No. HP / WhatsApp (opsional)', icon: Icons.phone_outlined, keyboard: TextInputType.phone),

            // ---- Konter HP: servis perangkat
            if (biz.device) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Servis HP'),
                subtitle: const Text('Catat perangkat yang dititipkan, kelengkapan, dan keluhan.'),
                value: _service,
                onChanged: (v) => setState(() {
                  _service = v;
                  _error = null;
                }),
              ),
              if (_service) ...[
                const SizedBox(height: Space.s),
                _field(_device, 'Merk / tipe HP',
                    hint: 'mis. Oppo A57', icon: Icons.smartphone_rounded, caps: TextCapitalization.words),
                _field(_imei, 'IMEI / nomor seri (opsional)',
                    icon: Icons.qr_code_rounded, keyboard: TextInputType.number),
                _field(_accessories, 'Kelengkapan dititip',
                    hint: 'mis. HP + charger, tanpa SIM & memori', icon: Icons.inventory_2_outlined),
                _field(_complaint, 'Keluhan',
                    hint: 'mis. LCD bergaris, tidak bisa dicas', icon: Icons.report_problem_outlined, maxLines: 2),
              ],
            ],

            // ---- Karyawan utama
            if (biz.hasStaff) ...[
              const SizedBox(height: Space.s),
              Text('${biz.staffTitle} utama', style: context.text.titleSmall),
              const SizedBox(height: 2),
              Text('Otomatis dipasang ke jasa yang dipilih (bisa diganti per item).',
                  style: TextStyle(color: palette.muted, fontSize: 12.5)),
              const SizedBox(height: Space.s),
              if (staff.isEmpty)
                Text('Belum ada ${biz.staffLower}. Tambahkan lewat Lainnya → ${biz.staffTitle} & komisi.',
                    style: TextStyle(color: palette.muted))
              else
                Wrap(
                  spacing: Space.s,
                  runSpacing: Space.xs,
                  children: [
                    ChoiceChip(
                      label: const Text('Belum ditentukan'),
                      selected: _staffId == null,
                      onSelected: (_) => setState(() => _staffId = null),
                    ),
                    for (final s in staff)
                      ChoiceChip(
                        avatar: Icon(biz.icon, size: 16),
                        label: Text(s.name),
                        selected: _staffId == s.id,
                        onSelected: (_) => setState(() => _staffId = s.id),
                      ),
                  ],
                ),
            ],
            if (_error != null) ...[
              const SizedBox(height: Space.s),
              Text(_error!, style: TextStyle(color: palette.danger, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: Space.xl),
            FilledButton(onPressed: () => _submit(staff), child: const Text('Simpan')),
          ],
        ),
      ),
    );
  }
}
