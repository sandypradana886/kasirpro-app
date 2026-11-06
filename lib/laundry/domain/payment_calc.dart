import 'dart:math' as math;

/// Aturan pembayaran nota laundry:
/// - Pembayaran yang dicatat ke nota tidak pernah melebihi sisa tagihan.
/// - Tunai: uang diterima boleh lebih; kelebihannya adalah kembalian,
///   tidak ikut dicatat sebagai pembayaran.
/// - Transfer/QRIS: dicatat sebesar nominal yang diketik (tanpa kembalian).
abstract final class PaymentCalc {
  /// Nominal yang masuk ke nota dari uang yang diterima kasir.
  static int applied(int received, int remaining) => math.max(0, math.min(received, remaining));

  static int change(int received, int remaining) => math.max(0, received - remaining);

  /// Saran nominal cepat: uang pas, lalu pembulatan ke atas ke pecahan umum.
  /// Contoh 37.500 → [37.500, 40.000, 50.000, 100.000].
  static List<int> quickCashOptions(int amount, {int max = 5}) {
    if (amount <= 0) return const [];
    final options = <int>{amount};
    for (final step in const [5000, 10000, 20000, 50000, 100000]) {
      final rounded = ((amount + step - 1) ~/ step) * step;
      if (rounded > amount) options.add(rounded);
    }
    final sorted = options.toList()..sort();
    return sorted.take(max).toList();
  }

  /// Saran DP: 50% dibulatkan ke ribuan, dan beberapa nominal bulat di bawah total.
  static List<int> dpOptions(int total) {
    if (total <= 0) return const [];
    final half = ((total / 2) / 1000).ceil() * 1000;
    final set = <int>{
      if (half < total) half,
      for (final v in const [10000, 20000, 50000, 100000])
        if (v < total) v,
    };
    final list = set.toList()..sort();
    return list.length > 4 ? list.sublist(list.length - 4) : list;
  }
}
