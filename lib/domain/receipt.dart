import '../core/business/business.dart';
import '../core/utils/formatters.dart';
import '../data/models/sale.dart';
import '../data/models/order.dart';
import '../data/models/store_settings.dart';
import 'cart.dart';

/// Membuat struk teks polos (lebar 32 karakter, cocok untuk dibagikan via
/// WhatsApp atau dicetak ke printer thermal 58 mm melalui aplikasi lain).
abstract final class ReceiptBuilder {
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

  static String build(Sale sale, StoreSettings store) {
    final b = StringBuffer();
    final line = '-' * width;

    b.writeln(_center(store.storeName.toUpperCase()));
    if (store.showAddressOnReceipt && store.address.trim().isNotEmpty) {
      for (final part in _wrap(store.address.trim())) {
        b.writeln(_center(part));
      }
    }
    if (store.phone.trim().isNotEmpty) b.writeln(_center('Telp ${store.phone.trim()}'));
    b.writeln(line);
    b.writeln(sale.number);
    b.writeln(dateTimeText(sale.createdAt));
    for (final part in _infoLines(sale.info)) {
      b.writeln(part);
    }
    if (sale.isVoided) b.writeln('*** TRANSAKSI DIBATALKAN ***');
    b.writeln(line);

    for (final item in sale.items) {
      for (final part in _wrap(item.productName)) {
        b.writeln(part);
      }
      final left = '  ${qtyText(item.qty)} ${item.unit} x ${thousands(item.unitPrice)}';
      b.writeln(_row(left, thousands(item.lineTotal + item.discountAmount)));
      if (item.discountAmount > 0) {
        b.writeln(_row('  Diskon', '-${thousands(item.discountAmount)}'));
      }
      if (item.staffName != null) {
        b.writeln('  oleh ${item.staffName}');
      }
      if (item.note != null && item.note!.trim().isNotEmpty) {
        for (final part in _wrap('* ${item.note!.trim()}', indent: 2)) {
          b.writeln(part);
        }
      }
    }

    b.writeln(line);
    b.writeln(_row('Subtotal', thousands(sale.itemsSubtotal)));
    if (sale.discountAmount > 0) b.writeln(_row('Diskon', '-${thousands(sale.discountAmount)}'));
    if (sale.serviceAmount > 0) b.writeln(_row('Layanan', thousands(sale.serviceAmount)));
    if (sale.taxAmount > 0) b.writeln(_row('Pajak', thousands(sale.taxAmount)));
    b.writeln(_row('TOTAL', rupiah(sale.total)));
    b.writeln(_row(sale.paymentMethod.label, thousands(sale.paidAmount)));
    if (sale.paymentMethod == PaymentMethod.cash) {
      b.writeln(_row('Kembali', thousands(sale.changeAmount)));
    }
    b.writeln(line);
    if (store.receiptFooter.trim().isNotEmpty) {
      for (final part in _wrap(store.receiptFooter.trim())) {
        b.writeln(_center(part));
      }
    }
    return b.toString().trimRight();
  }

  /// Baris identitas transaksi sesuai jenis usaha.
  static List<String> _infoLines(OrderInfo info) {
    final biz = Biz.current;
    return [
      if (biz.orderType) [info.type.label, if (info.table != null) 'Meja ${info.table}'].join(' · '),
      if (info.plate != null || info.vehicle != null)
        ..._wrap([info.plate ?? 'Tanpa plat', if (info.vehicle != null) info.vehicle!].join(' · ')),
      if (info.odometer != null) 'KM ${thousands(info.odometer!)}',
      if (info.hasDevice)
        ..._wrap([if (info.device != null) info.device!, if (info.imei != null) 'IMEI ${info.imei}'].join(' · ')),
      if (info.kelengkapan != null) ..._wrap('Kelengkapan: ${info.kelengkapan}'),
      if (info.customer != null)
        ..._wrap('Pelanggan: ${[info.customer!, if (info.phone != null) info.phone!].join(' · ')}'),
      if (info.staffName != null) '${biz.staffTitle ?? 'Karyawan'}: ${info.staffName}',
    ];
  }

  /// Tiket sebelum bayar sesuai jenis usaha: tiket dapur (kafe), SPK
  /// (bengkel), atau tanda terima servis (konter HP). null bila tidak ada.
  static String? ticket(CartState cart, StoreSettings store, {DateTime? at}) => switch (Biz.current.type) {
        BusinessType.kafe => kitchenTicket(cart, at: at),
        BusinessType.bengkel || BusinessType.cell => workOrder(cart, store, at: at),
        _ => null,
      };

