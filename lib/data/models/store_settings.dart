import '../../core/business/business.dart';

enum ThemePref {
  system('Ikuti sistem'),
  light('Terang'),
  dark('Gelap');

  const ThemePref(this.label);
  final String label;
}

class StoreSettings {
  /// Nilai awal sesuai jenis usaha aktif (nama toko & pesan struk).
  factory StoreSettings.defaults() =>
      StoreSettings(storeName: Biz.current.defaultStoreName, receiptFooter: Biz.current.receiptFooter);

  const StoreSettings({
    this.storeName = 'Toko Saya',
    this.address = '',
    this.phone = '',
    this.receiptFooter = 'Terima kasih, sampai jumpa lagi!',
    this.showAddressOnReceipt = true,
    this.defaultMinStock = 5,
    this.allowNegativeStock = false,
    this.servicePercent = 0,
    this.taxPercent = 0,
    this.themePref = ThemePref.system,
    this.currencyCode = 'IDR',
    this.logo = '',
  });

  final String storeName;
  final String address;
  final String phone;
  final String receiptFooter;
  final bool showAddressOnReceipt;

  /// Batas stok menipis default (bisa ditimpa per produk).
  final double defaultMinStock;

  /// Default false: transaksi ditolak bila stok tidak cukup.
  final bool allowNegativeStock;

  /// Biaya layanan (service charge) dalam persen. 0 = tidak dipakai.
  final double servicePercent;

  /// Pajak restoran (PB1) dalam persen, dihitung dari subtotal + layanan. 0 = tidak dipakai.
  final double taxPercent;
  final ThemePref themePref;

  /// Logo struk: PNG kecil dalam base64. Kosong = tidak ada.
  final String logo;

  /// Saat ini hanya IDR yang didukung.
  final String currencyCode;

  StoreSettings copyWith({
    String? storeName,
    String? address,
    String? phone,
    String? receiptFooter,
    bool? showAddressOnReceipt,
    double? defaultMinStock,
    bool? allowNegativeStock,
    double? servicePercent,
    double? taxPercent,
    ThemePref? themePref,
    String? logo,
  }) =>
      StoreSettings(
        storeName: storeName ?? this.storeName,
        address: address ?? this.address,
        phone: phone ?? this.phone,
        receiptFooter: receiptFooter ?? this.receiptFooter,
        showAddressOnReceipt: showAddressOnReceipt ?? this.showAddressOnReceipt,
        defaultMinStock: defaultMinStock ?? this.defaultMinStock,
        allowNegativeStock: allowNegativeStock ?? this.allowNegativeStock,
        servicePercent: servicePercent ?? this.servicePercent,
        taxPercent: taxPercent ?? this.taxPercent,
        themePref: themePref ?? this.themePref,
        currencyCode: currencyCode,
        logo: logo ?? this.logo,
      );

  Map<String, Object?> toJson() => {
        'storeName': storeName,
        'address': address,
        'phone': phone,
        'receiptFooter': receiptFooter,
        'showAddressOnReceipt': showAddressOnReceipt,
        'defaultMinStock': defaultMinStock,
        'allowNegativeStock': allowNegativeStock,
        'servicePercent': servicePercent,
        'taxPercent': taxPercent,
        'themePref': themePref.name,
        'currencyCode': currencyCode,
        'logo': logo,
      };

  factory StoreSettings.fromJson(Map<String, Object?> j) {
    final d = StoreSettings.defaults();
    return StoreSettings(
      storeName: (j['storeName'] as String?) ?? d.storeName,
      address: (j['address'] as String?) ?? d.address,
      phone: (j['phone'] as String?) ?? d.phone,
      receiptFooter: (j['receiptFooter'] as String?) ?? d.receiptFooter,
      showAddressOnReceipt: (j['showAddressOnReceipt'] as bool?) ?? d.showAddressOnReceipt,
      defaultMinStock: (j['defaultMinStock'] as num?)?.toDouble() ?? d.defaultMinStock,
      allowNegativeStock: (j['allowNegativeStock'] as bool?) ?? d.allowNegativeStock,
      servicePercent: (j['servicePercent'] as num?)?.toDouble() ?? d.servicePercent,
      taxPercent: (j['taxPercent'] as num?)?.toDouble() ?? d.taxPercent,
      themePref: ThemePref.values.firstWhere(
        (t) => t.name == j['themePref'],
        orElse: () => ThemePref.system,
      ),
      logo: (j['logo'] as String?) ?? '',
    );
  }
}
