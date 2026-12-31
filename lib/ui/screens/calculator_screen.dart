import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/calc.dart';
import '../../core/currency.dart';
import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../state/app_state.dart';
import '../widgets.dart';

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key, this.productId});

  final int? productId;

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  int? _productId;
  YieldMode _mode = YieldMode.actualYield;
  final _yieldCtl = TextEditingController();
  final _wasteCtl = TextEditingController(text: '0');
  String? _viewCurrency;
  Map<String, PriceTier> _tiers = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = context.read<AppState>().productById(widget.productId);
    if (p != null) _loadProduct(p);
  }

  @override
  void dispose() {
    _yieldCtl.dispose();
    _wasteCtl.dispose();
    super.dispose();
  }

  void _loadProduct(Product p) {
    _productId = p.id;
    _mode = YieldMode.actualYield;
    _yieldCtl.text = plainNum(p.expectedYield);
    _wasteCtl.text = '0';
    _tiers = {for (final k in priceTierKeys) k: p.tier(k)};
  }

  YieldInput get _yieldInput => _mode == YieldMode.actualYield
      ? YieldInput(YieldMode.actualYield, parseNum(_yieldCtl.text) ?? double.nan)
      : YieldInput(YieldMode.wastePercent, parseNum(_wasteCtl.text) ?? double.nan);

  Future<void> _save(
    Product product,
    CostResult res,
    Map<String, TierResult> tierResults,
  ) async {
    final s = S.of(context);
    final app = context.read<AppState>();
    setState(() => _saving = true);
    try {
      final snapshot = <String, dynamic>{
        'primary_currency': res.currency,
        'yield_mode': _mode.name,
        'yield_input': _yieldInput.value,
        'expected_yield': res.expectedYield,
        'final_yield': res.finalYield,
        'waste_percent': res.impliedWastePercent,
        'breakdown': {
          'ingredient_cost': res.ingredientCost,
          'packaging_cost': res.packagingCost,
          'gas_electricity': res.gasElectricity,
          'labor': res.labor,
          'other_expenses': res.otherExpenses,
          'total_batch_cost': res.totalBatchCost,
          'cost_per_piece': res.costPerPiece,
          'cost_per_package': res.costPerPackage,
          'cost_per_kg': res.costPerKg,
        },
        'tiers': {
          for (final e in tierResults.entries)
            e.key: {
              'method': _tiers[e.key]!.method.name,
              'percent': _tiers[e.key]!.percent,
              'fixed_profit': _tiers[e.key]!.fixedProfit,
              'discount_percent': _tiers[e.key]!.discountPercent,
              'min_order_qty': _tiers[e.key]!.minOrderQty,
              'manual_price': _tiers[e.key]!.manualPrice,
              'selling_price': e.value.sellingPrice,
              'gross_profit': e.value.grossProfit,
              'margin_percent': e.value.marginPercent,
              'markup_percent': e.value.markupPercent,
              'batch_revenue': e.value.batchRevenue,
              'batch_profit': e.value.batchProfit,
            },
        },
        // The exchange rates used, stored so history never changes when
        // today's rates are edited.
        'rates': app.ratesSnapshot(),
      };
      await app.saveTiers(product.id!, _tiers);
      await app.saveBatch(BatchRecord(
        productId: product.id,
        productName: product.name,
        createdAt: DateTime.now(),
        currency: res.currency,
        finalYield: res.finalYield,
        totalCost: res.totalBatchCost,
        unitCost: res.costPerPiece,
        snapshot: snapshot,
      ));
      if (mounted) showMessage(context, s.t('calculation_saved'));
    } on AppException catch (e) {
      if (mounted) showMessage(context, s.err(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final cur = app.primaryCurrency;
    final product = app.productById(_productId);

    Widget body;
    if (app.products.isEmpty) {
      body = EmptyState(
          icon: Icons.calculate_outlined, text: s.t('no_products'));
    } else {
      CostResult? res;
      AppException? resErr;
      if (product != null) {
        try {
          res = app.costFor(product, yieldInput: _yieldInput);
        } on AppException catch (e) {
          resErr = e;
        }
      }

      final tierResults = <String, TierResult>{};
      final tierErrors = <String, AppException>{};
      if (res != null) {
        for (final k in priceTierKeys) {
          try {
            tierResults[k] = PricingEngine.price(
              tier: _tiers[k] ?? product!.tier(k),
              unitCost: res.costPerPiece,
              priceBaseCost: res.pricingCostPerPiece,
              finalYield: res.finalYield,
            );
          } on AppException catch (e) {
            tierErrors[k] = e;
          }
        }
      }

      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          DropdownButtonFormField<int>(
            value: product?.id,
            isExpanded: true,
            decoration: inputDeco(s.t('product')),
            items: [
              for (final p in app.products)
                DropdownMenuItem(
                    value: p.id,
                    child: Text(p.name, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (id) {
              final p = app.productById(id);
              if (p != null) setState(() => _loadProduct(p));
            },
          ),
          if (product == null)
            Padding(
              padding: const EdgeInsets.only(top: 48),
              child: EmptyState(
                  icon: Icons.touch_app_outlined, text: s.t('choose_product')),
            )
          else ...[
            SectionTitle(s.t('production_yield')),
            SegmentedButton<YieldMode>(
              segments: [
                ButtonSegment(
                    value: YieldMode.actualYield,
                    label: Text(s.t('actual_yield'))),
                ButtonSegment(
                    value: YieldMode.wastePercent,
                    label: Text(s.t('waste_percent'))),
              ],
              selected: {_mode},
              onSelectionChanged: (v) => setState(() => _mode = v.first),
            ),
            const SizedBox(height: 12),
            if (_mode == YieldMode.actualYield)
              NumField(
                controller: _yieldCtl,
                label: s.t('final_yield'),
                suffix: s.t('pieces'),
                validator: vPositive,
                onChanged: (_) => setState(() {}),
              )
            else
              NumField(
                controller: _wasteCtl,
                label: s.t('waste_percent'),
                suffix: '%',
                validator: vPercentBelow100,
                onChanged: (_) => setState(() {}),
              ),
            const SizedBox(height: 6),
            Text(
              s.t(_mode == YieldMode.actualYield
                  ? 'yield_hint_actual'
                  : 'yield_hint_waste',
                  {'n': fmtQty(product.expectedYield)}),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            if (resErr != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(s.err(resErr),
                    style: TextStyle(color: cs.error, fontWeight: FontWeight.w600)),
              ),
            if (res != null) ...[
              SectionTitle(s.t('cost_result')),
              _ResultCard(res: res),
              const SizedBox(height: 12),
              _WasteCard(res: res),
              const SizedBox(height: 12),
              _ViewInCard(
                res: res,
                tierResults: tierResults,
                viewCurrency: _viewCurrency,
                onChanged: (v) => setState(() => _viewCurrency = v),
              ),
              SectionTitle(s.t('selling_prices')),
              Text(s.t('pricing_basis_hint'),
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              const SizedBox(height: 8),
              for (final k in priceTierKeys)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _TierCard(
                    key: ValueKey('${product.id}-$k'),
                    tier: _tiers[k] ?? product.tier(k),
                    result: tierResults[k],
                    error: tierErrors[k],
                    currency: cur,
                    onChanged: (t) => setState(() => _tiers[k] = t),
                  ),
                ),
              const SizedBox(height: 8),
              FilledButton.icon(
                icon: const Icon(Icons.save_outlined),
                onPressed: (_saving || tierResults.length != priceTierKeys.length)
                    ? null
                    : () => _save(product, res!, tierResults),
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52)),
                label: Text(s.t('save_calculation')),
              ),
              const SizedBox(height: 8),
              Text(s.t('save_calculation_hint'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            ],
          ],
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(s.t('cost_calculator'))),
      body: body,
    );
  }
}

// ---------------------------------------------------------------------------

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.res});

  final CostResult res;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;
    final cur = res.currency;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.t('cost_per_piece'),
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
          const SizedBox(height: 2),
          Text(
            fmtMoney(res.costPerPiece, cur, decimals: 2),
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: cs.primary,
                ),
          ),
          Text(
            fmtMoney(res.costPerPiece, cur, decimals: 4),
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
          const Divider(height: 28),
          KeyValueRow(s.t('ingredient_cost'), fmtMoney(res.ingredientCost, cur)),
          KeyValueRow(s.t('packaging_cost'), fmtMoney(res.packagingCost, cur)),
          KeyValueRow(s.t('gas_electricity'), fmtMoney(res.gasElectricity, cur)),
          KeyValueRow(s.t('labor'), fmtMoney(res.labor, cur)),
          KeyValueRow(s.t('other_expenses'), fmtMoney(res.otherExpenses, cur)),
          const Divider(height: 20),
          KeyValueRow(s.t('total_batch_cost'), fmtMoney(res.totalBatchCost, cur),
              bold: true),
          KeyValueRow(s.t('final_yield'),
              s.t('yield_pieces', {'n': fmtQty(res.finalYield)}),
              muted: true),
          const Divider(height: 20),
          if (res.piecesPerPackage > 1)
            KeyValueRow(
                s.t('cost_per_package', {'n': '${res.piecesPerPackage}'}),
                fmtMoney(res.costPerPackage, cur)),
          if (res.costPerKg != null)
            KeyValueRow(s.t('cost_per_kg'), fmtMoney(res.costPerKg!, cur)),
          if (res.ingredientLines.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                title: Text(s.t('ingredient_breakdown'),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                children: [
                  for (final l in res.ingredientLines)
                    KeyValueRow(
                      '${l.name} (${fmtQty(l.quantity ?? 0)} ${s.t(l.unit!.labelKey)})',
                      fmtMoney(l.cost, cur),
                    ),
                  for (final l in res.packagingLines)
                    KeyValueRow(
                      '${l.name}${l.includedInPrice ? '' : ' · ${s.t('not_in_price')}'}',
                      fmtMoney(l.cost, cur),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _WasteCard extends StatelessWidget {
  const _WasteCard({required this.res});

  final CostResult res;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;
    final cur = res.currency;
    String text;
    if (res.finalYield < res.expectedYield - 1e-9) {
      text = s.t('waste_explain', {
        'lost': fmtQty(res.expectedYield - res.finalYield),
        'expected': fmtQty(res.expectedYield),
        'pct': fmtPercent(res.impliedWastePercent),
        'final': fmtQty(res.finalYield),
        'before': fmtMoney(res.costPerPieceWithoutWaste, cur),
        'after': fmtMoney(res.costPerPiece, cur),
        'extra': fmtMoney(res.wasteImpactPerPiece, cur),
      });
    } else if (res.finalYield > res.expectedYield + 1e-9) {
      text = s.t('waste_gain', {
        'expected': fmtQty(res.expectedYield),
        'final': fmtQty(res.finalYield),
      });
    } else {
      text = s.t('waste_none');
    }
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 20, color: cs.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(height: 1.4)),
          ),
        ],
      ),
    );
  }
}

class _ViewInCard extends StatelessWidget {
  const _ViewInCard({
    required this.res,
    required this.tierResults,
    required this.viewCurrency,
    required this.onChanged,
  });

  final CostResult res;
  final Map<String, TierResult> tierResults;
  final String? viewCurrency;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = context.watch<AppState>();
    final from = res.currency;
    final to = viewCurrency;

    Widget? converted;
    if (to != null && to != from) {
      try {
        final conv = app.converter;
        final rate = conv.rateBetween(from, to);
        converted = Column(
          children: [
            KeyValueRow(s.t('cost_per_piece'),
                fmtMoney(conv.convert(res.costPerPiece, from, to), to),
                bold: true),
            KeyValueRow(s.t('total_batch_cost'),
                fmtMoney(conv.convert(res.totalBatchCost, from, to), to)),
            for (final k in priceTierKeys)
              if (tierResults[k] != null)
                KeyValueRow(
                    s.t('tier_$k'),
                    fmtMoney(
                        conv.convert(tierResults[k]!.sellingPrice, from, to), to)),
            KeyValueRow(
              s.t('rate_used'),
              '1 $from = ${fmtRate(rate)} $to',
              muted: true,
            ),
          ],
        );
      } on AppException catch (e) {
        converted = Text(s.err(e),
            style: TextStyle(color: Theme.of(context).colorScheme.error));
      }
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            value: to ?? from,
            isExpanded: true,
            decoration: inputDeco(s.t('view_in_currency')),
            items: [
              for (final c in supportedCurrencies)
                DropdownMenuItem(
                    value: c.code,
                    child: Text('${c.code} · ${s.t(c.nameKey)}',
                        overflow: TextOverflow.ellipsis)),
            ],
            onChanged: onChanged,
          ),
          if (converted != null) ...[
            const SizedBox(height: 12),
            converted,
          ],
        ],
      ),
    );
  }
}

