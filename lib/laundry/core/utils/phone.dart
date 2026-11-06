/// Nomor HP Indonesia untuk WhatsApp.
///
/// "0812-3456-789" → "628123456789"
/// "+62 812 3456 789" → "628123456789"
/// "8123456789" → "628123456789"
/// Mengembalikan null bila terlalu pendek untuk menjadi nomor HP.
String? waNumber(String input) {
  var d = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.isEmpty) return null;
  if (d.startsWith('0')) {
    d = '62${d.substring(1)}';
  } else if (d.startsWith('8')) {
    d = '62$d';
  }
  return d.length >= 10 ? d : null;
}

/// Tampilan rapi: 0812-3456-7890
String prettyPhone(String input) {
  final n = waNumber(input);
  if (n == null) return input.trim();
  final local = n.startsWith('62') ? '0${n.substring(2)}' : n;
  final parts = <String>[];
  for (var i = 0; i < local.length; i += 4) {
    parts.add(local.substring(i, i + 4 > local.length ? local.length : i + 4));
  }
  return parts.join('-');
}
