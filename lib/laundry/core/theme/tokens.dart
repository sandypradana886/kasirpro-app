/// Design tokens — spacing & radius dipakai konsisten di seluruh aplikasi.
abstract final class Space {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Padding horizontal standar halaman.
  static const double page = 16;
}

abstract final class Radii {
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 20;
  static const double xl = 28;
}

/// Ukuran minimum area sentuh (Material: 48dp). Tombol utama dibuat 52–56dp.
abstract final class TouchSize {
  static const double min = 48;
  static const double primary = 52;
  static const double hero = 56;
}

/// Palet aksen untuk avatar pelanggan & grup layanan (int ARGB).
const List<int> kCategoryColors = [
  0xFF2563EB, // biru Laundry
  0xFF059669, // emerald
  0xFFD97706, // amber
  0xFFE5533D, // coral
  0xFF2563EB, // biru
  0xFF7C3AED, // ungu
  0xFF0891B2, // cyan
  0xFFDB2777, // pink
  0xFF65A30D, // lime
];
