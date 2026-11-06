import 'dart:math' as math;

import '../data/models/order.dart';
import '../data/models/service.dart';
import '../data/models/store_settings.dart';
import 'discount.dart';

/// Kuantitas selalu dibulatkan 2 desimal (timbangan laundry umumnya 0,01–0,1 kg).
double roundQty(double v) => (v * 100).roundToDouble() / 100;

/// Satu baris layanan di nota yang sedang dibuat.
class DraftLine {
  const DraftLine({required this.service, required this.qty, this.note = ''});

  final LaundryService service;

  /// Berat/jumlah sebenarnya.
  final double qty;
  final String note;

  /// Minimal tagihan berlaku: 2,4 kg dengan minimal 3 kg → ditagih 3 kg.
  double get chargedQty => roundQty(math.max(qty, service.minQty));

  bool get minimumApplied => chargedQty > roundQty(qty);

  /// Pembulatan ke rupiah terdekat.
  int get lineTotal => (service.price * chargedQty).round();

  DraftLine copyWith({double? qty, String? note}) =>
      DraftLine(service: service, qty: qty ?? this.qty, note: note ?? this.note);

  OrderItem toItem() => OrderItem(
        serviceId: service.id,
        serviceName: service.name,
        unit: service.unit,
        qty: roundQty(qty),
        chargedQty: chargedQty,
        unitPrice: service.price,
        lineTotal: lineTotal,
        note: note,
      );
}

/// Hasil perhitungan nota.
///
/// total = subtotal + biaya kecepatan − diskon + ongkos antar/jemput
/// Diskon dihitung dari (subtotal + biaya kecepatan), tidak memotong ongkos antar.
class PriceBreakdown {
  const PriceBreakdown({
    required this.subtotal,
    required this.speedFee,
    required this.discountAmount,
    required this.deliveryFee,
  });

  final int subtotal;
  final int speedFee;
  final int discountAmount;
  final int deliveryFee;

  int get total => subtotal + speedFee - discountAmount + deliveryFee;
}

abstract final class Pricing {
  static int speedPercent(OrderSpeed speed, StoreSettings s) => switch (speed) {
        OrderSpeed.regular => 0,
        OrderSpeed.kilat => s.kilatPercent,
        OrderSpeed.express => s.expressPercent,
      };

  static PriceBreakdown compute({
    required List<DraftLine> lines,
    required OrderSpeed speed,
    required StoreSettings settings,
    Discount discount = const Discount.none(),
    int deliveryFee = 0,
  }) {
    final subtotal = lines.fold<int>(0, (a, l) => a + l.lineTotal);
    final pct = speedPercent(speed, settings);
    final speedFee = (subtotal * pct + 50) ~/ 100;
    final disc = discount.amountFor(subtotal + speedFee);
    return PriceBreakdown(
      subtotal: subtotal,
      speedFee: speedFee,
      discountAmount: disc,
      deliveryFee: math.max(0, deliveryFee),
    );
  }

  /// Estimasi selesai.
  /// - Reguler: durasi terlama di antara layanan yang dipilih.
  /// - Kilat/express: durasi tetap dari pengaturan.
  /// Dibulatkan ke atas ke jam penuh agar mudah dibaca pelanggan.
  static DateTime dueDate({
    required DateTime receivedAt,
    required List<DraftLine> lines,
    required OrderSpeed speed,
    required StoreSettings settings,
  }) {
    final hours = switch (speed) {
      OrderSpeed.regular => lines.isEmpty ? 48 : lines.map((l) => l.service.durationHours).reduce(math.max),
      OrderSpeed.kilat => settings.kilatHours,
      OrderSpeed.express => settings.expressHours,
    };
    final raw = receivedAt.add(Duration(hours: hours));
    final floored = DateTime(raw.year, raw.month, raw.day, raw.hour);
    return floored == raw ? raw : floored.add(const Duration(hours: 1));
  }
}
