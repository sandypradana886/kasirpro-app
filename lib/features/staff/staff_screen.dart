import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/business/business.dart';
import '../../app/providers.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/staff.dart';

/// Daftar karyawan (stylist, kapster, terapis) beserta persen komisinya.
class StaffScreen extends ConsumerWidget {
  const StaffScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staff = ref.watch(staffListProvider);
    final palette = context.palette;
    return Scaffold(
      appBar: AppBar(title: Text('${biz.staffTitle} & komisi')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showStaffSheet(context),
        icon: const Icon(Icons.person_add_alt_rounded),
        label: Text('Tambah ${biz.staffLower}'),
      ),
      body: staff.when(
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(staffListProvider)),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.groups_outlined,
              title: 'Belum ada ${biz.staffLower}',
              message: 'Tambahkan ${biz.staffLower} agar setiap jasa tercatat siapa yang mengerjakan dan komisinya.',
              actionLabel: 'Tambah ${biz.staffLower}',
              onAction: () => showStaffSheet(context),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, 120),
            itemCount: list.length + 1,
            separatorBuilder: (_, __) => const SizedBox(height: Space.s),
            itemBuilder: (_, i) {
              if (i == 0) {
                return Text(
                  'Komisi = nilai item (setelah diskon item) × persen komisi. Rekapnya ada di tab Laporan.',
                  style: TextStyle(color: palette.muted, fontSize: 13),
                );
              }
              final s = list[i - 1];
              return AppCard(
                padding: EdgeInsets.zero,
                onTap: () => showStaffSheet(context, staff: s),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: s.isActive ? context.colors.primaryContainer : context.colors.surfaceContainer,
                    foregroundColor: s.isActive ? context.colors.onPrimaryContainer : palette.muted,
                    child: Text(s.name.characters.first.toUpperCase(),
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                  title: Text(s.name,
                      style: TextStyle(fontWeight: FontWeight.w700, color: s.isActive ? null : palette.muted)),
                  subtitle: Text([if (s.phone != null) s.phone!, if (!s.isActive) 'Nonaktif'].join(' · ')),
                  trailing: StatusPill(
                    label: 'Komisi ${qtyText(s.commissionPercent)}%',
                    tone: s.isActive ? Tone.success : Tone.neutral,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Tambah / ubah karyawan.
Future<void> showStaffSheet(BuildContext context, {Staff? staff}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _StaffSheet(staff: staff),
  );
}

class _StaffSheet extends ConsumerStatefulWidget {
  const _StaffSheet({this.staff});
  final Staff? staff;

  @override
  ConsumerState<_StaffSheet> createState() => _StaffSheetState();
}

class _StaffSheetState extends ConsumerState<_StaffSheet> {
  late final _name = TextEditingController(text: widget.staff?.name ?? '');
  late final _phone = TextEditingController(text: widget.staff?.phone ?? '');
  late final _commission =
      TextEditingController(text: widget.staff == null ? '30' : qtyText(widget.staff!.commissionPercent));
  late bool _active = widget.staff?.isActive ?? true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _commission.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final pct = _commission.text.trim().isEmpty ? 0.0 : parseQty(_commission.text);
    if (pct == null) {
      setState(() => _error = 'Komisi tidak valid.');
      return;
    }
    setState(() => _saving = true);
    final repo = ref.read(staffRepositoryProvider);
    try {
      final base = widget.staff ?? Staff(name: '', createdAt: DateTime.now());
      final next = base.copyWith(name: _name.text, phone: _phone.text, commissionPercent: pct, isActive: _active);
      if (widget.staff == null) {
        await repo.create(next);
      } else {
        await repo.update(next);
      }
      ref.read(dataVersionProvider.notifier).bump();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(context).bottom + Space.xl),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.staff == null ? '${biz.staffTitle} baru' : 'Ubah ${biz.staffLower}',
                style: context.text.titleLarge),
            const SizedBox(height: Space.l),
            TextField(
              controller: _name,
              autofocus: widget.staff == null,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nama *', prefixIcon: Icon(Icons.person_outline_rounded)),
            ),
            const SizedBox(height: Space.m),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'No. HP (opsional)', prefixIcon: Icon(Icons.phone_outlined)),
            ),
            const SizedBox(height: Space.m),
            TextField(
              controller: _commission,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: const [QtyInputFormatter(allowDecimal: true)],
              decoration: const InputDecoration(
                labelText: 'Komisi per jasa',
                suffixText: '%',
                helperText: 'Dari nilai jasa setelah diskon. Isi 0 bila tanpa komisi.',
                prefixIcon: Icon(Icons.percent_rounded),
              ),
            ),
            if (widget.staff != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Aktif'),
                subtitle: Text('${biz.staffTitle} nonaktif tidak muncul saat memilih; riwayatnya tetap tersimpan.'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            if (_error != null) ...[
              const SizedBox(height: Space.s),
              Text(_error!, style: TextStyle(color: palette.danger, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: Space.xl),
            FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Menyimpan…' : 'Simpan')),
          ],
        ),
      ),
    );
  }
}
