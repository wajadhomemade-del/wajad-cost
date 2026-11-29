import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/currency.dart';
import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/units.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../state/app_state.dart';
import '../widgets.dart';
import 'calculator_screen.dart';

List<AppUnit> _allowedUnits(Ingredient ing) {
  if (ing.purchaseUnit.dim == UnitDim.count) return [AppUnit.piece];
  final d = ing.density;
  if (d != null && d > 0) {
    return [AppUnit.g, AppUnit.kg, AppUnit.ml, AppUnit.l];
  }
  return AppUnit.ofDim(ing.purchaseUnit.dim);
}

class ProductEditScreen extends StatefulWidget {
  const ProductEditScreen({super.key, this.product});

  final Product? product;

  @override
  State<ProductEditScreen> createState() => _ProductEditScreenState();
}

class _ProductEditScreenState extends State<ProductEditScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _recipeName;
  late final TextEditingController _yield;
  late final TextEditingController _unitWeight;
  late final TextEditingController _perPackage;
  late final TextEditingController _gas;
  late final TextEditingController _labor;
  late final TextEditingController _other;
  late final TextEditingController _notes;
  late String _category;
  late String _expCurrency;
  late List<RecipeLine> _lines;
  late List<PackagingItem> _pack;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    final primary = context.read<AppState>().primaryCurrency;
    _name = TextEditingController(text: p?.name ?? '');
    _recipeName = TextEditingController(text: p?.recipeName ?? '');
    _yield = TextEditingController(text: p == null ? '' : plainNum(p.expectedYield));
    _unitWeight = TextEditingController(
        text: p?.unitWeightG == null ? '' : plainNum(p!.unitWeightG!));
    _perPackage = TextEditingController(text: '${p?.piecesPerPackage ?? 1}');
    _gas = TextEditingController(text: p == null ? '' : plainNum(p.gasElectricity));
    _labor = TextEditingController(text: p == null ? '' : plainNum(p.labor));
    _other = TextEditingController(text: p == null ? '' : plainNum(p.otherExpenses));
    _notes = TextEditingController(text: p?.notes ?? '');
    _category = p?.category ?? 'bread';
    _expCurrency = p?.expensesCurrency ?? primary;
    _lines = [...?p?.lines];
    _pack = [...?p?.packaging];
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _recipeName,
      _yield,
      _unitWeight,
      _perPackage,
      _gas,
      _labor,
      _other,
      _notes
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The product as currently typed, or null while numbers are incomplete.
  Product? _draft() {
    final y = parseNum(_yield.text);
    if (y == null || y <= 0) return null;
    final ppp = parseNum(_perPackage.text);
    final uw = parseNum(_unitWeight.text);
    return Product(
      id: widget.product?.id,
      name: _name.text.trim(),
      category: _category,
      recipeName: _recipeName.text.trim(),
      expectedYield: y,
      unitWeightG: (uw != null && uw > 0) ? uw : null,
      piecesPerPackage: (ppp != null && ppp >= 1) ? ppp.round() : 1,
      gasElectricity: parseNum(_gas.text) ?? 0,
      labor: parseNum(_labor.text) ?? 0,
      otherExpenses: parseNum(_other.text) ?? 0,
      expensesCurrency: _expCurrency,
      notes: _notes.text,
      lines: _lines,
      packaging: _pack,
      tiers: widget.product?.tiers,
    );
  }

  Future<void> _save({bool thenCalculate = false}) async {
    final s = S.of(context);
    if (!_form.currentState!.validate()) return;
    if (_lines.isEmpty) {
      showMessage(context, s.t('err_recipe_empty'), error: true);
      return;
    }
    final draft = _draft();
    if (draft == null) return;
    final app = context.read<AppState>();
    final nav = Navigator.of(context);
    setState(() => _saving = true);
    try {
      final id = await app.saveProduct(draft);
      if (!mounted) return;
      if (thenCalculate) {
        nav.pushReplacement(MaterialPageRoute(
            builder: (_) => CalculatorScreen(productId: id)));
      } else {
        nav.pop();
      }
    } on AppException catch (e) {
      if (mounted) showMessage(context, s.err(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ------------------------------------------------------------------ dialogs

  Future<RecipeLine?> _lineDialog({RecipeLine? initial}) async {
    final s = S.of(context);
    final ings = context.read<AppState>().ingredients;
    if (ings.isEmpty) {
      showMessage(context, s.t('add_ingredients_first'), error: true);
      return null;
    }
    var ingId = initial?.ingredientId ?? ings.first.id;
    if (!ings.any((i) => i.id == ingId)) ingId = ings.first.id;
    AppUnit? unit = initial?.unit;
    final qty = TextEditingController(
        text: initial == null ? '' : plainNum(initial.quantity));
    final key = GlobalKey<FormState>();

    return showDialog<RecipeLine>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, setD) {
        final ing = ings.firstWhere((i) => i.id == ingId);
        final allowed = _allowedUnits(ing);
        if (unit == null || !allowed.contains(unit)) {
          unit = AppUnit.baseOf(ing.purchaseUnit.dim);
        }
        return AlertDialog(
          title: Text(initial == null ? s.t('add_ingredient_line') : s.t('edit')),
          content: Form(
            key: key,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int>(
                    value: ingId,
                    isExpanded: true,
                    decoration: inputDeco(s.t('ingredient')),
                    items: [
                      for (final i in ings)
                        DropdownMenuItem(
                            value: i.id,
                            child: Text(i.name, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) => setD(() => ingId = v ?? ingId),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: NumField(
                          controller: qty,
                          label: s.t('quantity'),
                          validator: vPositive,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<AppUnit>(
                          value: unit,
                          isExpanded: true,
                          decoration: inputDeco(s.t('unit')),
                          items: [
                            for (final u in allowed)
                              DropdownMenuItem(
                                  value: u, child: Text(s.t(u.labelKey))),
                          ],
                          onChanged: (v) => setD(() => unit = v ?? unit),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(s.t('cancel'))),
            FilledButton(
              onPressed: () {
                if (!key.currentState!.validate()) return;
                Navigator.pop(
                  c,
                  RecipeLine(
                    id: initial?.id,
                    ingredientId: ingId!,
                    quantity: parseNum(qty.text)!,
                    unit: unit!,
                  ),
                );
              },
              child: Text(s.t('ok')),
            ),
          ],
        );
      }),
    );
  }

  Future<PackagingItem?> _packDialog({PackagingItem? initial}) async {
    final s = S.of(context);
    final app = context.read<AppState>();
    final pieceIngs = app.ingredients
        .where((i) => i.purchaseUnit.dim == UnitDim.count)
        .toList();
    var fromIngredient = initial?.ingredientId != null &&
        pieceIngs.any((i) => i.id == initial!.ingredientId);
    var ingId = fromIngredient ? initial!.ingredientId : pieceIngs.firstOrNull?.id;
    var currency = initial?.customCurrency ?? app.primaryCurrency;
    var basis = initial?.basis ?? PackBasis.perPiece;
    var include = initial?.includeInPrice ?? true;
    final name = TextEditingController(text: initial?.name ?? '');
    final cost = TextEditingController(
        text: (initial == null || initial.ingredientId != null)
            ? ''
            : plainNum(initial.customUnitCost));
    final qty = TextEditingController(
        text: initial == null ? '1' : plainNum(initial.quantity));
    final key = GlobalKey<FormState>();

    return showDialog<PackagingItem>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, setD) {
        return AlertDialog(
          title: Text(initial == null ? s.t('add_packaging') : s.t('edit')),
          content: Form(
            key: key,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: name,
                    decoration: inputDeco(s.t('packaging_name')),
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (v) =>
                        vRequired(v) == null ? null : s.t('err_required'),
                  ),
                  const SizedBox(height: 12),
                  if (pieceIngs.isNotEmpty) ...[
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                            value: false, label: Text(s.t('custom_cost'))),
                        ButtonSegment(
                            value: true, label: Text(s.t('from_ingredient'))),
                      ],
                      selected: {fromIngredient},
                      onSelectionChanged: (v) =>
                          setD(() => fromIngredient = v.first),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (fromIngredient)
                    DropdownButtonFormField<int>(
                      value: ingId,
                      isExpanded: true,
                      decoration: inputDeco(s.t('ingredient')),
                      items: [
                        for (final i in pieceIngs)
                          DropdownMenuItem(
                              value: i.id,
                              child: Text(i.name, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => setD(() => ingId = v ?? ingId),
                    )
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: NumField(
                            controller: cost,
                            label: s.t('cost_per_item'),
                            validator: vNonNegative,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            value: currency,
                            isExpanded: true,
                            decoration: inputDeco(s.t('currency')),
                            items: [
                              for (final cu in supportedCurrencies)
                                DropdownMenuItem(
                                    value: cu.code, child: Text(cu.code)),
                            ],
                            onChanged: (v) => setD(() => currency = v ?? currency),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 12),
                  NumField(
                    controller: qty,
                    label: s.t('items_used'),
                    validator: vPositive,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<PackBasis>(
                    value: basis,
                    isExpanded: true,
                    decoration: inputDeco(s.t('packaging_basis')),
                    items: [
                      for (final b in PackBasis.values)
                        DropdownMenuItem(
                            value: b, child: Text(s.t(b.labelKey))),
                    ],
                    onChanged: (v) => setD(() => basis = v ?? basis),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(s.t('basis_hint_${basis.name}'),
                        style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(c).colorScheme.onSurfaceVariant)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.t('include_in_price')),
                    subtitle: Text(s.t('include_in_price_hint')),
                    value: include,
                    onChanged: (v) => setD(() => include = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(s.t('cancel'))),
            FilledButton(
              onPressed: () {
                if (!key.currentState!.validate()) return;
                Navigator.pop(
                  c,
                  PackagingItem(
                    id: initial?.id,
                    name: name.text.trim(),
                    ingredientId: fromIngredient ? ingId : null,
                    customUnitCost: fromIngredient ? 0 : parseNum(cost.text)!,
                    customCurrency: currency,
                    quantity: parseNum(qty.text)!,
                    basis: basis,
                    includeInPrice: include,
                  ),
                );
              },
              child: Text(s.t('ok')),
            ),
          ],
        );
      }),
    );
  }

  // -------------------------------------------------------------------- build

  Widget _preview(S s, AppState app) {
    final d = _draft();
    if (d == null || d.lines.isEmpty) return const SizedBox.shrink();
    try {
      final r = app.costFor(d);
      final cur = app.primaryCurrency;
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.t('cost_preview'),
                  style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 6),
              KeyValueRow(s.t('ingredient_cost'), fmtMoney(r.ingredientCost, cur)),
              KeyValueRow(s.t('total_batch_cost'), fmtMoney(r.totalBatchCost, cur),
                  bold: true),
              KeyValueRow(s.t('cost_per_piece'), fmtMoney(r.costPerPiece, cur),
                  bold: true),
            ],
          ),
        ),
      );
    } on AppException catch (e) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Text(s.err(e),
            style: TextStyle(color: Theme.of(context).colorScheme.error)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = context.watch<AppState>();
    final ingMap = app.ingredientMap;
    final cs = Theme.of(context).colorScheme;

    String lineCost(RecipeLine l) {
      final ing = ingMap[l.ingredientId];
      if (ing == null) return '—';
      try {
        final own = ing.costOfQuantity(l.quantity, l.unit);
        return fmtMoney(
            app.converter.convert(own, ing.currency, app.primaryCurrency),
            app.primaryCurrency);
      } on AppException {
        return '—';
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.product == null
            ? s.t('add_product')
            : s.t('edit_product')),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: inputDeco(s.t('product_name')),
              autovalidateMode: AutovalidateMode.onUserInteraction,
              validator: (v) => vRequired(v) == null ? null : s.t('err_required'),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: _category,
              isExpanded: true,
              decoration: inputDeco(s.t('category')),
              items: [
                for (final c in productCategories)
                  DropdownMenuItem(value: c, child: Text(s.t('pcat_$c'))),
              ],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _recipeName,
              decoration: inputDeco(s.t('recipe_name')),
            ),
            SectionTitle(s.t('production')),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: NumField(
                    controller: _yield,
                    label: s.t('expected_yield'),
                    suffix: s.t('pieces'),
                    validator: vPositive,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: NumField(
                    controller: _unitWeight,
                    label: s.t('unit_weight'),
                    suffix: 'g',
                    validator: vOptionalNonNegative,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(s.t('expected_yield_hint'),
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            const SizedBox(height: 14),
            TextFormField(
              controller: _perPackage,
              keyboardType: TextInputType.number,
              decoration: inputDeco(s.t('pieces_per_package')),
              autovalidateMode: AutovalidateMode.onUserInteraction,
              onChanged: (_) => setState(() {}),
              validator: (v) {
                final k = vPositive(v);
                if (k != null) return s.t(k);
                final n = parseNum(v)!;
                return n == n.roundToDouble() ? null : s.t('err_integer');
              },
            ),

            // ----- recipe
            SectionTitle(
              s.t('recipe'),
              trailing: TextButton.icon(
                icon: const Icon(Icons.add),
                label: Text(s.t('add')),
                onPressed: () async {
                  final l = await _lineDialog();
                  if (l != null) setState(() => _lines.add(l));
                },
              ),
            ),
            if (_lines.isEmpty)
              Text(s.t('recipe_empty_hint'),
                  style: TextStyle(color: cs.onSurfaceVariant))
            else
              for (var i = 0; i < _lines.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 4, 8),
                    onTap: () async {
                      final l = await _lineDialog(initial: _lines[i]);
                      if (l != null) setState(() => _lines[i] = l);
                    },
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(ingMap[_lines[i].ingredientId]?.name ?? '?',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                              Text(
                                '${fmtQty(_lines[i].quantity)} ${s.t(_lines[i].unit.labelKey)}',
                                style: TextStyle(
                                    fontSize: 12, color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        Text(lineCost(_lines[i])),
                        IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: s.t('delete'),
                          onPressed: () => setState(() => _lines.removeAt(i)),
                        ),
                      ],
                    ),
                  ),
                ),

            // ----- packaging
            SectionTitle(
              s.t('packaging'),
              trailing: TextButton.icon(
                icon: const Icon(Icons.add),
                label: Text(s.t('add')),
                onPressed: () async {
                  final k = await _packDialog();
                  if (k != null) setState(() => _pack.add(k));
                },
              ),
            ),
            if (_pack.isEmpty)
              Text(s.t('packaging_empty_hint'),
                  style: TextStyle(color: cs.onSurfaceVariant))
            else
              for (var i = 0; i < _pack.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 4, 8),
                    onTap: () async {
                      final k = await _packDialog(initial: _pack[i]);
                      if (k != null) setState(() => _pack[i] = k);
                    },
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_pack[i].name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                              Text(
                                '${fmtQty(_pack[i].quantity)} × ${s.t(_pack[i].basis.labelKey)}'
                                '${_pack[i].includeInPrice ? '' : ' · ${s.t('not_in_price')}'}',
                                style: TextStyle(
                                    fontSize: 12, color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: s.t('delete'),
                          onPressed: () => setState(() => _pack.removeAt(i)),
                        ),
                      ],
                    ),
                  ),
                ),

            // ----- extra expenses
            SectionTitle(s.t('extra_expenses')),
            Text(s.t('extra_expenses_hint'),
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            const SizedBox(height: 12),
            CurrencyDropdown(
              value: _expCurrency,
              label: s.t('expenses_currency'),
              onChanged: (v) => setState(() => _expCurrency = v),
            ),
            const SizedBox(height: 12),
            NumField(
              controller: _gas,
              label: s.t('gas_electricity'),
              validator: vOptionalNonNegative,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            NumField(
              controller: _labor,
              label: s.t('labor'),
              validator: vOptionalNonNegative,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            NumField(
              controller: _other,
              label: s.t('other_expenses'),
              validator: vOptionalNonNegative,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _notes,
              maxLines: 3,
              decoration: inputDeco(s.t('production_notes')),
            ),
            _preview(s, app),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : () => _save(),
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52)),
              child: Text(s.t('save')),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _saving ? null : () => _save(thenCalculate: true),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52)),
              child: Text(s.t('save_and_calculate')),
            ),
          ],
        ),
      ),
    );
  }
}
