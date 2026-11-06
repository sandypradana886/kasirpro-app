import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/service.dart';

/// Daftar layanan & harga. Layanan tidak dihapus permanen (nota lama tetap
/// utuh) — cukup dinonaktifkan agar tidak muncul saat terima cucian.
class ServicesScreen extends ConsumerWidget {
  const ServicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ref.watch(allServicesProvider);
    final palette = context.palette;

    return Scaffold(
      appBar: AppBar(title: const Text('Layanan & harga')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-service',
        onPressed: () => showServiceForm(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Layanan'),
      ),
      body: services.when(
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(error: e),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.price_change_outlined,
              title: 'Belum ada layanan',
              message: 'Tambahkan layanan kiloan, satuan, atau karpet beserta harganya.',
              actionLabel: 'Tambah layanan',
              onAction: () => showServiceForm(context),
            );
          }
          final groups = <ServiceGroup, List<LaundryService>>{};
          for (final s in list) {
            groups.putIfAbsent(s.group, () => []).add(s);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 100),
            children: [
              for (final g in ServiceGroup.values)
                if (groups[g] != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.xs, Space.l, 0, Space.s),
                    child: Text(g.label, style: context.text.titleSmall?.copyWith(color: palette.muted)),
                  ),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(children: [
                      for (final (i, s) in groups[g]!.indexed) ...[
                        if (i > 0) const Divider(indent: Space.l),
                        ListTile(
                          onTap: () => showServiceForm(context, service: s),
                          title: Text(
                            s.name,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: s.isActive ? null : palette.muted,
                              decoration: s.isActive ? null : TextDecoration.lineThrough,
                            ),
                          ),
                          subtitle: Text(
                            '${s.durationLabel}${s.minQty > 0 ? ' · min. ${qtyText(s.minQty)} ${s.unit.label}' : ''}'
                            '${s.isActive ? '' : ' · nonaktif'}',
                          ),
                          trailing: Text('${rupiah(s.price)}/${s.unit.label}',
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ]),
                  ),
                ],
            ],
          );
        },
      ),
    );
  }
}

Future<void> showServiceForm(BuildContext context, {LaundryService? service}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ServiceForm(service: service),
    );

class _ServiceForm extends ConsumerStatefulWidget {
  const _ServiceForm({this.service});
  final LaundryService? service;

  @override
  ConsumerState<_ServiceForm> createState() => _ServiceFormState();
}

class _ServiceFormState extends ConsumerState<_ServiceForm> {
  late final _name = TextEditingController(text: widget.service?.name ?? '');
  late final _price = TextEditingController(text: widget.service == null ? '' : thousands(widget.service!.price));
  late final _min = TextEditingController(
    text: widget.service == null || widget.service!.minQty == 0 ? '' : qtyText(widget.service!.minQty),
  );
  late ServiceUnit _unit = widget.service?.unit ?? ServiceUnit.kg;
  late int _hours = widget.service?.durationHours ?? 48;
  String? _error;

  static const _durations = [6, 12, 24, 48, 72, 96, 120, 168];

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _min.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      final base = widget.service ?? LaundryService(name: '', unit: _unit, price: 0);
      await ref.read(serviceRepositoryProvider).save(base.copyWith(
            name: _name.text,
            unit: _unit,
            price: parseMoney(_price.text),
            durationHours: _hours,
            minQty: _unit.decimal ? (parseQty(_min.text) ?? 0) : 0,
          ));
      ref.read(dataVersionProvider.notifier).bump();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _toggleActive() async {
    final s = widget.service!;
    await ref.read(serviceRepositoryProvider).setActive(s.id!, !s.isActive);
    ref.read(dataVersionProvider.notifier).bump();
    if (mounted) {
      Navigator.pop(context);
      showSnack(context, s.isActive ? '${s.name} dinonaktifkan' : '${s.name} diaktifkan lagi');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.service == null ? 'Layanan baru' : 'Ubah layanan', style: context.text.titleLarge),
          const SizedBox(height: Space.l),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nama layanan *', hintText: 'mis. Cuci Kering Setrika'),
          ),
          const SizedBox(height: Space.l),
          const Text('Satuan', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: Space.s),
          Wrap(spacing: Space.s, runSpacing: Space.s, children: [
            for (final u in ServiceUnit.values)
              ChoiceChip(label: Text(u.label), selected: _unit == u, onSelected: (_) => setState(() => _unit = u)),
          ]),
          const SizedBox(height: Space.l),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _price,
                keyboardType: TextInputType.number,
                inputFormatters: const [ThousandsInputFormatter()],
                decoration: InputDecoration(labelText: 'Harga *', prefixText: 'Rp ', suffixText: '/${_unit.label}'),
              ),
            ),
            if (_unit.decimal) ...[
              const SizedBox(width: Space.m),
              Expanded(
                child: TextField(
                  controller: _min,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: const [QtyInputFormatter(allowDecimal: true)],
                  decoration: InputDecoration(labelText: 'Minimal', suffixText: _unit.label, hintText: 'tanpa'),
                ),
              ),
            ],
          ]),
          const SizedBox(height: Space.l),
          const Text('Lama pengerjaan (reguler)', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: Space.s),
          Wrap(spacing: Space.s, runSpacing: Space.s, children: [
            for (final h in _durations)
              ChoiceChip(
                  label: Text(formatDuration(h)), selected: _hours == h, onSelected: (_) => setState(() => _hours = h)),
          ]),
          if (_error != null) ...[
            const SizedBox(height: Space.m),
            Text(_error!, style: TextStyle(color: palette.danger, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: Space.l),
          FilledButton(onPressed: _save, child: const Text('Simpan')),
          if (widget.service != null) ...[
            const SizedBox(height: Space.s),
            TextButton(
              onPressed: _toggleActive,
              style: TextButton.styleFrom(foregroundColor: widget.service!.isActive ? palette.danger : null),
              child: Text(widget.service!.isActive ? 'Nonaktifkan layanan' : 'Aktifkan lagi'),
            ),
          ],
        ]),
      ),
    );
  }
}
