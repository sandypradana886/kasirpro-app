import 'dart:math' as math;

import '../core/utils/formatters.dart';

enum DiscountType { nominal, percent }

/// Diskon nominal (Rp) atau persen. Selalu dibatasi 0..base sehingga
/// tidak pernah membuat harga negatif.
class Discount {
  const Discount.none()
      : type = DiscountType.nominal,
        value = 0;
  const Discount.nominal(this.value) : type = DiscountType.nominal;
  const Discount.percent(this.value) : type = DiscountType.percent;

  final DiscountType type;

  /// Rupiah untuk nominal, 0–100 untuk persen.
  final int value;

  bool get isNone => value <= 0;

  int amountFor(int base) {
    if (base <= 0 || value <= 0) return 0;
    final raw = switch (type) {
      // Pembulatan setengah ke atas, aritmetika integer.
      DiscountType.percent => (base * math.min(value, 100) + 50) ~/ 100,
      DiscountType.nominal => value,
    };
    return math.min(math.max(raw, 0), base);
  }

  String describe() => switch (type) {
        DiscountType.percent => '$value%',
        DiscountType.nominal => rupiah(value),
      };

  @override
  bool operator ==(Object other) => other is Discount && other.type == type && other.value == value;

  @override
  int get hashCode => Object.hash(type, value);
}
