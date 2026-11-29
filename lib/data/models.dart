import 'dart:convert';

import '../core/errors.dart';
import '../core/units.dart';

double _d(Object? v, [double fallback = 0]) =>
    v is num ? v.toDouble() : fallback;

double? _dn(Object? v) => v is num ? v.toDouble() : null;

class Ingredient {
  const Ingredient({
    this.id,
    required this.name,
    required this.category,
    required this.purchaseQty,
    required this.purchaseUnit,
    required this.purchasePrice,
    required this.currency,
    this.supplier,
    this.notes,
    this.density,
  });

  final int? id;
  final String name;
  final String category;
  final double purchaseQty;
  final AppUnit purchaseUnit;
  final double purchasePrice;
  final String currency;
  final String? supplier;
  final String? notes;

  /// Optional grams per millilitre. Lets a recipe use weight for a liquid
  /// bought by volume (or the reverse).
  final double? density;

  /// Base unit of the purchase dimension: g, ml or piece.
  AppUnit get baseUnit => AppUnit.baseOf(purchaseUnit.dim);

  double get purchaseBaseQty => purchaseQty * purchaseUnit.factor;

  /// Price of one g / ml / piece, in the ingredient's own currency.
  double get pricePerBase =>
      purchaseBaseQty > 0 ? purchasePrice / purchaseBaseQty : 0;

  /// Price per [unit] (must be the same dimension as the purchase unit).
  double pricePer(AppUnit unit) => pricePerBase * unit.factor;

  /// Cost, in the ingredient's own currency, of [qty] of [unit].
  double costOfQuantity(double qty, AppUnit unit) {
    var base = qty * unit.factor;
    final from = unit.dim;
    final to = purchaseUnit.dim;
    if (from != to) {
      final d = density;
      if (d == null ||
          d <= 0 ||
          from == UnitDim.count ||
          to == UnitDim.count) {
        throw AppException('err_unit_mismatch', {'name': name});
      }
      base = from == UnitDim.weight ? base / d : base * d;
    }
    return base * pricePerBase;
  }

  Ingredient copyAs({int? id, String? name}) => Ingredient(
        id: id,
        name: name ?? this.name,
        category: category,
        purchaseQty: purchaseQty,
        purchaseUnit: purchaseUnit,
        purchasePrice: purchasePrice,
        currency: currency,
        supplier: supplier,
        notes: notes,
        density: density,
      );

  Map<String, Object?> toMap() => {
        'name': name.trim(),
        'category': category,
        'purchase_qty': purchaseQty,
        'purchase_unit': purchaseUnit.name,
        'purchase_price': purchasePrice,
        'currency': currency,
        'supplier': (supplier ?? '').trim().isEmpty ? null : supplier!.trim(),
        'notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
        'density': density,
        'updated_at': DateTime.now().toIso8601String(),
      };

  factory Ingredient.fromMap(Map<String, Object?> m) => Ingredient(
        id: m['id'] as int?,
        name: m['name'] as String,
        category: (m['category'] as String?) ?? 'other',
        purchaseQty: _d(m['purchase_qty'], 1),
        purchaseUnit: AppUnit.parse(m['purchase_unit'] as String?),
        purchasePrice: _d(m['purchase_price']),
        currency: (m['currency'] as String?) ?? 'PHP',
        supplier: m['supplier'] as String?,
        notes: m['notes'] as String?,
        density: _dn(m['density']),
      );
}

class RecipeLine {
  const RecipeLine({
    this.id,
    required this.ingredientId,
    required this.quantity,
    required this.unit,
  });

  final int? id;
  final int ingredientId;
  final double quantity;
  final AppUnit unit;

  Map<String, Object?> toMap(int productId, int position) => {
        'product_id': productId,
        'ingredient_id': ingredientId,
        'quantity': quantity,
        'unit': unit.name,
        'position': position,
      };

  factory RecipeLine.fromMap(Map<String, Object?> m) => RecipeLine(
        id: m['id'] as int?,
        ingredientId: m['ingredient_id'] as int,
        quantity: _d(m['quantity']),
        unit: AppUnit.parse(m['unit'] as String?),
      );
}

enum PackBasis {
  perPiece,
  perPackage,
  perBatch;

  String get labelKey => 'basis_$name';

  static PackBasis parse(String? s) => PackBasis.values
      .firstWhere((b) => b.name == s, orElse: () => PackBasis.perPiece);
}

class PackagingItem {
  const PackagingItem({
    this.id,
    required this.name,
    this.ingredientId,
    this.customUnitCost = 0,
    this.customCurrency = 'PHP',
    required this.quantity,
    required this.basis,
    this.includeInPrice = true,
  });

  final int? id;
  final String name;

  /// When set, the unit cost comes from this (per-piece) ingredient.
  final int? ingredientId;
  final double customUnitCost;
  final String customCurrency;

  /// Units used per piece, per package or per batch (see [basis]).
  final double quantity;
  final PackBasis basis;

  /// When false the item is a real cost of the batch but is left out of the
  /// cost used for selling prices (e.g. the customer pays for the bag).
  final bool includeInPrice;

