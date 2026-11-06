import 'package:flutter/material.dart';

import '../brand/brand.dart';

/// Jenis usaha yang didukung KasirPro. Dipilih saat pertama kali membuka
/// aplikasi; setiap jenis punya database, pengaturan, warna, istilah, dan
/// fitur sendiri.
enum BusinessType { warung, kafe, salon, bengkel, cell, laundry }

/// Profil satu jenis usaha: identitas + istilah + fitur yang aktif.
class BusinessProfile {
  const BusinessProfile({
    required this.type,
    required this.brand,
    required this.icon,
    required this.title,
    required this.pitch,
    required this.storeNoun,
    required this.itemsTab,
    required this.itemsTabIcon,
    required this.itemsTabIconActive,
    required this.itemNoun,
    required this.searchHint,
    required this.units,
    this.decimalUnits = const {},
    required this.defaultUnit,
    this.defaultTrackStock = true,
    this.barcode = false,
    this.staffTitle,
    this.orderType = false,
    this.vehicle = false,
    this.device = false,
    this.serviceCharge = false,
    required this.openOrdersTitle,
    required this.openOrdersButton,
    required this.openOrdersIcon,
    required this.saveOpenOrderLabel,
    this.ticketTitle,
    this.quickNotes = const [],
    this.notePlaceholder = 'mis. catatan khusus',
    this.receiptFooter = 'Terima kasih, sampai jumpa lagi!',
  });

  final BusinessType type;
  final BrandConfig brand;
  final IconData icon;

  /// Nama jenis usaha untuk ditampilkan, mis. "Kafe & Resto".
  final String title;

  /// Satu kalimat penjelas di layar pilih usaha.
  final String pitch;

  /// Kata ganti usaha, mis. "warung", "kafe", "bengkel".
  final String storeNoun;

  /// Label tab katalog, mis. "Produk", "Menu", "Layanan".
  final String itemsTab;
  final IconData itemsTabIcon;
  final IconData itemsTabIconActive;

  /// Kata benda item, mis. "produk", "menu", "layanan".
  final String itemNoun;
  final String searchHint;

  final List<String> units;
  final Set<String> decimalUnits;
  final String defaultUnit;

  /// Nilai awal "Lacak stok" saat menambah item baru.
  final bool defaultTrackStock;

  /// Pindai barcode di kasir & form produk.
  final bool barcode;

  /// Sebutan karyawan pengerja (mis. "Stylist"); null = fitur karyawan & komisi mati.
  final String? staffTitle;

  /// Makan di sini / bawa pulang + nomor meja (kafe).
  final bool orderType;

  /// Plat, merk/tipe, KM (bengkel).
  final bool vehicle;

  /// Merk/tipe HP, IMEI, kelengkapan (konter HP).
  final bool device;

  /// Biaya layanan (service charge) di pengaturan.
  final bool serviceCharge;

  /// Transaksi yang disimpan dulu & dibayar belakangan.
  final String openOrdersTitle;
  final String openOrdersButton;
  final IconData openOrdersIcon;
  final String saveOpenOrderLabel;

  /// Tiket yang bisa dibagikan sebelum bayar (tiket dapur / SPK / tanda terima); null = tidak ada.
  final String? ticketTitle;

  final List<String> quickNotes;
  final String notePlaceholder;
  final String receiptFooter;

  bool get hasStaff => staffTitle != null;
  bool get hasComplaint => vehicle || device;
  String get staffLower => (staffTitle ?? 'karyawan').toLowerCase();
  String get storeTitle => storeNoun[0].toUpperCase() + storeNoun.substring(1);
  String get defaultStoreName => '$storeTitle Saya';
  bool get isLaundry => type == BusinessType.laundry;
}