  /// Tiket untuk dapur/bar: hanya menu, jumlah, dan catatan (tanpa harga).
  static String kitchenTicket(CartState cart, {DateTime? at}) {
    final b = StringBuffer();
    final line = '=' * width;
    b.writeln(_center('PESANAN DAPUR'));
    b.writeln(line);
    for (final part in _wrap(cart.info.describe())) {
      b.writeln(part);
    }
    b.writeln(dateTimeText(at ?? DateTime.now()));
    b.writeln(line);
    for (final l in cart.lines) {
      final qty = '${qtyText(l.qty)}x ';
      final wrapped = _wrap(l.product.name.toUpperCase(), firstWidth: width - qty.length);
      b.writeln('$qty${wrapped.first}');
      for (final rest in wrapped.skip(1)) {
        b.writeln('${' ' * qty.length}$rest');
      }
      if (l.hasNote) {
        for (final part in _wrap('* ${l.note!.trim()}', indent: qty.length)) {
          b.writeln(part);
        }
      }
    }
    b.writeln(line);
    b.writeln('${cart.lineCount} menu · ${qtyText(cart.totalQty)} porsi');
    return b.toString().trimRight();
  }

  /// SPK (bengkel) / tanda terima servis (konter HP): identitas, keluhan,
  /// item + pengerja, dan estimasi biaya.
  static String workOrder(CartState cart, StoreSettings store, {DateTime? at}) {
    final biz = Biz.current;
    final b = StringBuffer();
    final line = '=' * width;
    b.writeln(_center(store.storeName.toUpperCase()));
    b.writeln(_center(biz.type == BusinessType.bengkel ? 'SURAT PERINTAH KERJA' : 'TANDA TERIMA SERVIS'));
    b.writeln(line);
    b.writeln(dateTimeText(at ?? DateTime.now()));
    for (final part in _infoLines(cart.info)) {
      b.writeln(part);
    }
    if (cart.info.keluhan != null) {
      b.writeln('-' * width);
      for (final part in _wrap('Keluhan: ${cart.info.keluhan}')) {
        b.writeln(part);
      }
    }
    b.writeln(line);
    for (final l in cart.lines) {
      for (final part in _wrap(l.product.name)) {
        b.writeln(part);
      }
      b.writeln(_row('  ${qtyText(l.qty)} ${l.product.unit} x ${thousands(l.unitPrice)}', thousands(l.net)));
      if (l.staffName != null) b.writeln('  oleh ${l.staffName}');
      if (l.hasNote) {
        for (final part in _wrap('* ${l.note!.trim()}', indent: 2)) {
          b.writeln(part);
        }
      }
    }
    b.writeln(line);
    b.writeln(_row('ESTIMASI', rupiah(cart.total)));
    b.writeln();
    final closing = biz.type == BusinessType.bengkel
        ? 'Biaya dapat berubah bila ditemukan kerusakan lain; mekanik akan konfirmasi dulu.'
        : 'Biaya dapat berubah bila ditemukan kerusakan lain; teknisi akan konfirmasi dulu. '
            'Simpan tanda terima ini untuk mengambil HP.';
    for (final part in _wrap(closing)) {
      b.writeln(part);
    }
    return b.toString().trimRight();
  }

  static String _row(String left, String right) {
    final space = width - left.length - right.length;
    if (space < 1) return '$left\n${right.padLeft(width)}';
    return '$left${' ' * space}$right';
  }

  static String _center(String text) {
    if (text.length >= width) return text;
    final pad = (width - text.length) ~/ 2;
    return '${' ' * pad}$text';
  }

  /// Memecah teks per kata agar muat [width] kolom. [indent] menambah spasi
  /// di depan setiap baris; [firstWidth] membatasi baris pertama.
  static List<String> _wrap(String text, {int indent = 0, int? firstWidth}) {
    final words = text.split(RegExp(r'\s+'));
    final lines = <String>[];
    var current = '';
    int limit() => (lines.isEmpty ? (firstWidth ?? width) : width) - indent;
    for (final w in words) {
      if (current.isEmpty) {
        current = w;
      } else if (current.length + 1 + w.length <= limit()) {
        current = '$current $w';
      } else {
        lines.add(current);
        current = w;
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return [for (final l in lines) '${' ' * indent}$l'];
  }
}