  Map<String, Object?> toMap(int productId, int position) => {
        'product_id': productId,
        'name': name.trim(),
        'ingredient_id': ingredientId,
        'custom_unit_cost': customUnitCost,
        'custom_currency': customCurrency,
        'quantity': quantity,
        'basis': basis.name,
        'include_in_price': includeInPrice ? 1 : 0,
        'position': position,
      };

  factory PackagingItem.fromMap(Map<String, Object?> m) => PackagingItem(
        id: m['id'] as int?,
        name: (m['name'] as String?) ?? '',
        ingredientId: m['ingredient_id'] as int?,
        customUnitCost: _d(m['custom_unit_cost']),
        customCurrency: (m['custom_currency'] as String?) ?? 'PHP',
        quantity: _d(m['quantity'], 1),
        basis: PackBasis.parse(m['basis'] as String?),
        includeInPrice: (m['include_in_price'] as int? ?? 1) == 1,
      );
}

enum PriceMethod {
  margin,
  markup;

  String get labelKey => 'method_$name';

  static PriceMethod parse(String? s) => PriceMethod.values
      .firstWhere((m) => m.name == s, orElse: () => PriceMethod.margin);
}

const List<String> priceTierKeys = ['retail', 'business', 'wholesale'];

class PriceTier {
  const PriceTier({
    required this.key,
    this.method = PriceMethod.margin,
    this.percent = 30,
    this.fixedProfit = 0,
    this.discountPercent = 0,
    this.minOrderQty = 1,
    this.manualPrice,
  });

  /// 'retail', 'business' or 'wholesale'.
  final String key;
  final PriceMethod method;

  /// Desired profit margin or markup, in percent (see [method]).
  final double percent;
  final double fixedProfit;
  final double discountPercent;
  final double minOrderQty;

  /// When not null, replaces the suggested price.
  final double? manualPrice;

  String get labelKey => 'tier_$key';

  PriceTier copyWith({
    PriceMethod? method,
    double? percent,
    double? fixedProfit,
    double? discountPercent,
    double? minOrderQty,
    double? manualPrice,
    bool clearManual = false,
  }) =>
      PriceTier(
        key: key,
        method: method ?? this.method,
        percent: percent ?? this.percent,
        fixedProfit: fixedProfit ?? this.fixedProfit,
        discountPercent: discountPercent ?? this.discountPercent,
        minOrderQty: minOrderQty ?? this.minOrderQty,
        manualPrice: clearManual ? null : (manualPrice ?? this.manualPrice),
      );

  static Map<String, PriceTier> defaults() => {
        'retail': const PriceTier(key: 'retail', percent: 40, minOrderQty: 1),
        'business':
            const PriceTier(key: 'business', percent: 30, minOrderQty: 10),
        'wholesale':
            const PriceTier(key: 'wholesale', percent: 20, minOrderQty: 50),
      };

  Map<String, Object?> toMap(int productId) => {
        'product_id': productId,
        'tier': key,
        'method': method.name,
        'percent': percent,
        'fixed_profit': fixedProfit,
        'discount_percent': discountPercent,
        'min_order_qty': minOrderQty,
        'manual_price': manualPrice,
      };

  factory PriceTier.fromMap(Map<String, Object?> m) => PriceTier(
        key: m['tier'] as String,
        method: PriceMethod.parse(m['method'] as String?),
        percent: _d(m['percent'], 30),
        fixedProfit: _d(m['fixed_profit']),
        discountPercent: _d(m['discount_percent']),
        minOrderQty: _d(m['min_order_qty'], 1),
        manualPrice: _dn(m['manual_price']),
      );
}

const List<String> productCategories = [
  'bread',
  'pita',
  'pastry',
  'cake',
  'dairy',
  'other',
];

class Product {
  Product({
    this.id,
    required this.name,
    this.category = 'bread',
    this.recipeName = '',
    this.expectedYield = 1,
    this.unitWeightG,
    this.piecesPerPackage = 1,
    this.gasElectricity = 0,
    this.labor = 0,
    this.otherExpenses = 0,
    this.expensesCurrency = 'PHP',
    this.notes = '',
    List<RecipeLine>? lines,
    List<PackagingItem>? packaging,
    Map<String, PriceTier>? tiers,
  })  : lines = lines ?? [],
        packaging = packaging ?? [],
        tiers = tiers ?? PriceTier.defaults();

  final int? id;
  final String name;
  final String category;
  final String recipeName;

  /// Pieces the recipe is expected to make in one batch.
  final double expectedYield;

  /// Weight of one finished piece in grams (optional, for cost per kg).
  final double? unitWeightG;

  /// How many pieces go into one package (a bag of four tubs = 4).
  final int piecesPerPackage;

  /// Per-batch extra expenses, all in [expensesCurrency].
  final double gasElectricity;
  final double labor;
  final double otherExpenses;
  final String expensesCurrency;
  final String notes;
  final List<RecipeLine> lines;
  final List<PackagingItem> packaging;
  final Map<String, PriceTier> tiers;

