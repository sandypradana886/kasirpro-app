import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/business/business.dart';
import '../../app/providers.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/units.dart';
import '../../core/widgets/barcode_scanner.dart';
import '../../core/widgets/common.dart';
import '../../data/models/category.dart';
import '../../data/models/product.dart';

/// Tambah / ubah layanan atau produk. Layanan tidak melacak stok;
/// produk yang dijual (shampo, vitamin) mengaktifkan "Lacak stok". Stok hanya
/// diisi saat membuat produk; perubahan berikutnya lewat "Sesuaikan stok".
class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.productId});
  final int? productId;

  bool get isEdit => productId != null;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _sku = TextEditingController();
  final _barcode = TextEditingController();
  final _cost = TextEditingController();
  final _sell = TextEditingController();
  final _stock = TextEditingController();
  final _minStock = TextEditingController();

  Product? _original;
  int? _categoryId;
  String _unit = biz.defaultUnit;
  bool _trackStock = biz.defaultTrackStock;
  String? _imagePath;
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(productRepositoryProvider);
    if (widget.isEdit) {
      final prod = await repo.get(widget.productId!);
      if (prod != null) {
        _original = prod;
        _name.text = prod.name;
        _sku.text = prod.sku;
        _barcode.text = prod.barcode ?? '';
        _cost.text = thousands(prod.costPrice);
        _sell.text = thousands(prod.sellPrice);
        _stock.text = qtyText(prod.stock);
        _minStock.text = prod.minStock == null ? '' : qtyText(prod.minStock!);
        _categoryId = prod.categoryId;
        _unit = prod.unit;
        _imagePath = prod.imagePath;
        _trackStock = prod.trackStock;
      }
    } else {
      _sku.text = await repo.suggestSku();
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in [_name, _sku, _barcode, _cost, _sell, _stock, _minStock]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(source: source, maxWidth: 800, imageQuality: 80);
      if (picked == null) return;
      final dir = await getApplicationDocumentsDirectory();
      final folder = Directory(p.join(dir.path, 'product_images'));
      await folder.create(recursive: true);
      final target = p.join(folder.path, 'img_${DateTime.now().millisecondsSinceEpoch}${p.extension(picked.path)}');
      await File(picked.path).copy(target);
      setState(() {
        _imagePath = target;
        _dirty = true;
      });
    } catch (_) {
      if (mounted) showSnack(context, 'Foto tidak bisa diambil. Periksa izin kamera/galeri.', error: true);
    }
  }

  Future<void> _addCategory() async {
    final name = await promptText(context,
        title: 'Kategori baru',
        hint: 'mis. ${switch (biz.type) {
          BusinessType.kafe => 'Kopi, Makanan',
          BusinessType.salon => 'Rambut, Perawatan',
          BusinessType.bengkel => 'Oli, Rem',
          BusinessType.cell => 'Pulsa, Aksesoris',
          _ => 'Sembako, Minuman'
        }}');
    if (name == null) return;
    try {
      final id = await ref.read(productRepositoryProvider).createCategory(name);
      ref.read(dataVersionProvider.notifier).bump();
      setState(() {
        _categoryId = id;
        _dirty = true;
      });
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final cost = parseMoney(_cost.text);
    final sell = parseMoney(_sell.text);
    if (sell < cost) {
      final ok = await confirmAction(
        context,
        title: 'Harga jual di bawah modal',
        message: 'Setiap penjualan ${_name.text.trim()} akan rugi ${rupiah(cost - sell)}. Tetap simpan?',
        confirmLabel: 'Tetap simpan',
        icon: Icons.warning_amber_rounded,
      );
      if (!ok) return;
    }
    setState(() => _saving = true);
    final now = DateTime.now();
    final product = Product(
      id: _original?.id,
      name: _name.text.trim(),
      sku: _sku.text.trim().toUpperCase(),
      barcode: _barcode.text.trim(),
      categoryId: _categoryId,
      costPrice: cost,
      sellPrice: sell,
      stock: widget.isEdit ? _original!.stock : (_trackStock ? (parseQty(_stock.text) ?? 0) : 0),
      trackStock: _trackStock,
      unit: _unit,
      minStock: _minStock.text.trim().isEmpty ? null : parseQty(_minStock.text),
      imagePath: _imagePath,
      createdAt: _original?.createdAt ?? now,
      updatedAt: now,
    );
    try {
      final repo = ref.read(productRepositoryProvider);
      if (widget.isEdit) {
        await repo.update(product);
      } else {
        await repo.create(product);
      }
      ref.read(dataVersionProvider.notifier).bump();
      if (!mounted) return;
      showSnack(context, widget.isEdit ? 'Perubahan disimpan' : '${product.name} ditambahkan');
      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSnack(context, friendlyError(e), error: true);
    }
  }

  String? _required(String? v, String label) => (v == null || v.trim().isEmpty) ? '$label wajib diisi' : null;

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider).valueOrNull ?? const <ProductCategory>[];
    final palette = context.palette;
    final cost = parseMoney(_cost.text);
    final sell = parseMoney(_sell.text);
    final margin = sell - cost;
    final decimal = Units.allowsDecimal(_unit);

    return PopScope(
      canPop: !_dirty || _saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await confirmAction(
          context,
          title: 'Buang perubahan?',
          message: 'Data yang sudah diisi belum disimpan.',
          confirmLabel: 'Buang',
          destructive: true,
        );
        if (leave && context.mounted) {
          setState(() => _dirty = false);
          context.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(widget.isEdit ? 'Ubah ${biz.itemNoun}' : '${biz.itemNoun.capitalized} baru')),
        body: _loading
            ? const LoadingState()
            : Form(
                key: _form,
                onChanged: () {
                  if (!_dirty) setState(() => _dirty = true);
                },
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, 120),
                  children: [
                    // Foto
                    Center(
                      child: GestureDetector(
                        onTap: () => _showImageOptions(),
                        child: Stack(
                          children: [
                            ProductAvatar(
                              name: _name.text.isEmpty ? '?' : _name.text,
                              color: categories.where((c) => c.id == _categoryId).firstOrNull?.color,
                              imagePath: _imagePath,
                              size: 96,
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: CircleAvatar(
                                radius: 16,
                                backgroundColor: context.colors.primary,
                                child: Icon(Icons.photo_camera_rounded, size: 16, color: context.colors.onPrimary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Center(
                      child: TextButton(
                          onPressed: _showImageOptions,
                          child: Text(_imagePath == null ? 'Tambah foto (opsional)' : 'Ganti foto')),
                    ),
                    const SizedBox(height: Space.s),
                    _Section(title: 'Informasi', children: [
                      TextFormField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                            labelText: 'Nama *',
                            hintText: switch (biz.type) {
                              BusinessType.kafe => 'mis. Es Kopi Susu Gula Aren',
                              BusinessType.salon => 'mis. Creambath Ginseng',
                              BusinessType.bengkel => 'mis. Kampas Rem Depan',
                              BusinessType.cell => 'mis. Pulsa 25.000',
                              _ => 'mis. Minyak Goreng 1 L',
                            }),
                        validator: (v) => _required(v, 'Nama'),
                        onChanged: (_) => setState(() {}),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _sku,
                              textCapitalization: TextCapitalization.characters,
                              decoration: const InputDecoration(labelText: 'Kode / SKU *'),
                              validator: (v) => _required(v, 'Kode'),
                            ),
                          ),
                          if (biz.barcode) const SizedBox(width: Space.m),
                          if (biz.barcode)
                            Expanded(
                              child: TextFormField(
                                controller: _barcode,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: 'Barcode',
                                  hintText: 'opsional',
                                  suffixIcon: IconButton(
                                    tooltip: 'Pindai barcode',
                                    icon: const Icon(Icons.qr_code_scanner_rounded),
                                    onPressed: () async {
                                      final code = await scanBarcode(context);
                                      if (code == null || !mounted) return;
                                      setState(() {
                                        _barcode.text = code;
                                        _dirty = true;
                                      });
                                    },
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      DropdownButtonFormField<int?>(
                        initialValue: categories.any((c) => c.id == _categoryId) ? _categoryId : null,
                        decoration: const InputDecoration(labelText: 'Kategori'),
                        items: [
                          const DropdownMenuItem<int?>(value: null, child: Text('Tanpa kategori')),
                          for (final c in categories)
                            DropdownMenuItem<int?>(
                              value: c.id,
                              child: Row(children: [
                                CircleAvatar(radius: 5, backgroundColor: Color(c.color)),
                                const SizedBox(width: Space.s),
                                Text(c.name),
                              ]),
                            ),
                        ],
                        onChanged: (v) => setState(() {
                          _categoryId = v;
                          _dirty = true;
                        }),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _addCategory,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Buat kategori baru'),
                        ),
                      ),
                    ]),
                    _Section(title: 'Satuan', children: [
                      ChoiceChips<String>(
                        options: Units.all,
                        selected: _unit,
                        labelOf: (u) => u,
                        onSelected: (u) => setState(() {
                          _unit = u;
                          _dirty = true;
                        }),
                      ),
                      if (decimal)
                        Text('Satuan $_unit boleh desimal, mis. 0,25 atau 1,5.',
                            style: TextStyle(color: palette.muted, fontSize: 13)),
                    ]),
                    _Section(title: 'Harga per $_unit', children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _cost,
                              keyboardType: TextInputType.number,
                              inputFormatters: const [ThousandsInputFormatter()],
                              decoration: const InputDecoration(labelText: 'Harga modal *', prefixText: 'Rp '),
                              validator: (v) => _required(v, 'Harga modal'),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          const SizedBox(width: Space.m),
                          Expanded(
                            child: TextFormField(
                              controller: _sell,
                              keyboardType: TextInputType.number,
                              inputFormatters: const [ThousandsInputFormatter()],
                              decoration: const InputDecoration(labelText: 'Harga jual *', prefixText: 'Rp '),
                              validator: (v) {
                                if (_required(v, 'Harga jual') != null) return 'Harga jual wajib diisi';
                                if (parseMoney(v!) <= 0) return 'Harus lebih dari Rp0';
                                return null;
                              },
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ],
                      ),
                      if (sell > 0)
                        Row(children: [
                          Icon(margin >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                              size: 18, color: margin >= 0 ? palette.success : palette.danger),
                          const SizedBox(width: 6),
                          Text(
                            margin >= 0
                                ? 'Untung ${rupiah(margin)} per $_unit${sell > 0 ? ' (${(margin * 100 / sell).toStringAsFixed(0)}%)' : ''}'
                                : 'Rugi ${rupiah(-margin)} per $_unit',
                            style: TextStyle(
                                color: margin >= 0 ? palette.success : palette.danger, fontWeight: FontWeight.w600),
                          ),
                        ]),
                    ]),
                    _Section(title: 'Stok', children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Lacak stok'),
                        subtitle: Text(_trackStock
                            ? 'Barang berstok — berkurang setiap terjual & muncul di peringatan stok.'
                            : 'Tanpa stok — untuk jasa, menu racikan, atau pulsa (saldo deposit).'),
                        value: _trackStock,
                        onChanged: (v) => setState(() {
                          _trackStock = v;
                          _dirty = true;
                        }),
                      ),
                      if (_trackStock)
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _stock,
                                enabled: !widget.isEdit,
                                keyboardType: TextInputType.numberWithOptions(decimal: decimal),
                                inputFormatters: [QtyInputFormatter(allowDecimal: decimal)],
                                decoration: InputDecoration(
                                  labelText: widget.isEdit ? 'Stok saat ini' : 'Stok awal',
                                  suffixText: _unit,
                                  hintText: '0',
                                ),
                                validator: (v) {
                                  if (widget.isEdit || v == null || v.isEmpty) return null;
                                  final q = parseQty(v);
                                  if (q == null || q < 0) return 'Tidak valid';
                                  if (!decimal && q != q.roundToDouble()) return 'Harus bilangan bulat';
                                  return null;
                                },
                              ),
                            ),
                            const SizedBox(width: Space.m),
                            Expanded(
                              child: TextFormField(
                                controller: _minStock,
                                keyboardType: TextInputType.numberWithOptions(decimal: decimal),
                                inputFormatters: [QtyInputFormatter(allowDecimal: decimal)],
                                decoration: InputDecoration(
                                  labelText: 'Stok minimum',
                                  suffixText: _unit,
                                  hintText: qtyText(ref.read(settingsProvider).defaultMinStock),
                                ),
                              ),
                            ),
                          ],
                        ),
                      if (_trackStock)
                        Text(
                          widget.isEdit
                              ? 'Ubah stok lewat tombol "Sesuaikan" di halaman detail agar riwayatnya tercatat.'
                              : 'Kosongkan stok minimum untuk memakai pengaturan ${biz.storeNoun}.',
                          style: TextStyle(color: palette.muted, fontSize: 13),
                        ),
                    ]),
                  ],
                ),
              ),
        bottomNavigationBar: _loading
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.m),
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'Menyimpan…' : (widget.isEdit ? 'Simpan perubahan' : 'Simpan')),
                  ),
                ),
              ),
      ),
    );
  }

  void _showImageOptions() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ambil dari kamera'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih dari galeri'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.gallery);
              },
            ),
            if (_imagePath != null)
              ListTile(
                leading: Icon(Icons.delete_outline_rounded, color: context.palette.danger),
                title: Text('Hapus foto', style: TextStyle(color: context.palette.danger)),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _imagePath = null;
                    _dirty = true;
                  });
                },
              ),
            const SizedBox(height: Space.s),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Space.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: context.text.titleSmall?.copyWith(color: context.palette.muted)),
          const SizedBox(height: Space.s),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: Space.m),
            children[i],
          ],
        ],
      ),
    );
  }
}
