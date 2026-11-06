import '../core/utils/formatters.dart';
import '../core/utils/phone.dart';
import '../data/models/order.dart';
import '../data/models/store_settings.dart';

/// Nota teks polos lebar 32 karakter — cocok untuk printer thermal 58 mm
/// (lewat aplikasi printer) maupun dikirim lewat WhatsApp.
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

  static String build(LaundryOrder o, StoreSettings store) {
    final b = StringBuffer();
    final line = '-' * width;

    b.writeln(_center(store.storeName.toUpperCase()));
    if (store.showAddressOnNota && store.address.trim().isNotEmpty) {
      for (final part in _wrap(store.address.trim())) {
        b.writeln(_center(part));
      }
    }
    if (store.phone.trim().isNotEmpty) b.writeln(_center('WA ${prettyPhone(store.phone)}'));
    b.writeln(line);
    b.writeln(_row('Nota', o.number));
    b.writeln(_row('Pelanggan', _clip(o.customerName, width - 11)));
    if (o.customerPhone.trim().isNotEmpty) b.writeln(_row('HP', prettyPhone(o.customerPhone)));
    b.writeln(_row('Masuk', dateTimeText(o.createdAt)));
    b.writeln(_row('Selesai', dateTimeText(o.dueAt)));
    if (o.speed != OrderSpeed.regular) b.writeln(_row('Layanan', o.speed.label.toUpperCase()));
    if (o.status == OrderStatus.cancelled) b.writeln(_center('*** NOTA DIBATALKAN ***'));
    b.writeln(line);

    for (final item in o.items) {
      for (final part in _wrap(item.serviceName)) {
        b.writeln(part);
      }
      final left = '  ${qtyText(item.chargedQty)} ${item.unit.label} x ${thousands(item.unitPrice)}';
      b.writeln(_row(left, thousands(item.lineTotal)));
      if (item.hasMinimumApplied) {
        b.writeln('  (berat ${qtyText(item.qty)} ${item.unit.label}, min. ${qtyText(item.chargedQty)})');
      }
      if (item.note.trim().isNotEmpty) {
        for (final part in _wrap('  ${item.note.trim()}')) {
          b.writeln(part);
        }
      }
    }

    b.writeln(line);
    b.writeln(_row('Subtotal', thousands(o.subtotal)));
    if (o.speedFee > 0) b.writeln(_row('Biaya ${o.speed.label.toLowerCase()}', thousands(o.speedFee)));
    if (o.discountAmount > 0) b.writeln(_row('Diskon', '-${thousands(o.discountAmount)}'));
    if (o.deliveryFee > 0) b.writeln(_row('Antar/jemput', thousands(o.deliveryFee)));
    b.writeln(_row('TOTAL', rupiah(o.total)));
    if (o.paidAmount > 0) b.writeln(_row('Dibayar', thousands(o.paidAmount)));
    if (o.status != OrderStatus.cancelled) {
      b.writeln(_row(o.remaining > 0 ? 'SISA BAYAR' : 'Status', o.remaining > 0 ? rupiah(o.remaining) : 'LUNAS'));
    }
    b.writeln(line);

    final extras = <String>[
      if (o.pieceCount != null && o.pieceCount! > 0) 'Jumlah: ${o.pieceCount} potong',
      if (o.perfume.trim().isNotEmpty) 'Parfum: ${o.perfume.trim()}',
      if (o.note.trim().isNotEmpty) 'Catatan: ${o.note.trim()}',
    ];
    if (extras.isNotEmpty) {
      for (final e in extras) {
        for (final part in _wrap(e)) {
          b.writeln(part);
        }
      }
      b.writeln(line);
    }
    if (store.notaFooter.trim().isNotEmpty) {
      for (final part in _wrap(store.notaFooter.trim())) {
        b.writeln(_center(part));
      }
    }
    return b.toString().trimRight();
  }

  static String _clip(String s, int max) => s.length <= max ? s : '${s.substring(0, max - 1)}…';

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

  static List<String> _wrap(String text) {
    final words = text.split(RegExp(r'\s+'));
    final lines = <String>[];
    var current = '';
    for (final w in words) {
      if (current.isEmpty) {
        current = w;
      } else if (current.length + 1 + w.length <= width) {
        current = '$current $w';
      } else {
        lines.add(current);
        current = w;
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return lines;
  }
}