/// Semua profil, urut seperti di layar pilih usaha.
abstract final class Businesses {
  static const warung = BusinessProfile(
    type: BusinessType.warung,
    brand: BrandConfig.warung,
    icon: Icons.storefront_rounded,
    title: 'Warung & Toko',
    pitch: 'Sembako, kelontong, minimarket. Stok, barcode, & laporan laba.',
    storeNoun: 'warung',
    itemsTab: 'Produk',
    itemsTabIcon: Icons.inventory_2_outlined,
    itemsTabIconActive: Icons.inventory_2_rounded,
    itemNoun: 'produk',
    searchHint: 'Cari nama atau kode produk',
    units: ['pcs', 'bungkus', 'botol', 'sachet', 'kg', 'liter', 'dus', 'renteng'],
    decimalUnits: {'kg', 'liter'},
    defaultUnit: 'pcs',
    barcode: true,
    openOrdersTitle: 'Transaksi tersimpan',
    openOrdersButton: 'Tersimpan',
    openOrdersIcon: Icons.bookmark_outline_rounded,
    saveOpenOrderLabel: 'Simpan dulu',
    notePlaceholder: 'mis. bungkus terpisah',
    receiptFooter: 'Terima kasih sudah berbelanja!',
  );

  static const kafe = BusinessProfile(
    type: BusinessType.kafe,
    brand: BrandConfig.kafe,
    icon: Icons.local_cafe_rounded,
    title: 'Kafe & Resto',
    pitch: 'Meja & bawa pulang, catatan dapur, open bill, layanan & PB1.',
    storeNoun: 'kafe',
    itemsTab: 'Menu',
    itemsTabIcon: Icons.restaurant_menu_outlined,
    itemsTabIconActive: Icons.restaurant_menu_rounded,
    itemNoun: 'menu',
    searchHint: 'Cari menu atau kode',
    units: ['cup', 'gelas', 'porsi', 'pcs', 'slice', 'botol', 'kaleng', 'pitcher', 'kg', 'liter'],
    decimalUnits: {'kg', 'liter'},
    defaultUnit: 'cup',
    defaultTrackStock: false,
    orderType: true,
    serviceCharge: true,
    openOrdersTitle: 'Pesanan tersimpan',
    openOrdersButton: 'Pesanan',
    openOrdersIcon: Icons.table_restaurant_outlined,
    saveOpenOrderLabel: 'Simpan pesanan',
    ticketTitle: 'Tiket dapur',
    quickNotes: ['Less sugar', 'Tanpa gula', 'Less ice', 'Tanpa es', 'Panas', 'Extra shot', 'Pedas', 'Tidak pedas'],
    notePlaceholder: 'mis. less sugar, tanpa bawang',
  );

  static const salon = BusinessProfile(
    type: BusinessType.salon,
    brand: BrandConfig.salon,
    icon: Icons.content_cut_rounded,
    title: 'Salon & Barbershop',
    pitch: 'Layanan & produk, stylist dengan komisi, antrian pelanggan.',
    storeNoun: 'salon',
    itemsTab: 'Layanan',
    itemsTabIcon: Icons.spa_outlined,
    itemsTabIconActive: Icons.spa_rounded,
    itemNoun: 'layanan',
    searchHint: 'Cari layanan atau produk',
    units: ['layanan', 'sesi', 'paket', 'pcs', 'botol', 'tube', 'sachet', 'pack', 'liter'],
    decimalUnits: {'liter'},
    defaultUnit: 'layanan',
    defaultTrackStock: false,
    staffTitle: 'Stylist',
    openOrdersTitle: 'Antrian',
    openOrdersButton: 'Antrian',
    openOrdersIcon: Icons.event_seat_outlined,
    saveOpenOrderLabel: 'Masuk antrian',
    notePlaceholder: 'mis. warna 6.1, potong 3 cm',
    receiptFooter: 'Terima kasih, tampil cantik selalu!',
  );

