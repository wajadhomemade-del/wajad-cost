import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../state/app_state.dart';
import '../widgets.dart';
import 'ingredient_edit_screen.dart';

class IngredientsScreen extends StatefulWidget {
  const IngredientsScreen({super.key});

  @override
  State<IngredientsScreen> createState() => _IngredientsScreenState();
}

class _IngredientsScreenState extends State<IngredientsScreen> {
  String _query = '';

  Future<void> _edit(Ingredient? i) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => IngredientEditScreen(ingredient: i)),
    );
  }

  Future<void> _delete(Ingredient i) async {
    final s = S.of(context);
    final app = context.read<AppState>();
    final ok = await confirm(
      context,
      title: s.t('delete'),
      message: s.t('confirm_delete_ingredient', {'name': i.name}),
      confirmLabel: s.t('delete'),
    );
    if (!ok || !mounted) return;
    try {
      await app.deleteIngredient(i.id!);
    } on AppException catch (e) {
      if (mounted) showMessage(context, s.err(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = context.watch<AppState>();
    final q = _query.trim().toLowerCase();
    final items = app.ingredients.where((i) {
      if (q.isEmpty) return true;
      return i.name.toLowerCase().contains(q) ||
          s.t('cat_${i.category}').toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(title: Text(s.t('ingredients'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(null),
        icon: const Icon(Icons.add),
        label: Text(s.t('add_ingredient')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: inputDeco(s.t('search')).copyWith(
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? EmptyState(
                    icon: Icons.egg_alt_outlined,
                    text: s.t(app.ingredients.isEmpty
                        ? 'no_ingredients'
                        : 'no_results'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final i = items[idx];
                      final du = i.purchaseUnit.displayUnit;
                      return AppCard(
                        onTap: () => _edit(i),
                        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 4, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(i.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 16)),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${s.t('cat_${i.category}')} · ${fmtQty(i.purchaseQty)} ${s.t(i.purchaseUnit.labelKey)} · ${fmtMoney(i.purchasePrice, i.currency)}',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${fmtMoney(i.pricePer(du), i.currency)} / ${s.t(du.labelKey)}',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (v) async {
                                if (v == 'edit') {
                                  _edit(i);
                                } else if (v == 'duplicate') {
                                  try {
                                    await app.duplicateIngredient(
                                        i, s.t('copy_suffix'));
                                  } on AppException catch (e) {
                                    if (context.mounted) {
                                      showMessage(context, s.err(e), error: true);
                                    }
                                  }
                                } else if (v == 'delete') {
                                  _delete(i);
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                    value: 'edit', child: Text(s.t('edit'))),
                                PopupMenuItem(
                                    value: 'duplicate',
                                    child: Text(s.t('duplicate'))),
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
