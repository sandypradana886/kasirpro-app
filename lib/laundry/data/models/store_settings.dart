enum ThemePref {
  system('Ikuti sistem'),
  light('Terang'),
  dark('Gelap');

  const ThemePref(this.label);
  final String label;
}

const List<String> kDefaultPerfumes = ['Lavender', 'Sakura', 'Downy Mystique', 'Bayi (lembut)', 'Tanpa parfum'];

class StoreSettings {
  const StoreSettings({
    this.storeName = 'Laundry Saya',
    this.address = '',
    this.phone = '',
    this.openHours = '08.00 – 21.00',
    this.paymentInfo = '',
    this.notaFooter = 'Cucian yang tidak diambil lebih dari 30 hari di luar tanggung jawab kami. Terima kasih!',
    this.showAddressOnNota = true,
    this.kilatPercent = 50,
    this.kilatHours = 24,
    this.expressPercent = 100,
    this.expressHours = 6,
    this.perfumes = kDefaultPerfumes,
    this.reminderDays = 3,
    this.themePref = ThemePref.system,
    this.logo = '',
  });

  final String storeName;
  final String address;
  final String phone;
  final String openHours;

  /// Info rekening/QRIS yang disisipkan di pesan tagihan WhatsApp.
  final String paymentInfo;
  final String notaFooter;
  final bool showAddressOnNota;

  /// Biaya tambahan & durasi layanan kilat.
  final int kilatPercent;
  final int kilatHours;

  /// Biaya tambahan & durasi layanan express.
  final int expressPercent;
  final int expressHours;

  /// Pilihan parfum saat terima cucian.
  final List<String> perfumes;

  /// Cucian siap yang belum diambil lebih dari sekian hari ditandai perlu diingatkan.
  final int reminderDays;
  final ThemePref themePref;

  /// Logo nota: PNG kecil dalam base64. Kosong = tidak ada.
  final String logo;

  StoreSettings copyWith({
    String? storeName,
    String? address,
    String? phone,
    String? openHours,
    String? paymentInfo,
    String? notaFooter,
    bool? showAddressOnNota,
    int? kilatPercent,
    int? kilatHours,
    int? expressPercent,
    int? expressHours,
    List<String>? perfumes,
    int? reminderDays,
    ThemePref? themePref,
    String? logo,
  }) =>
      StoreSettings(
        storeName: storeName ?? this.storeName,
        address: address ?? this.address,
        phone: phone ?? this.phone,
        openHours: openHours ?? this.openHours,
        paymentInfo: paymentInfo ?? this.paymentInfo,
        notaFooter: notaFooter ?? this.notaFooter,
        showAddressOnNota: showAddressOnNota ?? this.showAddressOnNota,
        kilatPercent: kilatPercent ?? this.kilatPercent,
        kilatHours: kilatHours ?? this.kilatHours,
        expressPercent: expressPercent ?? this.expressPercent,
        expressHours: expressHours ?? this.expressHours,
        perfumes: perfumes ?? this.perfumes,
        reminderDays: reminderDays ?? this.reminderDays,
        themePref: themePref ?? this.themePref,
        logo: logo ?? this.logo,
      );

  Map<String, Object?> toJson() => {
        'storeName': storeName,
        'address': address,
        'phone': phone,
        'openHours': openHours,
        'paymentInfo': paymentInfo,
        'notaFooter': notaFooter,
        'showAddressOnNota': showAddressOnNota,
        'kilatPercent': kilatPercent,
        'kilatHours': kilatHours,
        'expressPercent': expressPercent,
        'expressHours': expressHours,
        'perfumes': perfumes,
        'reminderDays': reminderDays,
        'themePref': themePref.name,
        'logo': logo,
      };

  factory StoreSettings.fromJson(Map<String, Object?> j) {
    const d = StoreSettings();
    int i(String k, int def) => (j[k] as num?)?.toInt() ?? def;
    return StoreSettings(
      storeName: (j['storeName'] as String?) ?? d.storeName,
      address: (j['address'] as String?) ?? d.address,
      phone: (j['phone'] as String?) ?? d.phone,
      openHours: (j['openHours'] as String?) ?? d.openHours,
      paymentInfo: (j['paymentInfo'] as String?) ?? d.paymentInfo,
      notaFooter: (j['notaFooter'] as String?) ?? d.notaFooter,
      showAddressOnNota: (j['showAddressOnNota'] as bool?) ?? d.showAddressOnNota,
      kilatPercent: i('kilatPercent', d.kilatPercent),
      kilatHours: i('kilatHours', d.kilatHours),
      expressPercent: i('expressPercent', d.expressPercent),
      expressHours: i('expressHours', d.expressHours),
      perfumes: (j['perfumes'] as List?)?.whereType<String>().toList() ?? d.perfumes,
      reminderDays: i('reminderDays', d.reminderDays),
      themePref: ThemePref.values.firstWhere((t) => t.name == j['themePref'], orElse: () => ThemePref.system),
      logo: (j['logo'] as String?) ?? '',
    );
  }
}