class _TierCard extends StatefulWidget {
  const _TierCard({
    super.key,
    required this.tier,
    required this.result,
    required this.error,
    required this.currency,
    required this.onChanged,
  });

  final PriceTier tier;
  final TierResult? result;
  final AppException? error;
  final String currency;
  final ValueChanged<PriceTier> onChanged;

  @override
  State<_TierCard> createState() => _TierCardState();
}

class _TierCardState extends State<_TierCard> {
  late PriceMethod _method;
  late final TextEditingController _percent;
  late final TextEditingController _fixed;
  late final TextEditingController _discount;
  late final TextEditingController _moq;
  late final TextEditingController _manual;

  @override
  void initState() {
    super.initState();
    final t = widget.tier;
    _method = t.method;
    _percent = TextEditingController(text: plainNum(t.percent));
    _fixed = TextEditingController(text: t.fixedProfit == 0 ? '' : plainNum(t.fixedProfit));
    _discount = TextEditingController(
        text: t.discountPercent == 0 ? '' : plainNum(t.discountPercent));
    _moq = TextEditingController(text: plainNum(t.minOrderQty));
    _manual = TextEditingController(
        text: t.manualPrice == null ? '' : plainNum(t.manualPrice!));
  }

  @override
  void dispose() {
    for (final c in [_percent, _fixed, _discount, _moq, _manual]) {
      c.dispose();
    }
    super.dispose();
  }

