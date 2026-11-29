import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../state/app_state.dart';
import '../widgets.dart';
import 'calculator_screen.dart';
import 'compare_screen.dart';
import 'product_edit_screen.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  String _query = '';

  Future<void> _edit(Product? p) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ProductEditScreen(product: p)),
      );

  Future<void> _delete(Product p) async {
    final s = S.of(context);
    final app = context.read<AppState>();
    final ok = await confirm(
      context,
      title: s.t('delete'),
      message: s.t('confirm_delete_product', {'name': p.name}),
      confirmLabel: s.t('delete'),
    );
    if (!ok) return;
    try {
      await app.deleteProduct(p.id!);
    } on AppException catch (e) {
      if (mounted) showMessage(context, s.err(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final q = _query.trim().toLowerCase();
    final items = app.products
        .where((p) => q.isEmpty || p.name.toLowerCase().contains(q))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('products')),
        actions: [
          IconButton(
            tooltip: s.t('compare'),
            icon: const Icon(Icons.compare_arrows),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const CompareScreen())),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(null),
        icon: const Icon(Icons.add),
        label: Text(s.t('add_product')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: inputDeco(s.t('search'))
                  .copyWith(prefixIcon: const Icon(Icons.search)),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? EmptyState(
                    icon: Icons.bakery_dining_outlined,
                    text: s.t(app.products.isEmpty ? 'no_products' : 'no_results'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final p = items[idx];
                      String? unitCost;
                      try {
                        unitCost = fmtMoney(
                            app.costFor(p).costPerPiece, app.primaryCurrency);
                      } on AppException {
                        unitCost = null;
                      }
                      return AppCard(
                        onTap: () => _edit(p),
                        padding:
                            const EdgeInsetsDirectional.fromSTEB(16, 12, 4, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 16)),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${s.t('pcat_${p.category}')} · ${s.t('yield_pieces', {'n': fmtQty(p.expectedYield)})}',
                                    style: TextStyle(
                                        fontSize: 12, color: cs.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            if (unitCost != null)
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(unitCost,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  Text(s.t('per_piece'),
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: cs.onSurfaceVariant)),
                                ],
                              ),
                            PopupMenuButton<String>(
                              onSelected: (v) async {
                                if (v == 'calc') {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) => CalculatorScreen(
                                            productId: p.id)),
                                  );
                                } else if (v == 'edit') {
                                  _edit(p);
                                } else if (v == 'duplicate') {
                                  try {
                                    await app.duplicateProduct(
                                        p, s.t('copy_suffix'));
                                  } on AppException catch (e) {
                                    if (context.mounted) {
                                      showMessage(context, s.err(e), error: true);
                                    }
                                  }
                                } else if (v == 'delete') {
                                  _delete(p);
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                    value: 'calc',
                                    child: Text(s.t('cost_calculator'))),
                                PopupMenuItem(
                                    value: 'edit', child: Text(s.t('edit'))),
                                PopupMenuItem(
                                    value: 'duplicate',
                                    child: Text(s.t('duplicate_recipe'))),
                                PopupMenuItem(
                                    value: 'delete', child: Text(s.t('delete'))),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
