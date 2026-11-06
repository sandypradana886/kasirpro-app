import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/date_range.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/expense.dart';

/// Pencatatan biaya operasional per bulan, supaya laba kas di laporan nyata.
class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  DayRange get _range => DayRange(_month, DateTime(_month.year, _month.month + 1));

  void _shift(int delta) => setState(() => _month = DateTime(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(expensesProvider(_range));
    final palette = context.palette;
    final now = DateTime.now();
    final isCurrent = _month.year == now.year && _month.month == now.month;

    return Scaffold(
      appBar: AppBar(title: const Text('Pengeluaran')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-expense',
        onPressed: () => showExpenseForm(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Catat pengeluaran'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.s),
          child: Row(children: [
            IconButton(
                tooltip: 'Bulan sebelumnya', onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left_rounded)),
            Expanded(
              child: Text(DateFormat('MMMM y', 'id_ID').format(_month),
                  textAlign: TextAlign.center, style: context.text.titleMedium),
            ),
            IconButton(
              tooltip: 'Bulan berikutnya',
              onPressed: isCurrent ? null : () => _shift(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ]),
        ),
        Expanded(
          child: list.when(
            loading: () => const LoadingState(),
            error: (e, _) => ErrorState(error: e),
            data: (items) {
              final total = items.fold<int>(0, (a, e) => a + e.amount);
              return ListView(
                padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 100),
                children: [
                  AppCard(
                    child: Row(children: [
                      Icon(Icons.trending_down_rounded, color: palette.danger),
                      const SizedBox(width: Space.m),
                      Text('Total bulan ini', style: TextStyle(color: palette.muted)),
                      const Spacer(),
                      Text(rupiah(total), style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                    ]),
                  ),
                  const SizedBox(height: Space.m),
                  if (items.isEmpty)
                    const EmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: 'Belum ada pengeluaran',
                      message:
                          'Catat deterjen, pewangi, listrik, air, gaji, dan biaya lain agar laba di laporan akurat.',
                    )
                  else
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(children: [
                        for (final (i, e) in items.indexed) ...[
                          if (i > 0) const Divider(indent: Space.l),
                          ListTile(
                            onTap: () => showExpenseForm(context, expense: e),
                            title: Text(e.category, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text([dateShort(e.spentAt), if (e.note.isNotEmpty) e.note].join(' · '),
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: Text(rupiah(e.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ]),
                    ),
                ],
              );
            },
          ),
        ),
      ]),
    );
  }
}

Future<void> showExpenseForm(BuildContext context, {Expense? expense}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ExpenseForm(expense: expense),
    );

class _ExpenseForm extends ConsumerStatefulWidget {
  const _ExpenseForm({this.expense});
  final Expense? expense;

  @override
  ConsumerState<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends ConsumerState<_ExpenseForm> {
  late String _category = widget.expense?.category ?? kExpenseCategories.first;
  late final _amount = TextEditingController(text: widget.expense == null ? '' : thousands(widget.expense!.amount));
  late final _note = TextEditingController(text: widget.expense?.note ?? '');
  late DateTime _date = widget.expense?.spentAt ?? DateTime.now();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      await ref.read(expenseRepositoryProvider).save(Expense(
            id: widget.expense?.id,
            category: _category,
            amount: parseMoney(_amount.text),
            note: _note.text.trim(),
            spentAt: _date,
          ));
      ref.read(dataVersionProvider.notifier).bump();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _delete() async {
    final ok = await confirmAction(
      context,
      title: 'Hapus pengeluaran?',
      message: '$_category ${rupiah(widget.expense!.amount)} akan dihapus dari catatan.',
      confirmLabel: 'Hapus',
      destructive: true,
    );
    if (!ok) return;
    await ref.read(expenseRepositoryProvider).delete(widget.expense!.id!);
    ref.read(dataVersionProvider.notifier).bump();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.expense == null ? 'Catat pengeluaran' : 'Ubah pengeluaran', style: context.text.titleLarge),
          const SizedBox(height: Space.l),
          Wrap(spacing: Space.s, runSpacing: Space.s, children: [
            for (final c in kExpenseCategories)
              ChoiceChip(label: Text(c), selected: _category == c, onSelected: (_) => setState(() => _category = c)),
          ]),
          const SizedBox(height: Space.l),
          TextField(
            controller: _amount,
            autofocus: widget.expense == null,
            keyboardType: TextInputType.number,
            inputFormatters: const [ThousandsInputFormatter()],
            style: context.text.headlineSmall,
            decoration: const InputDecoration(labelText: 'Nominal', prefixText: 'Rp '),
          ),
          const SizedBox(height: Space.m),
          TextField(
            controller: _note,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Keterangan (opsional)', hintText: 'mis. deterjen cair 20 L'),
          ),
          const SizedBox(height: Space.s),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: Text(dateLong(_date)),
            trailing: const Text('Ubah'),
            onTap: () async {
              final now = DateTime.now();
              final d = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(now.year - 2),
                lastDate: now,
              );
              if (d != null) setState(() => _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute));
            },
          ),
          if (_error != null)
            Text(_error!, style: TextStyle(color: context.palette.danger, fontWeight: FontWeight.w600)),
          const SizedBox(height: Space.m),
          Row(children: [
            if (widget.expense != null) ...[
              IconButton.outlined(
                tooltip: 'Hapus',
                onPressed: _delete,
                icon: Icon(Icons.delete_outline_rounded, color: context.palette.danger),
              ),
              const SizedBox(width: Space.s),
            ],
            Expanded(child: FilledButton(onPressed: _save, child: const Text('Simpan'))),
          ]),
        ]),
      ),
    );
  }
}
