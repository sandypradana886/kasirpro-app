import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/launcher.dart';
import '../../core/utils/phone.dart';
import '../../core/widgets/common.dart';
import '../../data/models/order.dart';
import '../../data/models/store_settings.dart';
import '../../domain/nota.dart';
import '../../domain/wa_messages.dart';

/// Pesan yang paling relevan untuk status nota saat ini, urut dari yang
/// paling mungkin dipakai.
List<WaMessageKind> suggestedMessages(LaundryOrder o) => switch (o.status) {
      OrderStatus.received || OrderStatus.washing => [
          WaMessageKind.nota,
          if (o.remaining > 0) WaMessageKind.bill,
        ],
      OrderStatus.ready => [
          WaMessageKind.ready,
          WaMessageKind.reminder,
          if (o.remaining > 0) WaMessageKind.bill,
          WaMessageKind.nota,
        ],
      OrderStatus.done => [
          WaMessageKind.thanks,
          if (o.remaining > 0) WaMessageKind.bill,
          WaMessageKind.nota,
        ],
      OrderStatus.cancelled => [WaMessageKind.nota],
    };

/// Pratinjau pesan lalu buka WhatsApp. [initial] langsung memilih jenis pesan.
Future<void> showWaSheet(BuildContext context, LaundryOrder order, StoreSettings store, {WaMessageKind? initial}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (_) => _WaSheet(order: order, store: store, initial: initial ?? suggestedMessages(order).first),
  );
}

class _WaSheet extends StatefulWidget {
  const _WaSheet({required this.order, required this.store, required this.initial});

  final LaundryOrder order;
  final StoreSettings store;
  final WaMessageKind initial;

  @override
  State<_WaSheet> createState() => _WaSheetState();
}

class _WaSheetState extends State<_WaSheet> {
  late WaMessageKind _kind = widget.initial;
  late final _text = TextEditingController(text: _build(_kind));

  String _build(WaMessageKind k) => WaMessages.build(k, widget.order, widget.store);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final palette = context.palette;
    final kinds = {...suggestedMessages(o), ...WaMessageKind.values}.toList();
    final hasPhone = waNumber(o.customerPhone) != null;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Kirim WhatsApp', style: context.text.titleLarge),
            Text(
              hasPhone
                  ? '${o.customerName} · ${prettyPhone(o.customerPhone)}'
                  : '${o.customerName} · nomor HP belum diisi',
              style: TextStyle(color: hasPhone ? palette.muted : palette.danger),
            ),
            const SizedBox(height: Space.l),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final k in kinds)
                    Padding(
                      padding: const EdgeInsets.only(right: Space.s),
                      child: ChoiceChip(
                        label: Text(k.label),
                        selected: k == _kind,
                        onSelected: (_) => setState(() {
                          _kind = k;
                          _text.text = _build(k);
                        }),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Space.m),
            TextField(
              controller: _text,
              maxLines: 12,
              minLines: 6,
              style: const TextStyle(fontSize: 13.5, height: 1.35),
              decoration: InputDecoration(helperText: '${_kind.hint}. Pesan bisa diubah sebelum dikirim.'),
            ),
            const SizedBox(height: Space.l),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF128C7E),
                minimumSize: const Size(0, TouchSize.hero),
              ),
              onPressed: hasPhone
                  ? () async {
                      final ok = await openWhatsApp(context, o.customerPhone, _text.text);
                      if (ok && context.mounted) Navigator.pop(context);
                    }
                  : null,
              icon: const Icon(Icons.chat_rounded),
              label: const Text('Buka WhatsApp'),
            ),
            const SizedBox(height: Space.s),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _text.text));
                    showSnack(context, 'Pesan disalin');
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Salin'),
                ),
              ),
              const SizedBox(width: Space.s),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Share.share(_text.text, subject: 'Nota ${o.number}'),
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: const Text('Bagikan'),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Bagikan nota teks (mis. ke aplikasi printer thermal Bluetooth).
Future<void> shareNota(LaundryOrder o, StoreSettings store) =>
    Share.share(NotaBuilder.build(o, store), subject: 'Nota ${o.number}');
