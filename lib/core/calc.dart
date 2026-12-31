import '../data/models.dart';
import 'currency.dart';
import 'errors.dart';
import 'units.dart';

enum YieldMode { actualYield, wastePercent }

/// Either the actual final yield OR a waste percentage, never both, so waste
/// cannot be counted twice.
class YieldInput {
  const YieldInput(this.mode, this.value);

  final YieldMode mode;
  final double value;
}

class CostLine {
  const CostLine({
    required this.name,
    required this.cost,
    this.quantity,
    this.unit,
    this.includedInPrice = true,
  });

  final String name;
  final double cost;
  final double? quantity;
  final AppUnit? unit;
  final bool includedInPrice;
}

class CostResult {
  const CostResult({
    required this.currency,
    required this.expectedYield,
    required this.finalYield,
    required this.impliedWastePercent,
    required this.ingredientLines,
    required this.packagingLines,
    required this.ingredientCost,
    required this.packagingCost,
    required this.packagingCostInPrice,
    required this.gasElectricity,
    required this.labor,
    required this.otherExpenses,
    required this.totalBatchCost,
    required this.pricingBatchCost,
    required this.costPerPiece,
    required this.pricingCostPerPiece,
    required this.costPerPackage,
    required this.costPerKg,
    required this.costPerPieceWithoutWaste,
    required this.piecesPerPackage,
  });

  final String currency;
  final double expectedYield;
  final double finalYield;

  /// (1 - final / expected) * 100. Positive means pieces were lost.
  final double impliedWastePercent;
  final List<CostLine> ingredientLines;
  final List<CostLine> packagingLines;
  final double ingredientCost;

  /// All packaging, whether or not it counts towards selling prices.
  final double packagingCost;
  final double packagingCostInPrice;
  final double gasElectricity;
  final double labor;
  final double otherExpenses;
  final double totalBatchCost;

  /// Batch cost used for selling prices (excludes packaging flagged
  /// "not in price").
  final double pricingBatchCost;
  final double costPerPiece;
  final double pricingCostPerPiece;
  final double costPerPackage;

  /// Null when the product has no unit weight.
  final double? costPerKg;

  /// Batch cost spread over the expected (no-loss) yield, for comparison.
  final double costPerPieceWithoutWaste;
  final int piecesPerPackage;

  /// Extra cost per piece caused by lost production.
  double get wasteImpactPerPiece => costPerPiece - costPerPieceWithoutWaste;
}

class CostEngine {
  /// Final yield from either an actual yield or a waste percentage.
  static double resolveFinalYield(double expectedYield, YieldInput y) {
    if (!(expectedYield > 0)) throw const AppException('err_yield_positive');
    switch (y.mode) {
      case YieldMode.actualYield:
        if (!(y.value > 0)) throw const AppException('err_yield_positive');
        return y.value;
      case YieldMode.wastePercent:
        if (!(y.value >= 0) || y.value >= 100) {
          throw const AppException('err_waste_range');
        }
        return expectedYield * (1 - y.value / 100);
    }
  }

  static CostResult calculate({
    required Product product,
    required Map<int, Ingredient> ingredients,
    required CurrencyConverter converter,
    required String currency,
    required YieldInput yieldInput,
  }) {
    if (product.lines.isEmpty) throw const AppException('err_recipe_empty');
    final finalYield = resolveFinalYield(product.expectedYield, yieldInput);

    // Ingredients.
    final ingLines = <CostLine>[];
    var ingTotal = 0.0;
    for (final line in product.lines) {
      final ing = ingredients[line.ingredientId];
      if (ing == null) throw const AppException('err_ingredient_missing');
      if (!(line.quantity > 0)) {
        throw AppException('err_line_quantity', {'name': ing.name});
      }
      final own = ing.costOfQuantity(line.quantity, line.unit);
      final cost = converter.convert(own, ing.currency, currency);
      ingTotal += cost;
      ingLines.add(CostLine(
        name: ing.name,
        cost: cost,
        quantity: line.quantity,
        unit: line.unit,
      ));
    }

    // Packaging. Whole packages are used, so partial packages round up.
    final ppp = product.piecesPerPackage < 1 ? 1 : product.piecesPerPackage;
    final packages = (finalYield / ppp - 1e-9).ceil().toDouble();
    final packLines = <CostLine>[];
    var packTotal = 0.0;
    var packInPrice = 0.0;
    for (final item in product.packaging) {
      double unitCost;
      String cur;
      if (item.ingredientId != null) {
        final ing = ingredients[item.ingredientId];
        if (ing == null) throw const AppException('err_ingredient_missing');
        unitCost = ing.pricePerBase;
        cur = ing.currency;
      } else {
        unitCost = item.customUnitCost;
        cur = item.customCurrency;
      }
      if (!(item.quantity > 0)) {
        throw AppException('err_line_quantity', {'name': item.name});
      }
      if (unitCost < 0) throw const AppException('err_negative');
      final double multiplier;
      switch (item.basis) {
        case PackBasis.perPiece:
          multiplier = finalYield;
        case PackBasis.perPackage:
          multiplier = packages;
        case PackBasis.perBatch:
          multiplier = 1;
      }
      final cost =
          converter.convert(unitCost * item.quantity * multiplier, cur, currency);
      packTotal += cost;
      if (item.includeInPrice) packInPrice += cost;
      packLines.add(CostLine(
        name: item.name,
        cost: cost,
        includedInPrice: item.includeInPrice,
      ));
    }

    // Extra production expenses (per batch).
    double extra(double v) {
      if (v < 0) throw const AppException('err_negative');
      return converter.convert(v, product.expensesCurrency, currency);
    }

    final gas = extra(product.gasElectricity);
    final labor = extra(product.labor);
    final other = extra(product.otherExpenses);

    final total = ingTotal + packTotal + gas + labor + other;
    final pricingTotal = total - (packTotal - packInPrice);

    final uw = product.unitWeightG;
    final costPerKg = (uw != null && uw > 0)
        ? total / (finalYield * uw / 1000)
        : null;

    return CostResult(
      currency: currency,
      expectedYield: product.expectedYield,
      finalYield: finalYield,
      impliedWastePercent: (1 - finalYield / product.expectedYield) * 100,
      ingredientLines: ingLines,
      packagingLines: packLines,
      ingredientCost: ingTotal,
      packagingCost: packTotal,
      packagingCostInPrice: packInPrice,
      gasElectricity: gas,
      labor: labor,
      otherExpenses: other,
      totalBatchCost: total,
      pricingBatchCost: pricingTotal,
      costPerPiece: total / finalYield,
      pricingCostPerPiece: pricingTotal / finalYield,
      costPerPackage: total / finalYield * ppp,
      costPerKg: costPerKg,
      costPerPieceWithoutWaste: total / product.expectedYield,
      piecesPerPackage: ppp,
    );
  }
}

