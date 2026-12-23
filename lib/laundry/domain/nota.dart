import '../../core/receipt/receipt_doc.dart';
import '../core/utils/formatters.dart';
import '../core/utils/phone.dart';
import '../data/models/order.dart';
import '../data/models/store_settings.dart';

/// Menyusun isi nota laundry.
abstract final class NotaBuilder {
  /// Lebar kolom; 32 = kertas 58 mm. Pakai [withWidth] untuk kertas 80 mm.
  static int width = 32;

  static T withWidth<T>(int columns, T Function() build) {
    final old = width;
    width = columns;
    try {
      return build();
    } finally {
      width = old;
    }
  }

  static String build(LaundryOrder o, StoreSettings store) => doc(o, store).plain(width);

  /// Isi nota untuk cetak, gambar, dan teks.
  static ReceiptDoc doc(LaundryOrder o, StoreSettings store) {
    final cancelled = o.status == OrderStatus.cancelled;
    final phone = store.phone.trim();
    return ReceiptDoc(
      title: 'Nota',
      storeName: store.storeName,
      address: store.showAddressOnNota ? store.address.trim() : '',
      contact: phone.isEmpty ? '' : 'WA ${prettyPhone(phone)}',
      logo: ReceiptDoc.decodeLogo(store.logo),
      number: o.number,
      date: dateTimeText(o.createdAt),
      meta: [
        ('Pelanggan', o.customerName),
        if (o.customerPhone.trim().isNotEmpty) ('HP', prettyPhone(o.customerPhone)),
        ('Selesai', dateTimeText(o.dueAt)),
        if (o.speed != OrderSpeed.regular) ('Layanan', o.speed.label.toUpperCase()),
      ],
      stamp: cancelled ? 'DIBATALKAN' : (o.remaining > 0 ? 'BELUM LUNAS' : 'LUNAS'),
      stampTone: cancelled ? StampTone.bad : (o.remaining > 0 ? StampTone.warning : StampTone.good),
      items: [
        for (final i in o.items)
          ReceiptItem(
            name: i.serviceName,
            detail: '${qtyText(i.chargedQty)} ${i.unit.label} x ${thousands(i.unitPrice)}',
            amount: thousands(i.lineTotal),
            notes: [
              if (i.hasMinimumApplied)
                '(berat ${qtyText(i.qty)} ${i.unit.label}, min. ${qtyText(i.chargedQty)})',
              if (i.note.trim().isNotEmpty) i.note.trim(),
            ],
          ),
      ],
      sums: [
        ('Subtotal', thousands(o.subtotal)),
        if (o.speedFee > 0) ('Biaya ${o.speed.label.toLowerCase()}', thousands(o.speedFee)),
        if (o.discountAmount > 0) ('Diskon', '-${thousands(o.discountAmount)}'),
        if (o.deliveryFee > 0) ('Antar/jemput', thousands(o.deliveryFee)),
      ],
      total: rupiah(o.total),
      payments: [if (o.paidAmount > 0) ('Dibayar', thousands(o.paidAmount))],
      paidOnPaper: true,
      highlight: o.remaining > 0 ? ('SISA BAYAR', rupiah(o.remaining)) : null,
      savings: o.discountAmount > 0 ? rupiah(o.discountAmount) : null,
      extras: [
        if (o.pieceCount != null && o.pieceCount! > 0) 'Jumlah: ${o.pieceCount} potong',
        if (o.perfume.trim().isNotEmpty) 'Parfum: ${o.perfume.trim()}',
        if (o.note.trim().isNotEmpty) 'Catatan: ${o.note.trim()}',
      ],
      footer: store.notaFooter.trim(),
    );
  }
}
