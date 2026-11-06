import '../data/models/sale.dart';

/// Aturan pembayaran:
/// - Tunai: uang diterima harus ≥ total; kembalian = diterima − total.
/// - Transfer/QRIS: dicatat sebesar total, kembalian 0.
abstract final class PaymentCalc {
  static int effectivePaid(PaymentMethod method, int total, int cashReceived) =>
      method == PaymentMethod.cash ? cashReceived : total;

  static int change(PaymentMethod method, int total, int cashReceived) {
    final paid = effectivePaid(method, total, cashReceived);
    return paid >= total ? paid - total : 0;
  }

  static int shortage(PaymentMethod method, int total, int cashReceived) {
    final paid = effectivePaid(method, total, cashReceived);
    return paid >= total ? 0 : total - paid;
  }

  static bool isSufficient(PaymentMethod method, int total, int cashReceived) =>
      effectivePaid(method, total, cashReceived) >= total;

  /// Saran nominal cepat: uang pas, lalu pembulatan ke atas ke pecahan umum.
  /// Contoh total 12.500 → [12.500, 15.000, 20.000, 50.000, 100.000].
  static List<int> quickCashOptions(int total, {int max = 5}) {
    if (total <= 0) return const [];
    final options = <int>{total};
    for (final step in const [5000, 10000, 20000, 50000, 100000]) {
      final rounded = ((total + step - 1) ~/ step) * step;
      if (rounded > total) options.add(rounded);
    }
    final sorted = options.toList()..sort();
    return sorted.take(max).toList();
  }
}