class TierResult {
  const TierResult({
    required this.tierKey,
    required this.unitCost,
    required this.suggestedPrice,
    required this.sellingPrice,
    required this.grossProfit,
    required this.marginPercent,
    required this.markupPercent,
    required this.batchRevenue,
    required this.batchProfit,
    required this.minOrderQty,
    required this.overridden,
  });

  final String tierKey;
  final double unitCost;

  /// Price suggested from the settings (after fixed profit and discount).
  final double suggestedPrice;

  /// Suggested price, or the manual price when one was entered.
  final double sellingPrice;
  final double grossProfit;
  final double marginPercent;
  final double markupPercent;
  final double batchRevenue;
  final double batchProfit;
  final double minOrderQty;
  final bool overridden;
}

class PricingEngine {
  /// Margin:  price = cost / (1 - margin)
  /// Markup:  price = cost * (1 + markup)
  /// Then the fixed profit per unit is added, then the customer discount is
  /// taken off. A manual price replaces the suggestion entirely.
  ///
  /// [unitCost] is the REAL cost of one piece and is what profit, margin and
  /// markup are measured against. [priceBaseCost] is the cost the suggested
  /// price is built from; it differs only when some packaging is switched off
  /// for pricing. When omitted it equals [unitCost].
  static TierResult price({
    required PriceTier tier,
    required double unitCost,
    required double finalYield,
    double? priceBaseCost,
  }) {
    final basis = priceBaseCost ?? unitCost;
    if (!(unitCost >= 0) || !(basis >= 0)) throw const AppException('err_negative');
    if (!(finalYield > 0)) throw const AppException('err_yield_positive');
    if (!(tier.percent >= 0)) throw const AppException('err_negative');
    if (tier.method == PriceMethod.margin && tier.percent >= 100) {
      throw const AppException('err_percent_lt_100');
    }
    if (!(tier.fixedProfit >= 0)) throw const AppException('err_negative');
    if (!(tier.discountPercent >= 0) || tier.discountPercent >= 100) {
      throw const AppException('err_percent_lt_100');
    }
    if (!(tier.minOrderQty >= 0)) throw const AppException('err_negative');
    final manual = tier.manualPrice;
    if (manual != null && !(manual >= 0)) {
      throw const AppException('err_negative');
    }

    final base = tier.method == PriceMethod.margin
        ? basis / (1 - tier.percent / 100)
        : basis * (1 + tier.percent / 100);
    final list = base + tier.fixedProfit;
    final suggested = list * (1 - tier.discountPercent / 100);
    final selling = manual ?? suggested;
    final profit = selling - unitCost;
    return TierResult(
      tierKey: tier.key,
      unitCost: unitCost,
      suggestedPrice: suggested,
      sellingPrice: selling,
      grossProfit: profit,
      marginPercent: selling > 0 ? profit / selling * 100 : 0,
      markupPercent: unitCost > 0 ? profit / unitCost * 100 : 0,
      batchRevenue: selling * finalYield,
      batchProfit: profit * finalYield,
      minOrderQty: tier.minOrderQty,
      overridden: manual != null,
    );
  }
}
