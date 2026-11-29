import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/catalog.dart';
import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/units.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../state/app_state.dart';
import '../widgets.dart';

class IngredientEditScreen extends StatefulWidget {
  const IngredientEditScreen({super.key, this.ingredient});

  final Ingredient? ingredient;

  @override
  State<IngredientEditScreen> createState() => _IngredientEditScreenState();
}

class _IngredientEditScreenState extends State<IngredientEditScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _qty;
  late final TextEditingController _price;
  late final TextEditingController _supplier;
  late final TextEditingController _notes;
  late final TextEditingController _density;
  late String _category;
  late AppUnit _unit;
  late String _currency;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final i = widget.ingredient;
    final primary = context.read<AppState>().primaryCurrency;
    _name = TextEditingController(text: i?.name ?? '');
    _qty = TextEditingController(text: i == null ? '' : plainNum(i.purchaseQty));
    _price = TextEditingController(text: i == null ? '' : plainNum(i.purchasePrice));
    _supplier = TextEditingController(text: i?.supplier ?? '');
    _notes = TextEditingController(text: i?.notes ?? '');
    _density = TextEditingController(
        text: i?.density == null ? '' : plainNum(i!.density!));
    _category = i?.category ?? 'flour';
    _unit = i?.purchaseUnit ?? AppUnit.kg;
    _currency = i?.currency ?? primary;
  }

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _price.dispose();
    _supplier.dispose();
    _notes.dispose();
    _density.dispose();
    super.dispose();
  }

  Future<void> _quickPick() async {
    final s = S.of(context);
    final picked = await showModalBottomSheet<CommonIngredient>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          builder: (c, controller) => ListView(
            controller: controller,
            padding: const EdgeInsets.all(8),
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(s.t('common_ingredients'),
                    style: Theme.of(c).textTheme.titleMedium),
              ),
              for (final ci in commonIngredients)
                ListTile(
                  title: Text(s.t(ci.nameKey)),
                  subtitle: Text(s.t('cat_${ci.category}')),
                  onTap: () => Navigator.pop(c, ci),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    setState(() {
      _name.text = s.t(picked.nameKey);
      _category = picked.category;
      _unit = picked.unit;
      _density.text = picked.density?.toString() ?? '';
    });
  }

  Future<void> _save() async {
    final s = S.of(context);
    if (!_form.currentState!.validate()) return;
    final app = context.read<AppState>();
    final density = parseNum(_density.text);
    final ing = Ingredient(
      id: widget.ingredient?.id,
      name: _name.text.trim(),
      category: _category,
      purchaseQty: parseNum(_qty.text)!,
      purchaseUnit: _unit,
      purchasePrice: parseNum(_price.text)!,
      currency: _currency,
      supplier: _supplier.text,
      notes: _notes.text,
      density: (density != null && density > 0) ? density : null,
    );
    setState(() => _saving = true);
    try {
      await app.saveIngredient(ing);
      if (mounted) Navigator.pop(context);
    } on AppException catch (e) {
      if (mounted) showMessage(context, s.err(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final qty = parseNum(_qty.text);
    final price = parseNum(_price.text);
    String? preview;
    if (qty != null && qty > 0 && price != null && price >= 0) {
      final tmp = Ingredient(
        name: '',
        category: _category,
        purchaseQty: qty,
        purchaseUnit: _unit,
        purchasePrice: price,
        currency: _currency,
      );
      final du = _unit.displayUnit;
      preview =
          '${fmtMoney(tmp.pricePer(du), _currency, decimals: 4)} / ${s.t(du.labelKey)}   ·   ${fmtMoney(tmp.pricePerBase, _currency, decimals: 4)} / ${s.t(tmp.baseUnit.labelKey)}';
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.ingredient == null
            ? s.t('add_ingredient')
            : s.t('edit_ingredient')),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: inputDeco(s.t('ingredient_name')).copyWith(
                suffixIcon: IconButton(
                  tooltip: s.t('common_ingredients'),
                  icon: const Icon(Icons.list_alt_outlined),
                  onPressed: _quickPick,
                ),
              ),
              validator: (v) => vRequired(v) == null ? null : s.t('err_required'),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: _category,
              isExpanded: true,
              decoration: inputDeco(s.t('category')),
              items: [
                for (final c in ingredientCategories)
                  DropdownMenuItem(value: c, child: Text(s.t('cat_$c'))),
              ],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: NumField(
                    controller: _qty,
                    label: s.t('purchase_quantity'),
                    validator: vPositive,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<AppUnit>(
                    value: _unit,
                    isExpanded: true,
                    decoration: inputDeco(s.t('unit')),
                    items: [
                      for (final u in AppUnit.values)
                        DropdownMenuItem(value: u, child: Text(s.t(u.labelKey))),
                    ],
                    onChanged: (v) => setState(() => _unit = v ?? _unit),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: NumField(
                    controller: _price,
                    label: s.t('purchase_price'),
                    validator: vNonNegative,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: CurrencyDropdown(
                    value: _currency,
                    label: s.t('currency'),
                    onChanged: (v) => setState(() => _currency = v),
                  ),
                ),
              ],
            ),
            if (preview != null) ...[
              const SizedBox(height: 14),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.t('cost_per_unit'),
                        style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    const SizedBox(height: 4),
                    Text(preview,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (_unit.dim != UnitDim.count)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: NumField(
                  controller: _density,
                  label: s.t('density'),
                  hint: s.t('density_hint'),
                  suffix: 'g/ml',
                  validator: vOptionalNonNegative,
                ),
              ),
            TextFormField(
              controller: _supplier,
              decoration: inputDeco(s.t('supplier_optional')),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _notes,
              maxLines: 3,
              decoration: inputDeco(s.t('notes_optional')),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52)),
              child: Text(s.t('save')),
            ),
          ],
        ),
      ),
    );
  }
}
