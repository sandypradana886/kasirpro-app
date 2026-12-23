import 'dart:convert';
import 'dart:typed_data';

enum StampTone { good, warning, bad }

class ReceiptItem {
  const ReceiptItem({required this.name, required this.detail, required this.amount, this.discount, this.notes = const []});

  final String name;

  /// Mis. "2 pcs x 12.000".
  final String detail;

  /// Jumlah sebelum diskon item.
  final String amount;

  /// Mis. "-2.000"; null bila tidak ada diskon.
  final String? discount;
  final List<String> notes;
}

/// Isi struk/nota yang tidak bergantung pada bentuk keluarannya. Satu isi ini
/// dipakai untuk cetak thermal, gambar WhatsApp, pratinjau, dan teks polos,
/// jadi keempatnya selalu sama. Urutan item mengikuti urutan input kasir.
class ReceiptDoc {
  const ReceiptDoc({
    required this.storeName,
    this.address = '',
    this.contact = '',
    this.logo,
    this.title = 'Struk',
    required this.number,
    required this.date,
    this.meta = const [],
    this.stamp,
    this.stampTone = StampTone.good,
    this.paidOnPaper = false,
    required this.items,
    required this.sums,
    required this.total,
    this.payments = const [],
    this.highlight,
    this.savings,
    this.extras = const [],
    this.footer = '',
  });

  final String storeName;
  final String address;
  final String contact;

  /// Logo toko (PNG) atau null.
  final Uint8List? logo;

  /// "Struk" atau "Nota".
  final String title;
  final String number;
  final String date;
  final List<(String, String)> meta;

  /// "LUNAS", "BELUM LUNAS", "DIBATALKAN".
  final String? stamp;
  final StampTone stampTone;

  /// Cetak juga baris "Status LUNAS" di kertas (perlu untuk nota titip/ambil).
  final bool paidOnPaper;
  final List<ReceiptItem> items;
  final List<(String, String)> sums;
  final String total;
  final List<(String, String)> payments;

  /// Angka yang paling perlu dilihat setelah total: kembalian atau sisa bayar.
  final (String, String)? highlight;

  /// Total hemat dari diskon, mis. "Rp5.000".
  final String? savings;
  final List<String> extras;
  final String footer;

  bool get voided => stampTone == StampTone.bad;

  static Uint8List? decodeLogo(String base64) {
    if (base64.isEmpty) return null;
    try {
      return base64Decode(base64);
    } catch (_) {
      return null;
    }
  }

  /// Struk teks polos selebar [width] karakter (untuk disalin).
  String plain(int width) {
    final t = TextColumns(width);
    final line = '-' * width;
    return [
      ...t.wrap(storeName.toUpperCase()).map(t.center),
      if (address.isNotEmpty) ...t.wrap(address).map(t.center),
      if (contact.isNotEmpty) ...t.wrap(contact).map(t.center),
      line,
      ...t.row(title, number),
      ...t.row('Tanggal', date),
      for (final (k, v) in meta) ...t.row(k, v),
      if (stamp != null && stampTone != StampTone.good) t.center('*** $stamp ***'),
      line,
      for (final i in items) ...[
        ...t.wrap(i.name),
        ...t.row('  ${i.detail}', i.amount),
        if (i.discount != null) ...t.row('  Diskon', i.discount!),
        for (final n in i.notes) ...t.wrap(n, indent: 2),
      ],
      line,
      for (final (k, v) in sums) ...t.row(k, v),
      ...t.row('TOTAL', total),
      for (final (k, v) in payments) ...t.row(k, v),
      if (highlight case (final k, final v)) ...t.row(k, v),
      if (paidOnPaper && stamp != null && stampTone == StampTone.good) ...t.row('Status', stamp!),
      line,
      if (extras.isNotEmpty) ...[for (final e in extras) ...t.wrap(e), line],
      if (savings != null) ...t.wrap('Anda hemat $savings').map(t.center),
      if (footer.isNotEmpty) ...t.wrap(footer).map(t.center),
    ].join('\n').trimRight();
  }

  /// Rincian untuk isi chat WhatsApp: tebal/miring memakai format WhatsApp,
  /// tanpa kolom spasi yang berantakan di layar sempit.
  String whatsApp() {
    final b = StringBuffer()
      ..writeln('🧾 *${_wa(storeName)}*')
      ..writeln('$title $number · $date');
    if (stamp != null) b.writeln('Status: *$stamp*');
    b.writeln();
    for (final i in items) {
      b.writeln('• ${_wa(i.name)}');
      b.writeln('   ${i.detail} = ${i.amount}${i.discount == null ? '' : ' (diskon ${i.discount})'}');
    }
    b.writeln();
    if (sums.length > 1) {
      for (final (k, v) in sums) {
        b.writeln('$k: $v');
      }
    }
    b.writeln('*TOTAL: $total*');
    for (final (k, v) in payments) {
      b.writeln('$k: $v');
    }
    if (highlight case (final k, final v)) b.writeln('*$k: $v*');
    if (savings != null) b.writeln('Anda hemat $savings 🎉');
    if (extras.isNotEmpty) b.writeln('\n${extras.join('\n')}');
    if (footer.isNotEmpty) b.writeln('\n_${_wa(footer).replaceAll('\n', ' ')}_');
    return b.toString().trimRight();
  }

  /// Tanda format WhatsApp di dalam nama tidak boleh merusak tebal/miring.
  static String _wa(String s) => s.replaceAll(RegExp(r'[*_~`]'), '').trim();
}

/// Penyusun baris untuk huruf berlebar tetap.
class TextColumns {
  const TextColumns(this.width);
  final int width;

  String center(String text) =>
      text.length >= width ? text : '${' ' * ((width - text.length) ~/ 2)}$text';

  /// Label di kiri, nilai di kanan. Bila tidak muat, nilai turun ke baris berikutnya.
  List<String> row(String left, String right) {
    final space = width - left.length - right.length;
    if (space >= 1) return ['$left${' ' * space}$right'];
    return [...wrap(left, keepIndent: true), ...wrap(right).map((l) => l.padLeft(width))];
  }

  List<String> wrap(String text, {int indent = 0, bool keepIndent = false}) {
    if (keepIndent) indent = text.length - text.trimLeft().length;
    final limit = width - indent;
    final lines = <String>[];
    for (final paragraph in text.trim().split('\n')) {
      var current = '';
      for (var w in paragraph.split(RegExp(r'\s+'))) {
        if (current.isNotEmpty && current.length + 1 + w.length <= limit) {
          current = '$current $w';
          continue;
        }
        if (current.isNotEmpty) lines.add(current);
        while (w.length > limit) {
          lines.add(w.substring(0, limit));
          w = w.substring(limit);
        }
        current = w;
      }
      if (current.isNotEmpty) lines.add(current);
    }
    return [for (final l in lines) '${' ' * indent}$l'];
  }
}
