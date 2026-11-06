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
import '../../core/utils/phone.dart';
import '../../core/widgets/common.dart';
import '../../data/models/customer.dart';
import '../../data/models/order.dart';
import '../../data/models/service.dart';
import '../../data/models/store_settings.dart';
import '../../data/repositories/order_repository.dart';
import '../../domain/discount.dart';
import '../../domain/pricing.dart';
import '../orders/order_detail_screen.dart' show pickDateTime;
import '../orders/payment_sheet.dart';
import 'service_qty_sheet.dart';

/// Catatan kondisi yang paling sering ditulis petugas laundry.
const _conditionChips = [
  'Ada noda',
  'Mudah luntur',
  'Pisahkan putih',
  'Jangan diperas',
  'Kancing lepas',
  'Ada robekan'
];

/// Terima cucian: satu layar, dari atas ke bawah mengikuti urutan kerja di
/// meja: pelanggan → timbang & pilih layanan → kecepatan → detail → bayar.
class NewOrderScreen extends ConsumerStatefulWidget {
  const NewOrderScreen({super.key, this.customerId});
  final int? customerId;

  @override
  ConsumerState<NewOrderScreen> createState() => _NewOrderScreenState();
}

class _NewOrderScreenState extends ConsumerState<NewOrderScreen> {
  // Pelanggan
  CustomerSummary? _picked;
  bool _newCustomer = false;
  final _customerSearch = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();

  // Layanan
  final List<DraftLine> _lines = [];
  OrderSpeed _speed = OrderSpeed.regular;
  DateTime? _dueOverride;

