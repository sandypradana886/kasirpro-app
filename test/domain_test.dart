import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasirpro/core/business/business.dart';
import 'package:kasirpro/core/utils/date_range.dart';
import 'package:kasirpro/core/utils/formatters.dart';
import 'package:kasirpro/data/models/order.dart';
import 'package:kasirpro/data/models/product.dart';
import 'package:kasirpro/data/models/sale.dart';
import 'package:kasirpro/data/models/store_settings.dart';
import 'package:kasirpro/domain/cart.dart';
import 'package:kasirpro/domain/discount.dart';
import 'package:kasirpro/domain/payment_calc.dart';
import 'package:kasirpro/domain/receipt.dart';

Product _p({int id = 1, int cost = 2800, int sell = 3500, double stock = 10, String unit = 'pcs'}) => Product(
      id: id,
      name: 'Produk $id',
      sku: 'PRD-$id',
      costPrice: cost,
      sellPrice: sell,
      stock: stock,
      unit: unit,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('Format Rupiah', () {
    test('tanpa desimal dan pemisah titik', () {
      expect(rupiah(12500), 'Rp12.500');
      expect(rupiah(0), 'Rp0');
      expect(rupiah(1250000), 'Rp1.250.000');
    });
    test('parse input uang', () {
      expect(parseMoney('Rp 12.500'), 12500);
      expect(parseMoney(''), 0);
    });
    test('parse qty dengan koma', () {
      expect(parseQty('0,25'), 0.25);
      expect(parseQty('1.5'), 1.5);
      expect(parseQty('abc'), isNull);
    });
  });

  group('Diskon', () {
    test('nominal dibatasi sebesar dasar', () {
      expect(const Discount.nominal(5000).amountFor(3000), 3000);
    });
    test('persen dibulatkan ke rupiah terdekat', () {
      expect(const Discount.percent(10).amountFor(12345), 1235); // 1234,5 → 1235
      expect(const Discount.percent(150).amountFor(1000), 1000);
    });
    test('tanpa diskon', () {
      expect(const Discount.none().amountFor(1000), 0);
    });
  });

  group('Keranjang', () {
    test('subtotal, diskon item, diskon transaksi, total, laba', () {
      final cart = CartState(
        lines: [
          CartLine(product: _p(id: 1), qty: 3, unitPrice: 3500), // 10.500, modal 8.400
          CartLine(
            product: _p(id: 2, cost: 26000, sell: 29000, unit: 'kg'),
            qty: 0.5,
            unitPrice: 29000,
            discount: const Discount.nominal(500),
          ), // 14.500 − 500 = 14.000, modal 13.000
        ],
        discount: const Discount.percent(10),
      );
      expect(cart.grossTotal, 25000);
      expect(cart.lineDiscountTotal, 500);
      expect(cart.itemsSubtotal, 24500);
      expect(cart.transactionDiscount, 2450);
      expect(cart.total, 22050);
      expect(cart.costTotal, 21400);
      expect(cart.estimatedGrossProfit, 650);
    });

    test('harga manual tercatat sebagai override', () {
      final line = CartLine(product: _p(), qty: 1, unitPrice: 3000);
      expect(line.priceOverridden, isTrue);
      expect(line.belowCost, isFalse);
      expect(CartLine(product: _p(), qty: 1, unitPrice: 2000).belowCost, isTrue);
    });
  });

  group('Pembayaran', () {
    test('tunai: kembalian & kekurangan', () {
      expect(PaymentCalc.change(PaymentMethod.cash, 12500, 20000), 7500);
      expect(PaymentCalc.shortage(PaymentMethod.cash, 12500, 10000), 2500);
      expect(PaymentCalc.isSufficient(PaymentMethod.cash, 12500, 12500), isTrue);
    });
    test('QRIS/transfer dicatat sebesar total tanpa kembalian', () {
      expect(PaymentCalc.effectivePaid(PaymentMethod.qris, 12500, 0), 12500);
      expect(PaymentCalc.change(PaymentMethod.transfer, 12500, 99999), 0);
    });
    test('saran uang cepat', () {
      expect(PaymentCalc.quickCashOptions(12500), [12500, 15000, 20000, 50000, 100000]);
      expect(PaymentCalc.quickCashOptions(50000).first, 50000);
    });
  });

  group('Periode laporan', () {
    test('7 hari terakhir mencakup hari ini', () {
      final r = ReportPeriod.last7.rangeFor(DateTime(2026, 10, 15, 14))!;
      expect(r.start, DateTime(2026, 10, 9));
      expect(r.end, DateTime(2026, 10, 16));
      expect(r.dayCount, 7);
    });
    test('bulan ini dimulai tanggal 1', () {
      final r = ReportPeriod.thisMonth.rangeFor(DateTime(2026, 10, 15))!;
      expect(r.start, DateTime(2026, 10, 1));
    });
  });

  test('Struk memuat nomor, total, dan kembalian', () {
    final sale = Sale(
      id: 1,
      number: 'TRX-261015-0001',
      createdAt: DateTime(2026, 10, 15, 9, 30),
      itemsSubtotal: 10500,
      discountAmount: 0,
      total: 10500,
      costTotal: 8400,
      paymentMethod: PaymentMethod.cash,
      paidAmount: 20000,
      changeAmount: 9500,
      status: SaleStatus.completed,
      itemQty: 3,
      items: const [
        SaleItem(
          id: 1,
          saleId: 1,
          productId: 1,
          productName: 'Mi Instan Goreng',
          unit: 'bungkus',
          qty: 3,
          unitPrice: 3500,
          originalPrice: 3500,
          costPrice: 2800,
          discountAmount: 0,
          lineTotal: 10500,
        ),
      ],
    );
    final text = ReceiptBuilder.build(sale, const StoreSettings(storeName: 'Kafe Senja'));
    expect(text, contains('KAFE SENJA'));
    expect(text, contains('TRX-261015-0001'));
    expect(text, contains('Rp10.500'));
    expect(text, contains('9.500'));
  });

  group('Cell', () {
    setUp(() => Biz.current = Businesses.cell);

    test('pajak dihitung dari subtotal setelah diskon', () {
      final cart = CartState(
        lines: [CartLine(product: _p(sell: 50000), qty: 2, unitPrice: 50000)],
        discount: const Discount.nominal(10000),
        charges: const Charges(taxPercent: 10),
      );
      expect(cart.netBeforeCharges, 90000);
      expect(cart.taxAmount, 9000);
      expect(cart.total, 99000);
    });

    test('komisi dari nilai item setelah diskon item', () {
      final line = CartLine(
        product: _p(sell: 100000),
        qty: 1,
        unitPrice: 100000,
        discount: const Discount.percent(10),
        staffId: 1,
        staffName: 'Dewi',
        commissionPercent: 35,
      );
      expect(line.net, 90000);
      expect(line.commissionAmount, 31500);
      expect(line.copyWith(clearStaff: true).commissionAmount, 0);
    });

    test('layanan tidak pernah habis stok', () {
      final svc = Product(
        id: 9,
        name: 'Jasa Ganti LCD',
        sku: 'LYN-9',
        costPrice: 15000,
        sellPrice: 75000,
        trackStock: false,
        unit: 'jasa',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      expect(svc.isOutOfStock, isFalse);
      expect(svc.isLowStock(5), isFalse);
    });

    test('info perangkat & pelanggan', () {
      const info = OrderInfo(
        deviceName: ' Oppo A57 ',
        deviceImei: '3567',
        customerName: 'Rina',
        staffId: 1,
        staffName: 'Arif',
      );
      expect(info.describe(), 'Oppo A57 · Rina · Teknisi: Arif');
      expect(info.title, 'Oppo A57 · Rina');
      expect(const OrderInfo().describe(), 'Pelanggan umum');
      expect(const OrderInfo().hasIdentity, isFalse);
      expect(const OrderInfo(customerName: 'Sari').hasDevice, isFalse);
    });

    test('tanda terima servis memuat perangkat, kelengkapan, keluhan, teknisi', () {
      final cart = CartState(
        lines: [
          CartLine(
            product: _p(sell: 75000),
            qty: 1,
            unitPrice: 75000,
            staffId: 1,
            staffName: 'Arif',
            commissionPercent: 30,
          ),
          CartLine(product: _p(id: 2, sell: 250000), qty: 1, unitPrice: 250000),
        ],
        info: const OrderInfo(deviceName: 'Oppo A57', accessories: 'HP + charger', complaint: 'LCD pecah'),
      );
      final text =
          ReceiptBuilder.workOrder(cart, const StoreSettings(storeName: 'Cell Jaya'), at: DateTime(2026, 10, 16, 9));
      expect(text, contains('TANDA TERIMA SERVIS'));
      expect(text, contains('Oppo A57'));
      expect(text, contains('Kelengkapan: HP + charger'));
      expect(text, contains('Keluhan: LCD pecah'));
      expect(text, contains('oleh Arif'));
      expect(text, contains('Rp325.000'));
      expect(cart.commissionTotal, 22500);
    });
  });

  group('Jenis usaha', () {
    tearDown(() => Biz.current = Businesses.warung);

    test('kafe: info meja & tiket dapur tanpa harga', () {
      Biz.current = Businesses.kafe;
      final cart = CartState(
        lines: [CartLine(product: _p(sell: 25000), qty: 2, unitPrice: 25000, note: 'Less sugar')],
        info: const OrderInfo(tableLabel: '3', customerName: 'Budi'),
      );
      expect(cart.info.describe(), 'Makan di sini · Meja 3 · Budi');
      final text = ReceiptBuilder.ticket(cart, const StoreSettings())!;
      expect(text, contains('PESANAN DAPUR'));
      expect(text, contains('* Less sugar'));
      expect(text, isNot(contains('25.000')));
    });

    test('bengkel: SPK memuat plat & KM', () {
      Biz.current = Businesses.bengkel;
      final cart = CartState(
        lines: [CartLine(product: _p(sell: 50000), qty: 1, unitPrice: 50000, staffId: 1, staffName: 'Joko')],
        info: const OrderInfo(
            plateNumber: 'b 4521 klm', vehicleName: 'Yamaha NMAX', odometer: 23450, complaint: 'Rem bunyi'),
      );
      expect(cart.info.title, 'B 4521 KLM');
      final text = ReceiptBuilder.ticket(cart, const StoreSettings(storeName: 'Bengkel Maju'))!;
      expect(text, contains('SURAT PERINTAH KERJA'));
      expect(text, contains('KM 23.450'));
      expect(text, contains('Keluhan: Rem bunyi'));
    });

    test('warung: tanpa tiket, tanpa label jenis pesanan', () {
      Biz.current = Businesses.warung;
      final cart = CartState(lines: [CartLine(product: _p(), qty: 1, unitPrice: 3500)]);
      expect(ReceiptBuilder.ticket(cart, const StoreSettings()), isNull);
      expect(const OrderInfo().describe(), 'Pelanggan umum');
    });

    test('setiap usaha punya identitas & satuan', () {
      for (final b in Businesses.all) {
        expect(b.units, contains(b.defaultUnit), reason: b.title);
        expect(b.defaultStoreName, isNotEmpty);
      }
      expect(Businesses.all.map((b) => b.type).toSet().length, BusinessType.values.length);
    });
  });
}