  PriceTier tier(String key) => tiers[key] ?? PriceTier.defaults()[key]!;

  Product copyWith({
    int? id,
    String? name,
    Map<String, PriceTier>? tiers,
  }) =>
      Product(
        id: id ?? this.id,
        name: name ?? this.name,
        category: category,
        recipeName: recipeName,
        expectedYield: expectedYield,
        unitWeightG: unitWeightG,
        piecesPerPackage: piecesPerPackage,
        gasElectricity: gasElectricity,
        labor: labor,
        otherExpenses: otherExpenses,
        expensesCurrency: expensesCurrency,
        notes: notes,
        lines: lines,
        packaging: packaging,
        tiers: tiers ?? this.tiers,
      );

  /// A new, independent copy (no ids) so the original is never modified.
  Product duplicate(String newName) => Product(
        name: newName,
        category: category,
        recipeName: recipeName,
        expectedYield: expectedYield,
        unitWeightG: unitWeightG,
        piecesPerPackage: piecesPerPackage,
        gasElectricity: gasElectricity,
        labor: labor,
        otherExpenses: otherExpenses,
        expensesCurrency: expensesCurrency,
        notes: notes,
        lines: [
          for (final l in lines)
            RecipeLine(
                ingredientId: l.ingredientId, quantity: l.quantity, unit: l.unit)
        ],
        packaging: [
          for (final p in packaging)
            PackagingItem(
              name: p.name,
              ingredientId: p.ingredientId,
              customUnitCost: p.customUnitCost,
              customCurrency: p.customCurrency,
              quantity: p.quantity,
              basis: p.basis,
              includeInPrice: p.includeInPrice,
            )
        ],
        tiers: {for (final e in tiers.entries) e.key: e.value},
      );

  Map<String, Object?> toMap() => {
        'name': name.trim(),
        'category': category,
        'recipe_name': recipeName.trim(),
        'expected_yield': expectedYield,
        'unit_weight_g': unitWeightG,
        'pieces_per_package': piecesPerPackage,
        'gas_electricity': gasElectricity,
        'labor': labor,
        'other_expenses': otherExpenses,
        'expenses_currency': expensesCurrency,
        'notes': notes.trim(),
        'updated_at': DateTime.now().toIso8601String(),
      };

  factory Product.fromMap(
    Map<String, Object?> m,
    List<RecipeLine> lines,
    List<PackagingItem> packaging,
    Map<String, PriceTier> tiers,
  ) {
    final merged = PriceTier.defaults()..addAll(tiers);
    return Product(
      id: m['id'] as int?,
      name: m['name'] as String,
      category: (m['category'] as String?) ?? 'other',
      recipeName: (m['recipe_name'] as String?) ?? '',
      expectedYield: _d(m['expected_yield'], 1),
      unitWeightG: _dn(m['unit_weight_g']),
      piecesPerPackage: (m['pieces_per_package'] as int?) ?? 1,
      gasElectricity: _d(m['gas_electricity']),
      labor: _d(m['labor']),
      otherExpenses: _d(m['other_expenses']),
      expensesCurrency: (m['expenses_currency'] as String?) ?? 'PHP',
      notes: (m['notes'] as String?) ?? '',
      lines: lines,
      packaging: packaging,
      tiers: merged,
    );
  }
}

/// A saved production calculation. The snapshot stores the values and the
/// exchange rates used, so later rate changes never alter history.
class BatchRecord {
  BatchRecord({
    this.id,
    this.productId,
    required this.productName,
    required this.createdAt,
    required this.currency,
    required this.finalYield,
    required this.totalCost,
    required this.unitCost,
    required this.snapshot,
  });

  final int? id;
  final int? productId;
  final String productName;
  final DateTime createdAt;
  final String currency;
  final double finalYield;
  final double totalCost;
  final double unitCost;
  final Map<String, dynamic> snapshot;

  Map<String, Object?> toMap() => {
        'product_id': productId,
        'product_name': productName,
        'created_at': createdAt.toIso8601String(),
        'currency': currency,
        'final_yield': finalYield,
        'total_cost': totalCost,
        'unit_cost': unitCost,
        'snapshot': jsonEncode(snapshot),
      };

  factory BatchRecord.fromMap(Map<String, Object?> m) {
    Map<String, dynamic> snap = {};
    try {
      final decoded = jsonDecode((m['snapshot'] as String?) ?? '{}');
      if (decoded is Map<String, dynamic>) snap = decoded;
    } catch (_) {}
    return BatchRecord(
      id: m['id'] as int?,
      productId: m['product_id'] as int?,
      productName: (m['product_name'] as String?) ?? '',
      createdAt: DateTime.tryParse((m['created_at'] as String?) ?? '') ??
          DateTime.now(),
      currency: (m['currency'] as String?) ?? 'PHP',
      finalYield: _d(m['final_yield']),
      totalCost: _d(m['total_cost']),
      unitCost: _d(m['unit_cost']),
      snapshot: snap,
    );
  }
}
