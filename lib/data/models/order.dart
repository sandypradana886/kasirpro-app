import 'dart:convert';

import '../../core/business/business.dart';
import '../../domain/discount.dart';

/// Jenis pesanan kafe.
enum OrderType {
  dineIn('dine_in', 'Makan di sini', 'Dine-in'),
  takeAway('take_away', 'Bawa pulang', 'Take-away');

  const OrderType(this.code, this.label, this.short);
  final String code;
  final String label;
  final String short;

  static OrderType fromCode(String? code) =>
      OrderType.values.firstWhere((t) => t.code == code, orElse: () => OrderType.dineIn);
}

/// Identitas transaksi. Satu model untuk semua jenis usaha; kolom yang
/// dipakai mengikuti fitur usaha aktif ([Biz.current]):
/// - kafe: jenis pesanan + meja
/// - bengkel: plat, merk/tipe, KM, keluhan
/// - konter HP: merk/tipe HP, IMEI, kelengkapan, keluhan
/// - semua: pelanggan, dan karyawan utama (bila usaha punya fitur karyawan)
class OrderInfo {
  const OrderInfo({
    this.type = OrderType.dineIn,
    this.tableLabel,
    this.plateNumber,
    this.vehicleName,
    this.odometer,
    this.deviceName,
    this.deviceImei,
    this.accessories,
    this.complaint,
    this.customerName,
    this.customerPhone,
    this.staffId,
    this.staffName,
  });

  final OrderType type;
  final String? tableLabel;
  final String? plateNumber;
  final String? vehicleName;
  final int? odometer;
  final String? deviceName;
  final String? deviceImei;

  /// Kelengkapan yang dititipkan (servis HP).
  final String? accessories;
  final String? complaint;
  final String? customerName;
  final String? customerPhone;

  /// Karyawan utama (bawaan untuk jasa baru).
  final int? staffId;
  final String? staffName;

  /// Nomor meja hanya berlaku untuk makan di tempat.
  String? get table => type == OrderType.dineIn ? _clean(tableLabel) : null;
  String? get plate => _clean(plateNumber)?.toUpperCase();
  String? get vehicle => _clean(vehicleName);
  String? get device => _clean(deviceName);
  String? get imei => _clean(deviceImei);
  String? get kelengkapan => _clean(accessories);
  String? get keluhan => _clean(complaint);
  String? get customer => _clean(customerName);
  String? get phone => _clean(customerPhone);
  bool get hasDevice => device != null || imei != null;

  /// Cukup untuk dicari di daftar transaksi tersimpan.
  bool get hasIdentity => table != null || plate != null || hasDevice || customer != null;

  /// Ringkasan satu baris, mis. "Makan di sini · Meja 4 · Budi" atau
  /// "B 1234 XYZ · Honda Beat · Mekanik: Joko".
  String describe() {
    final biz = Biz.current;
    final parts = <String>[
      if (biz.orderType) type.label,
      if (biz.orderType && table != null) 'Meja $table',
      if (plate != null) plate!,
      if (vehicle != null) vehicle!,
      if (device != null) device!,
      if (customer != null) customer!,
      if (staffName != null) '${biz.staffTitle ?? 'Karyawan'}: $staffName',
    ];
    return parts.isEmpty ? 'Pelanggan umum' : parts.join(' · ');
  }

  /// Judul singkat untuk daftar transaksi tersimpan.
  String get title {
    if (table != null) return 'Meja $table';
    if (plate != null) return plate!;
    final parts = [if (device != null) device!, if (customer != null) customer!];
    if (parts.isNotEmpty) return parts.join(' · ');
    return Biz.current.orderType ? type.label : 'Pelanggan umum';
  }

  /// Kolom database (tabel sales & open_orders).
  Map<String, Object?> toRow() => {
        'order_type': type.code,
        'table_label': table,
        'vehicle_plate': plate,
        'vehicle_name': vehicle,
        'odometer': odometer,
        'device_name': device,
        'device_imei': imei,
        'accessories': kelengkapan,
        'complaint': keluhan,
        'customer_name': customer,
        'customer_phone': phone,
      };

