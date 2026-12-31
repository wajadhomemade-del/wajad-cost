import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/calc.dart';
import '../../core/errors.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../state/app_state.dart';
import '../widgets.dart';

class CompareScreen extends StatefulWidget {
  const CompareScreen({super.key});

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  String? _category;
  String _tier = 'retail';

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final cur = app.primaryCurrency;

    final categories = productCategories
        .where((c) => app.products.any((p) => p.category == c))
        .toList();
    final items = app.products
        .where((p) => _category == null || p.category == _category)
        .toList();

    return Scaffold(
      appBar: AppBar(title: Text(s.t('compare_products'))),
      body: app.products.isEmpty
          ? EmptyState(icon: Icons.compare_arrows, text: s.t('no_products'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                SegmentedButton<String>(
                  segments: [
                    for (final k in priceTierKeys)
                      ButtonSegment(value: k, label: Text(s.t('tier_$k'))),
                  ],
                  selected: {_tier},
                  onSelectionChanged: (v) => setState(() => _tier = v.first),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    ChoiceChip(
                      label: Text(s.t('all_categories')),
                      selected: _category == null,
                      onSelected: (_) => setState(() => _category = null),
                    ),
                    for (final c in categories)
                      ChoiceChip(
                        label: Text(s.t('pcat_$c')),
                        selected: _category == c,
                        onSelected: (_) => setState(() => _category = c),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                for (final p in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _CompareCard(product: p, tierKey: _tier, currency: cur),
                  ),
                Text(s.t('compare_hint'),
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ],
            ),
    );
  }
}

class _CompareCard extends StatelessWidget {
  const _CompareCard({
    required this.product,
    required this.tierKey,
    required this.currency,
  });

  final Product product;
  final String tierKey;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;

    CostResult? res;
    TierResult? tr;
    AppException? err;
    try {
      res = app.costFor(product);
      tr = PricingEngine.price(
        tier: product.tier(tierKey),
        unitCost: res.costPerPiece,
        priceBaseCost: res.pricingCostPerPiece,
        finalYield: res.finalYield,
      );
    } on AppException catch (e) {
      err = e;
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(product.name,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          Text(s.t('pcat_${product.category}'),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          if (err != null)
            Text(s.err(err), style: TextStyle(color: cs.error))
          else if (res != null && tr != null) ...[
            Row(
              children: [
                Expanded(
                    child: _Stat(
                        s.t('cost_per_unit'), fmtMoney(res.costPerPiece, currency))),
                Expanded(
                    child: _Stat(
                        s.t('selling_price'), fmtMoney(tr.sellingPrice, currency))),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                    child: _Stat(s.t('profit_per_unit'),
                        fmtMoney(tr.grossProfit, currency))),
                Expanded(child: _Stat(s.t('margin'), fmtPercent(tr.marginPercent))),
              ],
            ),
            const SizedBox(height: 10),
            _Stat(s.t('production_yield'),
                s.t('yield_pieces', {'n': fmtQty(res.finalYield)})),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      ],
    );
  }
}