  void _emit() {
    final manualText = _manual.text.trim();
    widget.onChanged(PriceTier(
      key: widget.tier.key,
      method: _method,
      percent: parseNum(_percent.text) ?? double.nan,
      fixedProfit: parseNum(_fixed.text) ?? 0,
      discountPercent: parseNum(_discount.text) ?? 0,
      minOrderQty: parseNum(_moq.text) ?? 0,
      manualPrice: manualText.isEmpty ? null : (parseNum(manualText) ?? double.nan),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;
    final cur = widget.currency;
    final r = widget.result;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(s.t(widget.tier.labelKey),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              if (r != null)
                Text(fmtMoney(r.sellingPrice, cur),
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 20,
                        color: cs.primary)),
            ],
          ),
          Text(s.t('${widget.tier.key}_hint'),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          SegmentedButton<PriceMethod>(
            segments: [
              for (final m in PriceMethod.values)
                ButtonSegment(value: m, label: Text(s.t(m.labelKey))),
            ],
            selected: {_method},
            onSelectionChanged: (v) {
              setState(() => _method = v.first);
              _emit();
            },
          ),
          const SizedBox(height: 4),
          Text(s.t('method_hint_${_method.name}'),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: NumField(
                  controller: _percent,
                  label: s.t(_method == PriceMethod.margin
                      ? 'desired_margin'
                      : 'desired_markup'),
                  suffix: '%',
                  validator: _method == PriceMethod.margin
                      ? vPercentBelow100
                      : vNonNegative,
                  onChanged: (_) => _emit(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: NumField(
                  controller: _fixed,
                  label: s.t('fixed_profit'),
                  validator: vOptionalNonNegative,
                  onChanged: (_) => _emit(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: NumField(
                  controller: _discount,
                  label: s.t('discount'),
                  suffix: '%',
                  validator: vOptionalPercentBelow100,
                  onChanged: (_) => _emit(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: NumField(
                  controller: _moq,
                  label: s.t('min_order_qty'),
                  validator: vOptionalNonNegative,
                  onChanged: (_) => _emit(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          NumField(
            controller: _manual,
            label: s.t('manual_price'),
            hint: r == null ? null : fmtNum(r.suggestedPrice),
            validator: vOptionalNonNegative,
            onChanged: (_) => _emit(),
          ),
          if (widget.error != null) ...[
            const SizedBox(height: 12),
            Text(s.err(widget.error!), style: TextStyle(color: cs.error)),
          ],
          if (r != null) ...[
            const Divider(height: 28),
            if (r.overridden)
              KeyValueRow(s.t('suggested_price'), fmtMoney(r.suggestedPrice, cur),
                  muted: true),
            KeyValueRow(s.t('unit_cost'), fmtMoney(r.unitCost, cur)),
            KeyValueRow(
                s.t(r.overridden ? 'selling_price_manual' : 'selling_price'),
                fmtMoney(r.sellingPrice, cur),
                bold: true),
            KeyValueRow(s.t('profit_per_unit'), fmtMoney(r.grossProfit, cur)),
            KeyValueRow(s.t('margin'), fmtPercent(r.marginPercent)),
            KeyValueRow(s.t('markup'), fmtPercent(r.markupPercent)),
            KeyValueRow(s.t('batch_revenue'), fmtMoney(r.batchRevenue, cur)),
            KeyValueRow(s.t('batch_profit'), fmtMoney(r.batchProfit, cur),
                bold: true),
            if (r.minOrderQty > 0)
              KeyValueRow(s.t('min_order_qty'), fmtQty(r.minOrderQty), muted: true),
          ],
        ],
      ),
    );
  }
}
