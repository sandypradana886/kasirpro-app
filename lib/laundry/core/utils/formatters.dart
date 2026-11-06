import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// Semua nominal uang di aplikasi ini adalah `int` dalam Rupiah penuh.
/// Tidak ada floating point untuk perhitungan keuangan.

final NumberFormat _rupiah = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp', decimalDigits: 0);
final NumberFormat _thousands = NumberFormat.decimalPattern('id_ID');
final NumberFormat _qty = NumberFormat('#,##0.###', 'id_ID');
final NumberFormat _compact = NumberFormat('#,##0.#', 'id_ID');

/// Rp12.500
String rupiah(int value) => _rupiah.format(value);

/// Rp12,5 rb · Rp1,2 jt — untuk label grafik / ruang sempit.
String rupiahCompact(int value) {
  final v = value.abs();
  final sign = value < 0 ? '-' : '';
  if (v >= 1000000000) return '${sign}Rp${_compact.format(v / 1e9)} M';
  if (v >= 1000000) return '${sign}Rp${_compact.format(v / 1e6)} jt';
  if (v >= 1000) return '${sign}Rp${_compact.format(v / 1e3)} rb';
  return '${sign}Rp$v';
}

/// 12.500 (tanpa simbol) — untuk isi field input.
String thousands(int value) => _thousands.format(value);

/// 3 · 0,25 · 1,5
String qtyText(double qty) => _qty.format(qty);

String dateLong(DateTime d) => DateFormat('EEEE, d MMMM y', 'id_ID').format(d);
String dateMedium(DateTime d) => DateFormat('d MMMM y', 'id_ID').format(d);
String dateShort(DateTime d) => DateFormat('d MMM y', 'id_ID').format(d);
String dateTimeText(DateTime d) => DateFormat('d MMM y, HH.mm', 'id_ID').format(d);
String timeText(DateTime d) => DateFormat('HH.mm', 'id_ID').format(d);
String weekdayShort(DateTime d) => DateFormat('EEE', 'id_ID').format(d);
String dayMonth(DateTime d) => DateFormat('d MMM', 'id_ID').format(d);
String monthShort(DateTime d) => DateFormat('MMM yy', 'id_ID').format(d);

/// "12.500" / "Rp 12.500" → 12500
int parseMoney(String input) => int.tryParse(input.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

/// Menerima "0,5", "0.5", "1.250,5". Mengembalikan null bila tidak valid.
double? parseQty(String input) {
  var s = input.trim();
  if (s.isEmpty) return null;
  if (s.contains(',')) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  }
  return double.tryParse(s);
}

String greeting(DateTime now) {
  final h = now.hour;
  if (h < 11) return 'Selamat pagi';
  if (h < 15) return 'Selamat siang';
  if (h < 18) return 'Selamat sore';
  return 'Selamat malam';
}

/// Memformat input uang secara langsung: 12500 → 12.500
class ThousandsInputFormatter extends TextInputFormatter {
  const ThousandsInputFormatter({this.maxDigits = 12});
  final int maxDigits;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue(text: '');
    if (digits.length > maxDigits) digits = digits.substring(0, maxDigits);
    final formatted = thousands(int.parse(digits));
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

/// Hanya angka dan satu pemisah desimal (koma/titik), maks 3 desimal.
class QtyInputFormatter extends TextInputFormatter {
  const QtyInputFormatter({required this.allowDecimal});
  final bool allowDecimal;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;
    final pattern = allowDecimal ? RegExp(r'^\d{0,6}([.,]\d{0,3})?$') : RegExp(r'^\d{0,6}$');
    return pattern.hasMatch(text) ? newValue : oldValue;
  }
}
