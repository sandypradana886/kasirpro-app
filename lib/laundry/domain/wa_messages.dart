import '../core/utils/formatters.dart';
import '../data/models/order.dart';
import '../data/models/store_settings.dart';
import 'nota.dart';

/// Jenis pesan WhatsApp ke pelanggan.
enum WaMessageKind {
  nota('Kirim nota', 'Rincian cucian & estimasi selesai'),
  ready('Kabari cucian siap', 'Cucian sudah bisa diambil'),
  reminder('Ingatkan ambil cucian', 'Untuk cucian yang lama belum diambil'),
  bill('Kirim tagihan', 'Sisa pembayaran + info rekening'),
  thanks('Ucapan terima kasih', 'Setelah cucian diambil');

  const WaMessageKind(this.label, this.hint);
  final String label;
  final String hint;
}

/// Template pesan. Ditulis sopan & singkat karena dibaca di HP pelanggan.
abstract final class WaMessages {
  static String build(WaMessageKind kind, LaundryOrder o, StoreSettings s, {DateTime? now}) {
    final hello = _greet(o.customerName);
    final store = s.storeName;
    final remainingLine = o.remaining > 0 ? 'Sisa pembayaran: *${rupiah(o.remaining)}*' : 'Pembayaran: *LUNAS* ✅';
    final hours = s.openHours.trim().isEmpty ? '' : '\nJam buka: ${s.openHours.trim()}';
    final pay = s.paymentInfo.trim().isEmpty ? '' : '\n\nPembayaran bisa transfer ke:\n${s.paymentInfo.trim()}';

    switch (kind) {
      case WaMessageKind.nota:
        return '$hello 👋\n'
            'Terima kasih sudah mempercayakan cucian ke *$store*.\n\n'
            '${NotaBuilder.doc(o, s).whatsApp()}\n\n'
            'Estimasi selesai: *${dateLong(o.dueAt)}, ${timeText(o.dueAt)}*\n'
            'Kami kabari lagi begitu cucian siap diambil 🙏';
      case WaMessageKind.ready:
        return '$hello 👋\n'
            'Cucian Kakak dengan nota *${o.number}* sudah *SELESAI* dan siap diambil di *$store* 🧺✨\n\n'
            '${_items(o)}\n'
            '$remainingLine$hours${o.remaining > 0 ? pay : ''}\n\n'
            'Terima kasih 🙏';
      case WaMessageKind.reminder:
        final days = o.readyAt == null ? 0 : (now ?? DateTime.now()).difference(o.readyAt!).inDays;
        return '$hello 👋\n'
            'Mengingatkan, cucian dengan nota *${o.number}* sudah siap'
            '${days > 0 ? ' sejak $days hari lalu' : ''} dan masih menunggu diambil di *$store*.\n\n'
            '$remainingLine$hours\n\n'
            'Ditunggu kedatangannya ya Kak 🙏';
      case WaMessageKind.bill:
        return '$hello 👋\n'
            'Berikut tagihan laundry di *$store*:\n\n'
            'Nota: *${o.number}*\n'
            'Total: ${rupiah(o.total)}\n'
            'Sudah dibayar: ${rupiah(o.paidAmount)}\n'
            'Sisa: *${rupiah(o.remaining)}*$pay\n\n'
            'Terima kasih 🙏';
      case WaMessageKind.thanks:
        return '$hello 👋\n'
            'Terima kasih sudah mengambil cucian (nota *${o.number}*) di *$store*.\n'
            'Semoga puas dengan hasilnya. Ditunggu cucian berikutnya ya Kak 😊';
    }
  }

  /// Keterangan singkat untuk gambar nota (rinciannya sudah ada di gambar).
  static String notaCaption(LaundryOrder o, StoreSettings s) => '${_greet(o.customerName)} 👋\n'
      'Terima kasih sudah mempercayakan cucian ke *${s.storeName}*.\n\n'
      'Nota: *${o.number}*\n'
      'Total: *${rupiah(o.total)}*${o.remaining > 0 ? '\nSisa pembayaran: *${rupiah(o.remaining)}*' : ' (LUNAS)'}\n'
      'Estimasi selesai: *${dateLong(o.dueAt)}, ${timeText(o.dueAt)}*\n\n'
      'Kami kabari lagi begitu cucian siap diambil 🙏';

  static String _items(LaundryOrder o) =>
      o.items.map((i) => '• ${i.serviceName} ${qtyText(i.qty)} ${i.unit.label}').join('\n');

  /// "Bu Ani Lestari" → "Halo Bu Ani", "Rina Wati" → "Halo Kak Rina".
  static String _greet(String full) {
    final parts = full.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'Halo Kak';
    const titles = {'bu', 'ibu', 'pak', 'bapak', 'mas', 'mbak', 'kak', 'bang', 'dek'};
    if (parts.length > 1 && titles.contains(parts.first.toLowerCase())) return 'Halo ${parts[0]} ${parts[1]}';
    return 'Halo Kak ${parts.first}';
  }
}
