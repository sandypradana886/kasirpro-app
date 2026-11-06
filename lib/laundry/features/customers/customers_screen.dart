import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/phone.dart';
import '../../core/widgets/common.dart';
import 'customer_form_sheet.dart';

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _text = '';
  bool _debtOnly = false;

  @override
  void dispose() {
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(customerSearchProvider((text: _text, debtOnly: _debtOnly)));
    final palette = context.palette;

    return Scaffold(
      appBar: AppBar(title: const Text('Pelanggan')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-customers',
        onPressed: () async {
          final id = await showCustomerForm(context);
          if (id != null && context.mounted) context.push(Routes.customer(id));
        },
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Pelanggan'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.s),
          child: TextField(
            controller: _search,
            decoration:
                const InputDecoration(hintText: 'Cari nama atau nomor HP', prefixIcon: Icon(Icons.search_rounded)),
            onChanged: (t) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 250), () {
                if (mounted) setState(() => _text = t.trim());
              });
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.page),
          child: Row(children: [
            ChoiceChip(
                label: const Text('Semua'), selected: !_debtOnly, onSelected: (_) => setState(() => _debtOnly = false)),
            const SizedBox(width: Space.s),
            ChoiceChip(
              label: const Text('Punya piutang'),
              avatar: Icon(Icons.error_outline, size: 16, color: palette.warning),
              selected: _debtOnly,
              onSelected: (_) => setState(() => _debtOnly = true),
            ),
          ]),
        ),
        const SizedBox(height: Space.s),
        Expanded(
          child: list.when(
            loading: () => const LoadingState(),
            error: (e, _) => ErrorState(error: e),
            data: (items) {
              if (items.isEmpty) {
                return EmptyState(
                  icon: _debtOnly ? Icons.verified_rounded : Icons.people_outline_rounded,
                  title: _debtOnly ? 'Tidak ada piutang' : (_text.isEmpty ? 'Belum ada pelanggan' : 'Tidak ditemukan'),
                  message: _debtOnly
                      ? 'Semua pelanggan sudah melunasi tagihannya.'
                      : 'Pelanggan otomatis tersimpan saat menerima cucian.',
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(Space.page, Space.xs, Space.page, 100),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: Space.s),
                itemBuilder: (_, i) {
                  final c = items[i];
                  return AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.m),
                    onTap: () => context.push(Routes.customer(c.customer.id!)),
                    child: Row(children: [
                      InitialAvatar(name: c.customer.name, color: colorForName(c.customer.name)),
                      const SizedBox(width: Space.m),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(c.customer.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                          Text(
                            [
                              if (c.customer.phone.isNotEmpty) prettyPhone(c.customer.phone),
                              '${c.orderCount}× laundry',
                              if (c.lastOrderAt != null) 'terakhir ${dayMonth(c.lastOrderAt!)}',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: palette.muted, fontSize: 13),
                          ),
                        ]),
                      ),
                      const SizedBox(width: Space.s),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        if (c.outstanding > 0) StatusPill(label: rupiahCompact(c.outstanding), tone: Tone.warning),
                        if (c.activeOrders > 0) ...[
                          if (c.outstanding > 0) const SizedBox(height: 4),
                          StatusPill(label: '${c.activeOrders} aktif', tone: Tone.info),
                        ],
                      ]),
                    ]),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}
