import '../business/business.dart';

/// Satuan item mengikuti jenis usaha aktif (lihat BusinessProfile.units).
abstract final class Units {
  static List<String> get all => Biz.current.units;
  static Set<String> get decimal => Biz.current.decimalUnits;

  static bool allowsDecimal(String unit) => decimal.contains(unit);
}

/// Kuantitas dibulatkan ke 3 desimal agar tidak menumpuk error floating point
/// pada stok (mis. 0,1 + 0,2).
double roundQty(double qty) => (qty * 1000).roundToDouble() / 1000;
