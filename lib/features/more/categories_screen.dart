import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/business/business.dart';
import '../../app/providers.dart';
import '../../core/theme/app_palette.dart';
import '../../core/utils/business_exception.dart';
import '../../core/widgets/common.dart';
import '../../data/models/category.dart';

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final name = await promptText(context, title: 'Kategori baru', hint: 'mis. Rokok, Gas & Galon');
    if (name == null) return;
    try {
      await ref.read(productRepositoryProvider).createCategory(name);
      ref.read(dataVersionProvider.notifier).bump();
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _rename(BuildContext context, WidgetRef ref, ProductCategory c) async {
    final name = await promptText(context, title: 'Ubah nama kategori', initial: c.name);
    if (name == null) return;
    try {
      await ref.read(productRepositoryProvider).renameCategory(c.id!, name);
      ref.read(dataVersionProvider.notifier).bump();
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, ProductCategory c) async {
    final ok = await confirmAction(
      context,
      title: 'Hapus kategori ${c.name}?',
      message: c.productCount == 0
          ? 'Kategori ini tidak dipakai ${biz.itemNoun} mana pun.'
          : '${c.productCount} ${biz.itemNoun} di kategori ini akan menjadi "Tanpa kategori". Item-nya tidak ikut terhapus.',
      confirmLabel: 'Hapus',
      destructive: true,
    );
    if (!ok) return;
    await ref.read(productRepositoryProvider).deleteCategory(c.id!);
    ref.read(dataVersionProvider.notifier).bump();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesProvider);
    return Scaffold(
      appBar: AppBar(title: Text('Kategori ${biz.itemNoun}')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Kategori'),
      ),
      body: categories.when(
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(error: e),
        data: (list) => list.isEmpty
            ? EmptyState(
                icon: Icons.category_outlined,
                title: 'Belum ada kategori',
                message: 'Kategori membantu kasir menemukan ${biz.itemNoun} lebih cepat.',
                actionLabel: 'Buat kategori',
                onAction: () => _create(context, ref),
              )
            : ListView.separated(
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: list.length,
                separatorBuilder: (_, __) => const Divider(indent: 72),
                itemBuilder: (_, i) {
                  final c = list[i];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Color(c.color).withValues(alpha: 0.15),
                      child: Icon(Icons.label_rounded, color: Color(c.color)),
                    ),
                    title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${c.productCount} ${biz.itemNoun}'),
                    onTap: () => _rename(context, ref, c),
                    trailing: IconButton(
                      tooltip: 'Hapus',
                      icon: Icon(Icons.delete_outline_rounded, color: context.palette.danger),
                      onPressed: () => _delete(context, ref, c),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
