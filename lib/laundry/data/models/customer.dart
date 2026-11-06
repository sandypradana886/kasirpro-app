class Customer {
  const Customer({
    this.id,
    required this.name,
    this.phone = '',
    this.address = '',
    this.note = '',
    this.createdAt,
  });

  final int? id;
  final String name;

  /// Disimpan dalam bentuk yang diketik kasir; dinormalisasi saat membuka WhatsApp.
  final String phone;
  final String address;
  final String note;
  final DateTime? createdAt;

  bool get hasPhone => phone.replaceAll(RegExp(r'[^0-9]'), '').length >= 8;

  Customer copyWith({String? name, String? phone, String? address, String? note}) => Customer(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        address: address ?? this.address,
        note: note ?? this.note,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'phone': phone,
        'address': address,
        'note': note,
      };

  factory Customer.fromMap(Map<String, Object?> m) => Customer(
        id: m['id'] as int,
        name: m['name'] as String,
        phone: m['phone'] as String? ?? '',
        address: m['address'] as String? ?? '',
        note: m['note'] as String? ?? '',
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );
}

/// Pelanggan beserta ringkasan riwayatnya (untuk daftar & detail).
class CustomerSummary {
  const CustomerSummary({
    required this.customer,
    required this.orderCount,
    required this.totalSpent,
    required this.outstanding,
    required this.activeOrders,
    this.lastOrderAt,
  });

  final Customer customer;

  /// Jumlah nota yang tidak dibatalkan.
  final int orderCount;
  final int totalSpent;

  /// Piutang: cucian yang sudah diambil tetapi belum lunas.
  /// Cucian yang masih di laundry tidak dihitung — dibayar saat diambil.
  final int outstanding;

  /// Cucian yang belum diambil.
  final int activeOrders;
  final DateTime? lastOrderAt;

  factory CustomerSummary.fromMap(Map<String, Object?> m) => CustomerSummary(
        customer: Customer.fromMap(m),
        orderCount: (m['order_count'] as int?) ?? 0,
        totalSpent: (m['total_spent'] as int?) ?? 0,
        outstanding: (m['outstanding'] as int?) ?? 0,
        activeOrders: (m['active_orders'] as int?) ?? 0,
        lastOrderAt: m['last_order_at'] == null ? null : DateTime.fromMillisecondsSinceEpoch(m['last_order_at'] as int),
      );
}
