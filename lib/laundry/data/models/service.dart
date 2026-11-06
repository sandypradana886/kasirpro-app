/// Satuan layanan. Satuan desimal (kg, m²) ditimbang/diukur,
/// satuan lain dihitung per potong.
enum ServiceUnit {
  kg('kg', 'kg', decimal: true),
  pcs('pcs', 'pcs'),
  pasang('pasang', 'pasang'),
  m2('m2', 'm²', decimal: true),
  set('set', 'set');

  const ServiceUnit(this.code, this.label, {this.decimal = false});

  /// Disimpan di database.
  final String code;

  /// Ditampilkan ke pengguna.
  final String label;
  final bool decimal;

  static ServiceUnit fromCode(String? code) =>
      ServiceUnit.values.firstWhere((u) => u.code == code, orElse: () => ServiceUnit.pcs);
}

/// Pengelompokan untuk tampilan pilihan layanan saat terima cucian.
enum ServiceGroup {
  kiloan('Kiloan'),
  satuan('Satuan'),
  meteran('Karpet & meteran');

  const ServiceGroup(this.label);
  final String label;
}

class LaundryService {
  const LaundryService({
    this.id,
    required this.name,
    required this.unit,
    required this.price,
    this.durationHours = 48,
    this.minQty = 0,
    this.isActive = true,
    this.sortOrder = 0,
    this.createdAt,
    this.updatedAt,
  });

  final int? id;
  final String name;
  final ServiceUnit unit;

  /// Harga per satuan, Rupiah penuh.
  final int price;

  /// Lama pengerjaan reguler. Estimasi selesai = waktu terima + durasi.
  final int durationHours;

  /// Minimal tagihan (mis. kiloan minimal 3 kg). 0 = tanpa minimal.
  final double minQty;
  final bool isActive;
  final int sortOrder;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  ServiceGroup get group => switch (unit) {
        ServiceUnit.kg => ServiceGroup.kiloan,
        ServiceUnit.m2 => ServiceGroup.meteran,
        _ => ServiceGroup.satuan,
      };

  String get durationLabel => formatDuration(durationHours);

  LaundryService copyWith({
    int? id,
    String? name,
    ServiceUnit? unit,
    int? price,
    int? durationHours,
    double? minQty,
    bool? isActive,
    int? sortOrder,
  }) =>
      LaundryService(
        id: id ?? this.id,
        name: name ?? this.name,
        unit: unit ?? this.unit,
        price: price ?? this.price,
        durationHours: durationHours ?? this.durationHours,
        minQty: minQty ?? this.minQty,
        isActive: isActive ?? this.isActive,
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'unit': unit.code,
        'price': price,
        'duration_hours': durationHours,
        'min_qty': minQty,
        'is_active': isActive ? 1 : 0,
        'sort_order': sortOrder,
      };

  factory LaundryService.fromMap(Map<String, Object?> m) => LaundryService(
        id: m['id'] as int,
        name: m['name'] as String,
        unit: ServiceUnit.fromCode(m['unit'] as String?),
        price: m['price'] as int,
        durationHours: m['duration_hours'] as int,
        minQty: (m['min_qty'] as num?)?.toDouble() ?? 0,
        isActive: (m['is_active'] as int? ?? 1) == 1,
        sortOrder: m['sort_order'] as int? ?? 0,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(m['updated_at'] as int),
      );
}

/// 6 jam · 1 hari · 2 hari 12 jam
String formatDuration(int hours) {
  if (hours < 24) return '$hours jam';
  final d = hours ~/ 24;
  final h = hours % 24;
  return h == 0 ? '$d hari' : '$d hari $h jam';
}
