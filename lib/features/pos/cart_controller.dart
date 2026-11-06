import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/units.dart';
import '../../data/models/order.dart';
import '../../data/models/product.dart';
import '../../data/models/staff.dart';
import '../../data/models/store_settings.dart';
import '../../domain/cart.dart';
import '../../domain/discount.dart';

/// State keranjang global, sehingga tidak hilang saat pindah tab.
/// Setiap method yang bisa gagal mengembalikan pesan error (String) atau null.
class CartNotifier extends Notifier<CartState> {
  @override
  CartState build() {
    // Biaya layanan & pajak mengikuti pengaturan tanpa mengosongkan keranjang.
    ref.listen(settingsProvider.select(_chargesOf), (_, next) => state = state.copyWith(charges: next));
    return CartState(charges: _chargesOf(ref.read(settingsProvider)));
  }

  static Charges _chargesOf(StoreSettings s) => Charges(servicePercent: s.servicePercent, taxPercent: s.taxPercent);

  bool get _allowNegative => ref.read(settingsProvider).allowNegativeStock;

  String? _checkStock(Product p, double qty) {
    if (!p.trackStock || _allowNegative) return null;
    if (p.stock <= 0) return 'Stok ${p.name} habis.';
    if (qty > p.stock + 1e-9) return 'Stok ${p.name} tinggal ${qtyText(p.stock)} ${p.unit}.';
    return null;
  }

  String? add(Product p, {double qty = 1}) {
    if (p.id == null) return 'Item tidak valid.';
    final lines = [...state.lines];
    final idx = lines.indexWhere((l) => l.product.id == p.id);
    final current = idx >= 0 ? lines[idx].qty : 0.0;
    final next = roundQty(current + qty);
    final err = _checkStock(p, next);
    if (err != null) return err;
    if (idx >= 0) {
      lines[idx] = lines[idx].copyWith(qty: next, product: p);
    } else {
      // Layanan baru otomatis dikerjakan stylist utama transaksi ini.
      final info = state.info;
      final assign = !p.trackStock && info.staffId != null;
      lines.add(CartLine(
        product: p,
        qty: next,
        unitPrice: p.sellPrice,
        staffId: assign ? info.staffId : null,
        staffName: assign ? info.staffName : null,
        commissionPercent: assign ? _staffPercent[info.staffId] ?? 0 : 0,
      ));
    }
    state = state.copyWith(lines: lines);
    return null;
  }

  String? setQty(int productId, double qty) {
    final idx = state.lines.indexWhere((l) => l.productId == productId);
    if (idx < 0) return null;
    final line = state.lines[idx];
    final q = roundQty(qty);
    if (q <= 0) {
      remove(productId);
      return null;
    }
    if (!line.product.allowsDecimal && q != q.roundToDouble()) {
      return 'Jumlah ${line.product.unit} harus bilangan bulat.';
    }
    final err = _checkStock(line.product, q);
    if (err != null) return err;
    final lines = [...state.lines];
    lines[idx] = line.copyWith(qty: q);
    state = state.copyWith(lines: lines);
    return null;
  }

  String? increment(int productId) {
    final q = state.qtyOf(productId);
    return setQty(productId, q + 1);
  }

  String? decrement(int productId) {
    final q = state.qtyOf(productId);
    return setQty(productId, q - 1 < 0 ? 0 : q - 1);
  }

  /// Ubah qty, harga manual, diskon, dan catatan item sekaligus (dari lembar edit item).
  String? updateLine(int productId,
      {required double qty, required int unitPrice, required Discount discount, String? note}) {
    final idx = state.lines.indexWhere((l) => l.productId == productId);
    if (idx < 0) return 'Item tidak ditemukan di keranjang.';
    if (unitPrice <= 0) return 'Harga harus lebih dari Rp0.';
    if (discount.type == DiscountType.percent && discount.value > 100) return 'Diskon maksimal 100%.';
    final line = state.lines[idx];
    final q = roundQty(qty);
    if (q <= 0) return 'Jumlah harus lebih dari 0.';
    if (!line.product.allowsDecimal && q != q.roundToDouble()) {
      return 'Jumlah ${line.product.unit} harus bilangan bulat.';
    }
    final err = _checkStock(line.product, q);
    if (err != null) return err;
    final updated = line.copyWith(qty: q, unitPrice: unitPrice, discount: discount, note: note?.trim() ?? line.note);
    if (discount.type == DiscountType.nominal && discount.value > updated.gross) {
      return 'Diskon melebihi subtotal item.';
    }
    final lines = [...state.lines];
    lines[idx] = updated;
    state = state.copyWith(lines: lines);
    return null;
  }