  // Detail
  final _pieces = TextEditingController();
  String _perfume = '';
  final _note = TextEditingController();
  final _delivery = TextEditingController();
  final _discount = TextEditingController();
  bool _discountPercent = false;
  bool _showExtras = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = ref.read(settingsProvider);
    if (s.perfumes.isNotEmpty) _perfume = s.perfumes.first;
    if (widget.customerId != null) {
      ref.read(customerRepositoryProvider).summary(widget.customerId!).then((c) {
        if (mounted && c != null) setState(() => _picked = c);
      });
    }
  }

  @override
  void dispose() {
    for (final c in [_customerSearch, _name, _phone, _pieces, _note, _delivery, _discount]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _dirty => _lines.isNotEmpty || _name.text.isNotEmpty || _picked != null;

  Customer? get _customer {
    if (_picked != null) return _picked!.customer;
    if (_newCustomer && _name.text.trim().isNotEmpty) {
      return Customer(name: _name.text.trim(), phone: _phone.text.trim());
    }
    return null;
  }

  Discount get _discountValue {
    final v = parseMoney(_discount.text);
    if (v <= 0) return const Discount.none();
    return _discountPercent ? Discount.percent(v.clamp(0, 100)) : Discount.nominal(v);
  }

  PriceBreakdown _price(StoreSettings s) => Pricing.compute(
        lines: _lines,
        speed: _speed,
        settings: s,
        discount: _discountValue,
        deliveryFee: parseMoney(_delivery.text),
      );

  DateTime _due(StoreSettings s) =>
      _dueOverride ?? Pricing.dueDate(receivedAt: DateTime.now(), lines: _lines, speed: _speed, settings: s);

  Future<void> _editService(LaundryService service) async {
    final idx = _lines.indexWhere((l) => l.service.id == service.id);
    final result = await showServiceQtySheet(context, service: service, existing: idx >= 0 ? _lines[idx] : null);
    if (result == null || !mounted) return;
    setState(() {
      if (result.remove && idx >= 0) {
        _lines.removeAt(idx);
      } else if (result.line != null) {
        if (idx >= 0) {
          _lines[idx] = result.line!;
        } else {
          _lines.add(result.line!);
        }
        HapticFeedback.lightImpact();
      }
    });
  }

  void _toggleCondition(String c) {
    final parts = _note.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    parts.contains(c) ? parts.remove(c) : parts.add(c);
    setState(() => _note.text = parts.join(', '));
  }

  Future<void> _submit() async {
    final settings = ref.read(settingsProvider);
    final customer = _customer;
    if (customer == null) {
      showSnack(context, 'Pilih atau isi nama pelanggan dulu.', error: true);
      return;
    }
    if (_lines.isEmpty) {
      showSnack(context, 'Tambahkan minimal satu layanan.', error: true);
      return;
    }
    if (_newCustomer && _phone.text.trim().isNotEmpty && waNumber(_phone.text) == null) {
      showSnack(context, 'Nomor HP sepertinya kurang lengkap.', error: true);
      return;
    }
    final price = _price(settings);
    final pay = await showPaySheet(
      context,
      mode: PaySheetMode.intake,
      total: price.total,
      remaining: price.total,
      subtitle: '${customer.name} · ${_lines.length} layanan',
    );
    if (pay == null || !mounted) return;

    setState(() => _saving = true);
    try {
      final id = await ref.read(orderRepositoryProvider).create(NewOrderInput(
            customer: customer,
            lines: List.of(_lines),
            speed: _speed,
            dueAt: _due(settings),
            price: price,
            pieceCount: int.tryParse(_pieces.text),
            perfume: _perfume,
            note: _note.text,
            payment: pay.payment,
          ));
      HapticFeedback.mediumImpact();
      ref.read(dataVersionProvider.notifier).bump();
      if (mounted) context.pushReplacement(Routes.orderSuccess(id));
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final services = ref.watch(servicesProvider);
    final price = _price(settings);
    final palette = context.palette;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final ok = await confirmAction(
          context,
          title: 'Buang nota ini?',
          message: 'Data yang sudah diisi belum disimpan.',
          confirmLabel: 'Buang',
          destructive: true,
        );
        if (ok && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Terima cucian')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl),
          children: [
            _StepTitle(number: 1, title: 'Pelanggan', done: _customer != null),
            _customerSection(context),
            const SizedBox(height: Space.xl),
            _StepTitle(number: 2, title: 'Layanan', done: _lines.isNotEmpty),
            ..._selectedLines(context),
            services.when(
              loading: () => const Padding(padding: EdgeInsets.all(Space.l), child: LoadingState()),
              error: (e, _) => ErrorState(error: e),
              data: (list) => _servicePicker(context, list),
            ),
            const SizedBox(height: Space.xl),
            const _StepTitle(number: 3, title: 'Kecepatan & estimasi', done: true),
            _speedSection(context, settings),
            const SizedBox(height: Space.xl),
            const _StepTitle(number: 4, title: 'Detail cucian', done: true, optional: true),
            _detailSection(context, settings),
            const SizedBox(height: Space.l),
            if (!_showExtras)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _showExtras = true),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Diskon / ongkos antar-jemput'),
                ),
              )
            else
              _extrasSection(context),
          ],
        ),
        bottomNavigationBar: _BottomBar(
          price: price,
          speed: _speed,
          saving: _saving,
          enabled: _lines.isNotEmpty && _customer != null,
          onSubmit: _submit,
          palette: palette,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Pelanggan
  // ---------------------------------------------------------------------------

  Widget _customerSection(BuildContext context) {
    final palette = context.palette;
    if (_picked != null) {
      final c = _picked!;
      return AppCard(
        padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.s, Space.m),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            InitialAvatar(name: c.customer.name, color: colorForName(c.customer.name), size: 40),
            const SizedBox(width: Space.m),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.customer.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                Text(
                  [
                    if (c.customer.phone.isNotEmpty) prettyPhone(c.customer.phone),
                    c.orderCount == 0 ? 'pelanggan baru' : '${c.orderCount}× laundry',
                  ].join(' · '),
                  style: TextStyle(color: palette.muted, fontSize: 13),
                ),
              ]),
            ),
            TextButton(onPressed: () => setState(() => _picked = null), child: const Text('Ganti')),
          ]),
          if (c.outstanding > 0 || c.activeOrders > 0) ...[
            const SizedBox(height: Space.s),
            Wrap(spacing: Space.s, children: [
              if (c.outstanding > 0)
                StatusPill(label: 'Piutang ${rupiah(c.outstanding)}', tone: Tone.warning, icon: Icons.error_outline),
              if (c.activeOrders > 0) StatusPill(label: '${c.activeOrders} cucian belum diambil', tone: Tone.info),
            ]),
          ],
        ]),
      );
    }

    if (_newCustomer) {
      return AppCard(
        child: Column(children: [
          TextField(
            controller: _name,
            autofocus: _name.text.isEmpty,
            textCapitalization: TextCapitalization.words,
            decoration:
                const InputDecoration(labelText: 'Nama pelanggan *', prefixIcon: Icon(Icons.person_outline_rounded)),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Space.m),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Nomor WhatsApp',
              hintText: '0812…',
              helperText: 'Untuk kirim nota & kabar cucian siap',
              prefixIcon: Icon(Icons.chat_outlined),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() {
                _newCustomer = false;
                _name.clear();
                _phone.clear();
              }),
              child: const Text('Cari pelanggan lama'),
            ),
          ),
        ]),
      );
    }

    final q = _customerSearch.text.trim();
    final results = ref.watch(customerSearchProvider((text: q, debtOnly: false)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _customerSearch,
          decoration: const InputDecoration(
            hintText: 'Cari nama atau nomor HP',
            prefixIcon: Icon(Icons.search_rounded),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Space.s),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            ListTile(
              leading: CircleAvatar(
                backgroundColor: context.colors.primaryContainer,
                child: Icon(Icons.person_add_alt_1_rounded, color: context.colors.onPrimaryContainer),
              ),
              title: Text(q.isEmpty ? 'Pelanggan baru' : 'Pelanggan baru "$q"',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              onTap: () => setState(() {
                _newCustomer = true;
                final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
                if (digits.length >= 6 && digits.length == q.replaceAll(RegExp(r'[\s\-+]'), '').length) {
                  _phone.text = q;
                } else {
                  _name.text = q;
                }
              }),
            ),
            ...results.maybeWhen(
              data: (list) => [
                for (final c in list.take(q.isEmpty ? 4 : 6)) ...[
                  const Divider(indent: 72),
                  ListTile(
                    leading: InitialAvatar(name: c.customer.name, color: colorForName(c.customer.name), size: 40),
                    title: Text(c.customer.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      [
                        if (c.customer.phone.isNotEmpty) prettyPhone(c.customer.phone),
                        if (c.outstanding > 0) 'piutang ${rupiahCompact(c.outstanding)}',
                      ].join(' · '),
                    ),
                    trailing:
                        c.orderCount > 0 ? Text('${c.orderCount}×', style: TextStyle(color: palette.muted)) : null,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      FocusScope.of(context).unfocus();
                      setState(() => _picked = c);
                    },
                  ),
                ],
              ],
              orElse: () => const [],
            ),
          ]),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Layanan
  // ---------------------------------------------------------------------------

  List<Widget> _selectedLines(BuildContext context) {
    if (_lines.isEmpty) return const [];
    final palette = context.palette;
    return [
      AppCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (final (i, l) in _lines.indexed) ...[
            if (i > 0) const Divider(indent: Space.l),
            ListTile(
              onTap: () => _editService(l.service),
              title: Text(l.service.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                '${qtyText(l.qty)} ${l.service.unit.label}'
                '${l.minimumApplied ? ' → ditagih ${qtyText(l.chargedQty)}' : ''}'
                ' × ${rupiah(l.service.price)}'
                '${l.note.isNotEmpty ? '\n${l.note}' : ''}',
                style: TextStyle(color: l.minimumApplied ? palette.warning : null),
              ),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(rupiah(l.lineTotal), style: const TextStyle(fontWeight: FontWeight.w800)),
                IconButton(
                  tooltip: 'Hapus',
                  onPressed: () => setState(() => _lines.removeAt(i)),
                  icon: Icon(Icons.close_rounded, color: palette.muted, size: 20),
                ),
              ]),
            ),
          ],
        ]),
      ),
      const SizedBox(height: Space.m),
    ];
  }

  Widget _servicePicker(BuildContext context, List<LaundryService> services) {
    if (services.isEmpty) {
      return EmptyState(
        compact: true,
        icon: Icons.price_change_outlined,
        title: 'Belum ada layanan',
        message: 'Tambahkan daftar layanan & harga dulu.',
        actionLabel: 'Atur layanan',
        onAction: () => context.push(Routes.services),
      );
    }
    final groups = <ServiceGroup, List<LaundryService>>{};
    for (final s in services) {
      groups.putIfAbsent(s.group, () => []).add(s);
    }
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final g in ServiceGroup.values)
          if (groups[g] != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: Space.xs, bottom: Space.s),
              child: Text(g.label, style: TextStyle(color: palette.muted, fontWeight: FontWeight.w700, fontSize: 13)),
            ),
            LayoutBuilder(builder: (context, box) {
              final cols = box.maxWidth > 520 ? 3 : 2;
              final w = (box.maxWidth - Space.s * (cols - 1)) / cols;
              return Wrap(
                spacing: Space.s,
                runSpacing: Space.s,
                children: [
                  for (final s in groups[g]!)
                    SizedBox(
                      width: w,
                      child: _ServiceButton(
                        service: s,
                        selected: _lines.any((l) => l.service.id == s.id),
                        onTap: () => _editService(s),
                      ),
                    ),
                ],
              );
            }),
            const SizedBox(height: Space.s),
          ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Kecepatan
  // ---------------------------------------------------------------------------

  Widget _speedSection(BuildContext context, StoreSettings s) {
    final palette = context.palette;
    final due = _due(s);
    String sub(OrderSpeed sp) => switch (sp) {
          OrderSpeed.regular => 'harga normal',
          OrderSpeed.kilat => '+${s.kilatPercent}% · ${s.kilatHours} jam',
          OrderSpeed.express => '+${s.expressPercent}% · ${s.expressHours} jam',
        };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          for (final sp in OrderSpeed.values) ...[
            if (sp != OrderSpeed.regular) const SizedBox(width: Space.s),
            Expanded(
              child: _SpeedButton(
                label: sp.label,
                sub: sub(sp),
                selected: _speed == sp,
                onTap: () => setState(() {
                  _speed = sp;
                  _dueOverride = null;
                }),
              ),
            ),
          ],
        ]),
        const SizedBox(height: Space.s),
        AppCard(
          onTap: () async {
            final picked = await pickDateTime(context, due);
            if (picked != null) setState(() => _dueOverride = picked);
          },
          padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.m),
          child: Row(children: [
            Icon(Icons.event_available_rounded, color: context.colors.primary),
            const SizedBox(width: Space.m),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Estimasi selesai${_dueOverride != null ? ' (diubah)' : ''}',
                    style: TextStyle(color: palette.muted, fontSize: 13)),
                Text('${dateLong(due)}, ${timeText(due)}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
            Text('Ubah', style: TextStyle(color: context.colors.primary, fontWeight: FontWeight.w700)),
          ]),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 4. Detail
  // ---------------------------------------------------------------------------

  Widget _detailSection(BuildContext context, StoreSettings s) {
    final palette = context.palette;
    final pieces = int.tryParse(_pieces.text) ?? 0;
    final notes = _note.text.split(',').map((e) => e.trim()).toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Jumlah potong', style: TextStyle(fontWeight: FontWeight.w700)),
              Text('Dihitung bersama pelanggan agar tidak ada yang tertukar/hilang',
                  style: TextStyle(color: palette.muted, fontSize: 12.5)),
            ]),
          ),
          QtyStepper(
            label: pieces == 0 ? '–' : '$pieces',
            onMinus: () => setState(() => _pieces.text = pieces <= 1 ? '' : '${pieces - 1}'),
            onPlus: () => setState(() => _pieces.text = '${pieces + 1}'),
            onTapLabel: () async {
              final t = await promptText(context, title: 'Jumlah potong', initial: _pieces.text, hint: 'mis. 24');
              if (t != null) setState(() => _pieces.text = t.replaceAll(RegExp(r'[^0-9]'), ''));
            },
          ),
        ]),
        if (s.perfumes.isNotEmpty) ...[
          const SizedBox(height: Space.l),
          const Text('Parfum', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: Space.s),
          Wrap(spacing: Space.s, runSpacing: Space.s, children: [
            for (final p in s.perfumes)
              ChoiceChip(
                avatar: const Icon(Icons.spa_outlined, size: 16),
                label: Text(p),
                selected: _perfume == p,
                onSelected: (_) => setState(() => _perfume = p),
              ),
          ]),
        ],
        const SizedBox(height: Space.l),
        const Text('Kondisi & catatan', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: Space.s),
        Wrap(spacing: Space.s, runSpacing: Space.s, children: [
          for (final c in _conditionChips)
            FilterChip(label: Text(c), selected: notes.contains(c), onSelected: (_) => _toggleCondition(c)),
        ]),
        const SizedBox(height: Space.s),
        TextField(
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          maxLines: 2,
          minLines: 1,
          decoration: const InputDecoration(hintText: 'Catatan lain (opsional)'),
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }

  Widget _extrasSection(BuildContext context) {
    return AppCard(
      child: Column(children: [
        TextField(
          controller: _delivery,
          keyboardType: TextInputType.number,
          inputFormatters: const [ThousandsInputFormatter()],
          decoration: const InputDecoration(
            labelText: 'Ongkos antar / jemput',
            prefixText: 'Rp ',
            prefixIcon: Icon(Icons.delivery_dining_outlined),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Space.m),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _discount,
              keyboardType: TextInputType.number,
              inputFormatters: [
                _discountPercent ? FilteringTextInputFormatter.digitsOnly : const ThousandsInputFormatter()
              ],
              decoration: InputDecoration(
                labelText: 'Diskon',
                prefixText: _discountPercent ? null : 'Rp ',
                suffixText: _discountPercent ? '%' : null,
                prefixIcon: const Icon(Icons.sell_outlined),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: Space.s),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Rp')),
              ButtonSegment(value: true, label: Text('%'))
            ],
            selected: {_discountPercent},
            onSelectionChanged: (v) => setState(() {
              _discountPercent = v.first;
              _discount.clear();
            }),
          ),
        ]),
      ]),
    );
  }
}