  static const bengkel = BusinessProfile(
    type: BusinessType.bengkel,
    brand: BrandConfig.bengkel,
    icon: Icons.two_wheeler_rounded,
    title: 'Bengkel',
    pitch: 'Plat & KM kendaraan, mekanik dengan komisi, SPK & estimasi.',
    storeNoun: 'bengkel',
    itemsTab: 'Jasa & Part',
    itemsTabIcon: Icons.build_outlined,
    itemsTabIconActive: Icons.build_rounded,
    itemNoun: 'item',
    searchHint: 'Cari jasa, part, atau kode',
    units: ['jasa', 'pcs', 'set', 'pasang', 'botol', 'liter', 'unit', 'meter'],
    decimalUnits: {'liter', 'meter'},
    defaultUnit: 'jasa',
    defaultTrackStock: false,
    barcode: true,
    staffTitle: 'Mekanik',
    vehicle: true,
    openOrdersTitle: 'Servis berjalan',
    openOrdersButton: 'Servis',
    openOrdersIcon: Icons.two_wheeler_outlined,
    saveOpenOrderLabel: 'Simpan servis',
    ticketTitle: 'SPK',
    notePlaceholder: 'mis. pakai oli MPX, cek ulang rem',
    receiptFooter: 'Terima kasih, semoga lancar di jalan!',
  );

  static const cell = BusinessProfile(
    type: BusinessType.cell,
    brand: BrandConfig.cell,
    icon: Icons.smartphone_rounded,
    title: 'Konter HP',
    pitch: 'Pulsa & token, aksesoris, servis HP dengan teknisi & tanda terima.',
    storeNoun: 'konter',
    itemsTab: 'Produk',
    itemsTabIcon: Icons.phone_android_outlined,
    itemsTabIconActive: Icons.phone_android_rounded,
    itemNoun: 'produk',
    searchHint: 'Cari pulsa, aksesoris, atau jasa',
    units: ['pcs', 'unit', 'voucher', 'paket', 'jasa', 'set', 'meter'],
    decimalUnits: {'meter'},
    defaultUnit: 'pcs',
    barcode: true,
    staffTitle: 'Teknisi',
    device: true,
    openOrdersTitle: 'Servis berjalan',
    openOrdersButton: 'Servis',
    openOrdersIcon: Icons.phonelink_setup_outlined,
    saveOpenOrderLabel: 'Simpan servis',
    ticketTitle: 'Tanda terima servis',
    notePlaceholder: 'mis. no. tujuan 0812…, IMEI unit',
    receiptFooter: 'Terima kasih! Garansi servis 7 hari dengan struk ini.',
  );

  /// Laundry memakai modul sendiri; profil ini hanya untuk identitas & layar pilih usaha.
  static const laundry = BusinessProfile(
    type: BusinessType.laundry,
    brand: BrandConfig.laundry,
    icon: Icons.local_laundry_service_rounded,
    title: 'Laundry',
    pitch: 'Terima cucian kiloan & satuan, status, DP & pelunasan, WhatsApp.',
    storeNoun: 'laundry',
    itemsTab: 'Layanan',
    itemsTabIcon: Icons.local_laundry_service_outlined,
    itemsTabIconActive: Icons.local_laundry_service_rounded,
    itemNoun: 'layanan',
    searchHint: 'Cari',
    units: ['kg', 'pcs'],
    defaultUnit: 'kg',
    openOrdersTitle: 'Pesanan',
    openOrdersButton: 'Pesanan',
    openOrdersIcon: Icons.receipt_long_outlined,
    saveOpenOrderLabel: 'Simpan',
  );

  static const all = [warung, kafe, salon, bengkel, cell, laundry];

  static BusinessProfile of(BusinessType t) => all.firstWhere((b) => b.type == t);
}

/// Jenis usaha yang sedang aktif. Diset oleh BootApp sebelum aplikasi
/// dibangun; berganti usaha = BootApp memuat ulang seluruh aplikasi.
abstract final class Biz {
  static BusinessProfile current = Businesses.warung;
}

/// Singkatan untuk [Biz.current] di UI.
BusinessProfile get biz => Biz.current;

extension StringCaps on String {
  String get capitalized => isEmpty ? this : this[0].toUpperCase() + substring(1);
}