  void setNote(int productId, String note) {
    final idx = state.lines.indexWhere((l) => l.productId == productId);
    if (idx < 0) return;
    final lines = [...state.lines];
    lines[idx] = lines[idx].copyWith(note: note.trim());
    state = state.copyWith(lines: lines);
  }

  /// Mengembalikan baris yang dihapus (untuk tombol "Urungkan").
  void restoreLine(CartLine line, int index) {
    if (state.lines.any((l) => l.productId == line.productId)) return;
    final lines = [...state.lines]..insert(index.clamp(0, state.lines.length), line);
    state = state.copyWith(lines: lines);
  }

  void remove(int productId) {
    state = state.copyWith(lines: state.lines.where((l) => l.productId != productId).toList());
    // Keranjang kosong: diskon transaksi direset, info meja dibiarkan (agar "Urungkan" utuh).
    if (state.isEmpty) state = state.copyWith(discount: const Discount.none());
  }

  String? setDiscount(Discount discount) {
    if (discount.type == DiscountType.percent && discount.value > 100) return 'Diskon maksimal 100%.';
    if (discount.type == DiscountType.nominal && discount.value > state.itemsSubtotal) {
      return 'Diskon melebihi subtotal transaksi.';
    }
    state = state.copyWith(discount: discount);
    return null;
  }

  /// Persen komisi stylist utama (disimpan saat dipilih agar add() tetap sinkron).
  final Map<int, double> _staffPercent = {};

  /// Mengganti info pelanggan. Bila stylist utama berganti, layanan yang
  /// belum punya pengerja atau dikerjakan stylist lama ikut dipindahkan.
  void setInfo(OrderInfo info, {Staff? staff}) {
    if (staff?.id != null) _staffPercent[staff!.id!] = staff.commissionPercent;
    final oldId = state.info.staffId;
    final lines = [
      for (final l in state.lines)
        if (!l.product.trackStock && info.staffId != null && (l.staffId == null || l.staffId == oldId))
          l.copyWith(
            staffId: info.staffId,
            staffName: info.staffName,
            commissionPercent: _staffPercent[info.staffId] ?? l.commissionPercent,
          )
        else
          l,
    ];
    state = state.copyWith(info: info, lines: lines);
  }

  /// Memasang/menghapus karyawan pengerja satu item.
  void setLineStaff(int productId, Staff? staff) {
    final idx = state.lines.indexWhere((l) => l.productId == productId);
    if (idx < 0) return;
    final lines = [...state.lines];
    lines[idx] = staff == null
        ? lines[idx].copyWith(clearStaff: true)
        : lines[idx].copyWith(staffId: staff.id, staffName: staff.name, commissionPercent: staff.commissionPercent);
    state = state.copyWith(lines: lines);
  }

  /// Membuka antrian ke keranjang. Item yang sudah diarsipkan
  /// dilewati dan namanya dikembalikan agar kasir tahu.
  Future<List<String>> loadOpenOrder(OpenOrder order) async {
    final repo = ref.read(productRepositoryProvider);
    final staff = {for (final s in await ref.read(staffRepositoryProvider).list()) s.id!: s};
    for (final s in staff.values) {
      _staffPercent[s.id!] = s.commissionPercent;
    }
    final lines = <CartLine>[];
    final missing = <String>[];
    for (final l in order.lines) {
      final p = await repo.get(l.productId);
      if (p == null || !p.isActive) {
        missing.add(l.name);
        continue;
      }
      final s = staff[l.staffId];
      lines.add(CartLine(
        product: p,
        qty: l.qty,
        unitPrice: l.unitPrice,
        discount: l.discount,
        note: l.note,
        staffId: s?.id,
        staffName: s?.name,
        commissionPercent: s?.commissionPercent ?? 0,
      ));
    }
    state = CartState(
      lines: lines,
      discount: order.discount,
      info: order.info,
      charges: state.charges,
      openOrderId: order.id,
    );
    return missing;
  }

  void clear() => state = CartState(charges: state.charges);
}

final cartProvider = NotifierProvider<CartNotifier, CartState>(CartNotifier.new);