class _StepTitle extends StatelessWidget {
  const _StepTitle({required this.number, required this.title, required this.done, this.optional = false});
  final int number;
  final String title;
  final bool done;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Space.s, bottom: Space.s),
      child: Row(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done && !optional ? context.colors.primary : context.colors.surfaceContainerHigh,
          ),
          child: done && !optional
              ? Icon(Icons.check_rounded, size: 15, color: context.colors.onPrimary)
              : Text('$number',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: context.palette.muted)),
        ),
        const SizedBox(width: Space.s),
        Text(title, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        if (optional) ...[
          const SizedBox(width: Space.s),
          Text('opsional', style: TextStyle(color: context.palette.muted, fontSize: 12.5)),
        ],
      ]),
    );
  }
}

class _ServiceButton extends StatelessWidget {
  const _ServiceButton({required this.service, required this.selected, required this.onTap});
  final LaundryService service;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: selected ? context.colors.primary : context.colors.surface,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: selected ? context.colors.primary : palette.line),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.md),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Space.m),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(service.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, color: selected ? context.colors.onPrimary : null)),
                ),
                if (selected) Icon(Icons.check_circle_rounded, size: 18, color: context.colors.onPrimary),
              ]),
              const SizedBox(height: 2),
              Text('${rupiah(service.price)}/${service.unit.label}',
                  style: TextStyle(
                      color: selected ? context.colors.onPrimary.withValues(alpha: 0.85) : palette.muted,
                      fontSize: 12.5)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _SpeedButton extends StatelessWidget {
  const _SpeedButton({required this.label, required this.sub, required this.selected, required this.onTap});
  final String label;
  final String sub;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: selected ? context.colors.primary : context.colors.surface,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: selected ? context.colors.primary : context.palette.line),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.md),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.m, horizontal: Space.xs),
            child: Column(children: [
              Text(label,
                  style: TextStyle(fontWeight: FontWeight.w800, color: selected ? context.colors.onPrimary : null)),
              Text(sub,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 11.5,
                      color: selected ? context.colors.onPrimary.withValues(alpha: 0.85) : context.palette.muted)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.price,
    required this.speed,
    required this.saving,
    required this.enabled,
    required this.onSubmit,
    required this.palette,
  });

  final PriceBreakdown price;
  final OrderSpeed speed;
  final bool saving;
  final bool enabled;
  final VoidCallback onSubmit;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final details = [
      if (price.speedFee > 0) '${speed.label} +${rupiahCompact(price.speedFee)}',
      if (price.discountAmount > 0) 'diskon −${rupiahCompact(price.discountAmount)}',
      if (price.deliveryFee > 0) 'antar +${rupiahCompact(price.deliveryFee)}',
    ];
    return Material(
      color: context.colors.surface,
      elevation: 8,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.page, Space.m, Space.page, Space.m),
          child: Row(children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Total', style: TextStyle(color: palette.muted, fontSize: 13)),
                  AnimatedAmount(
                      value: price.total,
                      format: rupiah,
                      style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                  if (details.isNotEmpty)
                    Text(details.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: palette.muted, fontSize: 12)),
                ],
              ),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, TouchSize.hero)),
              onPressed: enabled && !saving ? onSubmit : null,
              icon: saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Icon(Icons.arrow_forward_rounded),
              label: const Text('Lanjut bayar'),
            ),
          ]),
        ),
      ),
    );
  }
}