  factory OrderInfo.fromRow(Map<String, Object?> m, {int? staffId, String? staffName}) => OrderInfo(
        type: OrderType.fromCode(m['order_type'] as String?),
        tableLabel: m['table_label'] as String?,
        plateNumber: m['vehicle_plate'] as String?,
        vehicleName: m['vehicle_name'] as String?,
        odometer: (m['odometer'] as num?)?.toInt(),
        deviceName: m['device_name'] as String?,
        deviceImei: m['device_imei'] as String?,
        accessories: m['accessories'] as String?,
        complaint: m['complaint'] as String?,
        customerName: m['customer_name'] as String?,
        customerPhone: m['customer_phone'] as String?,
        staffId: staffId,
        staffName: staffName,
      );

  static String? _clean(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();

  @override
  bool operator ==(Object other) =>
      other is OrderInfo &&
      other.type == type &&
      other.table == table &&
      other.plate == plate &&
      other.vehicle == vehicle &&
      other.odometer == odometer &&
      other.device == device &&
      other.imei == imei &&
      other.kelengkapan == kelengkapan &&
      other.keluhan == keluhan &&
      other.customer == customer &&
      other.phone == phone &&
      other.staffId == staffId &&
      other.staffName == staffName;

  @override
  int get hashCode => Object.hash(
      type, table, plate, vehicle, odometer, device, imei, kelengkapan, keluhan, customer, phone, staffId, staffName);
}

/// Satu baris transaksi tersimpan. Produk dimuat ulang dari database saat dibuka,
/// sehingga item yang diarsipkan bisa dikenali.
class OpenOrderLine {
  const OpenOrderLine({
    required this.productId,
    required this.name,
    required this.qty,
    required this.unitPrice,
    this.discount = const Discount.none(),
    this.note,
    this.staffId,
  });

  final int productId;
  final String name;
  final double qty;
  final int unitPrice;
  final Discount discount;
  final String? note;
  final int? staffId;

  Map<String, Object?> toJson() => {
        'product_id': productId,
        'name': name,
        'qty': qty,
        'unit_price': unitPrice,
        'discount_type': discount.type.name,
        'discount_value': discount.value,
        if (note != null) 'note': note,
        if (staffId != null) 'staff_id': staffId,
      };

  factory OpenOrderLine.fromJson(Map<String, Object?> j) => OpenOrderLine(
        productId: (j['product_id'] as num).toInt(),
        name: j['name'] as String? ?? '',
        qty: (j['qty'] as num).toDouble(),
        unitPrice: (j['unit_price'] as num).toInt(),
        discount: discountFromJson(j['discount_type'] as String?, (j['discount_value'] as num?)?.toInt() ?? 0),
        note: j['note'] as String?,
        staffId: (j['staff_id'] as num?)?.toInt(),
      );
}

Discount discountFromJson(String? type, int value) {
  if (value <= 0) return const Discount.none();
  return type == DiscountType.percent.name ? Discount.percent(value) : Discount.nominal(value);
}

class OpenOrder {
  const OpenOrder({
    required this.id,
    required this.info,
    required this.lines,
    required this.discount,
    required this.total,
    required this.itemQty,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final OrderInfo info;
  final List<OpenOrderLine> lines;
  final Discount discount;

  /// Total saat terakhir disimpan (untuk daftar; dihitung ulang saat dibuka).
  final int total;
  final double itemQty;
  final DateTime createdAt;
  final DateTime updatedAt;

  static String encodePayload(List<OpenOrderLine> lines, Discount discount, {String? staffName}) => jsonEncode({
        'lines': [for (final l in lines) l.toJson()],
        'discount_type': discount.type.name,
        'discount_value': discount.value,
        if (staffName != null) 'staff_name': staffName,
      });

  factory OpenOrder.fromMap(Map<String, Object?> m) {
    final payload = jsonDecode(m['payload'] as String) as Map<String, Object?>;
    return OpenOrder(
      id: m['id'] as int,
      info:
          OrderInfo.fromRow(m, staffId: (m['staff_id'] as num?)?.toInt(), staffName: payload['staff_name'] as String?),
      lines: [
        for (final l in (payload['lines'] as List? ?? const []))
          OpenOrderLine.fromJson(Map<String, Object?>.from(l as Map)),
      ],
      discount:
          discountFromJson(payload['discount_type'] as String?, (payload['discount_value'] as num?)?.toInt() ?? 0),
      total: (m['total'] as num).toInt(),
      itemQty: (m['item_qty'] as num).toDouble(),
      createdAt: DateTime.fromMillisecondsSinceEpoch((m['created_at'] as num).toInt()),
      updatedAt: DateTime.fromMillisecondsSinceEpoch((m['updated_at'] as num).toInt()),
    );
  }
}
