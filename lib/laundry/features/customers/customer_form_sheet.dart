import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/phone.dart';
import '../../core/widgets/common.dart';
import '../../data/models/customer.dart';

/// Tambah / ubah pelanggan. Mengembalikan id pelanggan bila disimpan.
Future<int?> showCustomerForm(BuildContext context, {Customer? customer}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (_) => _CustomerForm(customer: customer),
  );
}

class _CustomerForm extends ConsumerStatefulWidget {
  const _CustomerForm({this.customer});
  final Customer? customer;

  @override
  ConsumerState<_CustomerForm> createState() => _CustomerFormState();
}

class _CustomerFormState extends ConsumerState<_CustomerForm> {
  late final _name = TextEditingController(text: widget.customer?.name ?? '');
  late final _phone = TextEditingController(text: widget.customer?.phone ?? '');
  late final _address = TextEditingController(text: widget.customer?.address ?? '');
  late final _note = TextEditingController(text: widget.customer?.note ?? '');
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _address, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_phone.text.trim().isNotEmpty && waNumber(_phone.text) == null) {
      setState(() => _error = 'Nomor HP sepertinya kurang lengkap.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final base = widget.customer ?? const Customer(name: '');
      final id = await ref.read(customerRepositoryProvider).save(base.copyWith(
            name: _name.text,
            phone: _phone.text,
            address: _address.text.trim(),
            note: _note.text.trim(),
          ));
      ref.read(dataVersionProvider.notifier).bump();
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.customer == null ? 'Pelanggan baru' : 'Ubah pelanggan',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: Space.l),
          TextField(
            controller: _name,
            autofocus: widget.customer == null,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nama *', hintText: 'mis. Bu Ani, Kos Melati'),
          ),
          const SizedBox(height: Space.m),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Nomor WhatsApp', hintText: '0812…'),
          ),
          const SizedBox(height: Space.m),
          TextField(
            controller: _address,
            textCapitalization: TextCapitalization.sentences,
            maxLines: 2,
            minLines: 1,
            decoration: const InputDecoration(labelText: 'Alamat (untuk antar-jemput)'),
          ),
          const SizedBox(height: Space.m),
          TextField(
            controller: _note,
            textCapitalization: TextCapitalization.sentences,
            decoration:
                const InputDecoration(labelText: 'Catatan', hintText: 'mis. suka parfum lavender, langganan bulanan'),
          ),
          if (_error != null) ...[
            const SizedBox(height: Space.m),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: Space.l),
          FilledButton(onPressed: _saving ? null : _save, child: const Text('Simpan')),
        ]),
      ),
    );
  }
}

/// Konfirmasi lalu hapus pelanggan (hanya yang belum punya nota).
Future<bool> deleteCustomer(BuildContext context, WidgetRef ref, Customer c) async {
  final ok = await confirmAction(
    context,
    title: 'Hapus ${c.name}?',
    message: 'Pelanggan tanpa riwayat nota akan dihapus.',
    confirmLabel: 'Hapus',
    destructive: true,
    icon: Icons.person_remove_outlined,
  );
  if (!ok) return false;
  try {
    await ref.read(customerRepositoryProvider).delete(c.id!);
    ref.read(dataVersionProvider.notifier).bump();
    return true;
  } catch (e) {
    if (context.mounted) showSnack(context, friendlyError(e), error: true);
    return false;
  }
}
