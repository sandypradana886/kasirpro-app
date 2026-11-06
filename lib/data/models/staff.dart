/// Karyawan salon (stylist, kapster, terapis) dengan komisi per layanan.
class Staff {
  const Staff({
    this.id,
    required this.name,
    this.phone,
    this.commissionPercent = 0,
    this.isActive = true,
    required this.createdAt,
  });

  final int? id;
  final String name;
  final String? phone;

  /// Persentase dari nilai item (setelah diskon item) yang menjadi hak karyawan.
  final double commissionPercent;
  final bool isActive;
  final DateTime createdAt;

  /// Komisi dibulatkan ke Rupiah terdekat.
  int commissionFor(int amount) =>
      amount <= 0 || commissionPercent <= 0 ? 0 : (amount * commissionPercent / 100).round();

  factory Staff.fromMap(Map<String, Object?> m) => Staff(
        id: m['id'] as int?,
        name: m['name'] as String,
        phone: m['phone'] as String?,
        commissionPercent: (m['commission_percent'] as num?)?.toDouble() ?? 0,
        isActive: ((m['is_active'] as num?) ?? 1) == 1,
        createdAt: DateTime.fromMillisecondsSinceEpoch((m['created_at'] as num).toInt()),
      );

  Map<String, Object?> toMap() => {
        'name': name.trim(),
        'phone': (phone == null || phone!.trim().isEmpty) ? null : phone!.trim(),
        'commission_percent': commissionPercent,
        'is_active': isActive ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  Staff copyWith({String? name, String? phone, double? commissionPercent, bool? isActive}) => Staff(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        commissionPercent: commissionPercent ?? this.commissionPercent,
        isActive: isActive ?? this.isActive,
        createdAt: createdAt,
      );
}

/// Rekap komisi satu karyawan dalam satu periode.
class StaffCommission {
  const StaffCommission({
    required this.staffId,
    required this.name,
    required this.itemCount,
    required this.revenue,
    required this.commission,
  });

  final int? staffId;
  final String name;
  final double itemCount;

  /// Nilai layanan yang dikerjakan (setelah diskon item).
  final int revenue;
  final int commission;
}
