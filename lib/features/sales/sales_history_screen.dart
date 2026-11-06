import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ads/ads.dart';
import '../../app/providers.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/date_range.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/sale.dart';
import 'sale_tile.dart';

enum _DateFilter { all, today, last7, month, custom }

/// Riwayat transaksi, dikelompokkan per hari.
class SalesHistoryScreen extends ConsumerStatefulWidget {
  const SalesHistoryScreen({super.key});

  @override
  ConsumerState<SalesHistoryScreen> createState() => _SalesHistoryScreenState();
}

class _SalesHistoryScreenState extends ConsumerState<SalesHistoryScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _text = '';
  _DateFilter _date = _DateFilter.all;
  DayRange? _custom;
  PaymentMethod? _method;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  DayRange? get _range {
    final now = DateTime.now();
    return switch (_date) {
      _DateFilter.all => null,
      _DateFilter.today => ReportPeriod.today.rangeFor(now),
      _DateFilter.last7 => ReportPeriod.last7.rangeFor(now),
      _DateFilter.month => ReportPeriod.thisMonth.rangeFor(now),
      _DateFilter.custom => _custom,
    };
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
      saveText: 'Terapkan',
    );
    if (picked == null) return;
    setState(() {
      _date = _DateFilter.custom;
      _custom = DayRange.dates(picked.start, picked.end);
    });
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final query = SaleQuery(text: _text, start: range?.start, end: range?.end, method: _method);
    final sales = ref.watch(salesListProvider(query));
    final palette = context.palette;

    const dateLabels = {
      _DateFilter.all: 'Semua',
      _DateFilter.today: 'Hari ini',
      _DateFilter.last7: '7 hari',
      _DateFilter.month: 'Bulan ini',
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat transaksi')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.s),
            child: TextField(
              controller: _search,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                hintText: 'Cari nomor transaksi, mis. 0012',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: (t) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 250), () => setState(() => _text = t));
              },
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Space.page),
              children: [
                for (final e in dateLabels.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: Space.s),
                    child: ChoiceChip(
                      label: Text(e.value),
                      selected: _date == e.key,
                      onSelected: (_) => setState(() => _date = e.key),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(right: Space.s),
                  child: ChoiceChip(
                    avatar: const Icon(Icons.date_range_rounded, size: 18),
                    label: Text(_date == _DateFilter.custom && _custom != null ? _custom!.label : 'Pilih tanggal'),
                    selected: _date == _DateFilter.custom,
                    onSelected: (_) => _pickRange(),
                  ),
                ),
                const SizedBox(width: Space.s),
                for (final m in PaymentMethod.values)
                  Padding(
                    padding: const EdgeInsets.only(right: Space.s),
                    child: FilterChip(
                      avatar: Icon(paymentIcon(m), size: 18),
                      label: Text(m.label),
                      selected: _method == m,
                      onSelected: (v) => setState(() => _method = v ? m : null),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: sales.when(
              loading: () => const LoadingState(),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(salesListProvider(query))),
              data: (list) {
                if (list.isEmpty) {
                  return const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'Tidak ada transaksi',
                    message: 'Belum ada transaksi yang cocok dengan pencarian atau filter ini.',
                  );
                }
                // Kelompokkan per tanggal
                final groups = <DateTime, List<Sale>>{};
                for (final s in list) {
                  groups.putIfAbsent(startOfDay(s.createdAt), () => []).add(s);
                }
                final days = groups.keys.toList();
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: Space.xxl),
                  itemCount: days.length,
                  itemBuilder: (_, i) {
                    final day = days[i];
                    final items = groups[day]!;
                    final dayTotal = items.where((s) => !s.isVoided).fold<int>(0, (a, s) => a + s.total);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (i == 2)
                          const AdNativeCard(padding: EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.s)),
                        Container(
                          color: context.colors.surfaceContainer,
                          padding: const EdgeInsets.symmetric(horizontal: Space.page, vertical: Space.s),
                          child: Row(children: [
                            Text(dateLong(day), style: const TextStyle(fontWeight: FontWeight.w700)),
                            const Spacer(),
                            Text('${items.length} trx · ${rupiah(dayTotal)}',
                                style: TextStyle(color: palette.muted, fontWeight: FontWeight.w600)),
                          ]),
                        ),
                        for (var j = 0; j < items.length; j++) ...[
                          if (j > 0) const Divider(indent: 72),
                          SaleTile(sale: items[j]),
                        ],
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
