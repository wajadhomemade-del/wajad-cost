import 'package:flutter_test/flutter_test.dart';
import 'package:wajad_cost/core/calc.dart';
import 'package:wajad_cost/core/currency.dart';
import 'package:wajad_cost/core/errors.dart';
import 'package:wajad_cost/core/units.dart';
import 'package:wajad_cost/data/models.dart';

const _same = CurrencyConverter({});

Ingredient _ing(int id, String name, double qty, AppUnit unit, double price,
        {String cur = 'PHP', double? density}) =>
    Ingredient(
      id: id,
      name: name,
      category: 'other',
      purchaseQty: qty,
      purchaseUnit: unit,
      purchasePrice: price,
      currency: cur,
      density: density,
    );

Map<int, Ingredient> _map(List<Ingredient> l) => {for (final i in l) i.id!: i};

CostResult _calc(
  Product p,
  Map<int, Ingredient> ings, {
  CurrencyConverter conv = _same,
  String currency = 'PHP',
  YieldInput? y,
}) =>
    CostEngine.calculate(
      product: p,
      ingredients: ings,
      converter: conv,
      currency: currency,
      yieldInput: y ?? YieldInput(YieldMode.actualYield, p.expectedYield),
    );

void main() {
  group('1. Ingredient cost', () {
    test('price per gram and per kg from a 25 kg sack', () {
      final flour = _ing(1, 'Flour', 25, AppUnit.kg, 1250);
      expect(flour.pricePerBase, closeTo(0.05, 1e-12)); // per g
      expect(flour.pricePer(AppUnit.kg), closeTo(50, 1e-9));
      expect(flour.costOfQuantity(1000, AppUnit.g), closeTo(50, 1e-9));
      expect(flour.costOfQuantity(1, AppUnit.kg), closeTo(50, 1e-9));
    });

    test('liquid bought by volume, used by weight, needs density', () {
      final oil = _ing(1, 'Oil', 1, AppUnit.l, 150, density: 0.92);
      // 30 g of oil = 30 / 0.92 ml
      expect(oil.costOfQuantity(30, AppUnit.g), closeTo(30 / 0.92 * 0.15, 1e-9));
      final noDensity = _ing(2, 'Oil', 1, AppUnit.l, 150);
      expect(() => noDensity.costOfQuantity(30, AppUnit.g),
          throwsA(isA<AppException>()));
    });

    test('eggs priced per piece', () {
      final eggs = _ing(1, 'Eggs', 30, AppUnit.piece, 270); // 9 each
      expect(eggs.costOfQuantity(4, AppUnit.piece), closeTo(36, 1e-9));
    });
  });

  group('2. Recipe total (whole wheat pita)', () {
    final ings = _map([
      _ing(1, 'Flour', 25, AppUnit.kg, 1250),
      _ing(2, 'Water', 1, AppUnit.l, 2, density: 1.0),
      _ing(3, 'Salt', 1, AppUnit.kg, 30),
      _ing(4, 'Yeast', 500, AppUnit.g, 400),
      _ing(5, 'Honey', 1, AppUnit.kg, 400),
      _ing(6, 'Oil', 1, AppUnit.l, 150, density: 0.92),
    ]);
    final pita = Product(
      name: 'Whole Wheat Pita Bread',
      expectedYield: 50,
      lines: const [
        RecipeLine(ingredientId: 1, quantity: 1000, unit: AppUnit.g),
        RecipeLine(ingredientId: 2, quantity: 700, unit: AppUnit.g),
        RecipeLine(ingredientId: 3, quantity: 20, unit: AppUnit.g),
        RecipeLine(ingredientId: 4, quantity: 10, unit: AppUnit.g),
        RecipeLine(ingredientId: 5, quantity: 40, unit: AppUnit.g),
        RecipeLine(ingredientId: 6, quantity: 30, unit: AppUnit.g),
      ],
    );

    test('ingredient cost adds up', () {
      final r = _calc(pita, ings);
      final expected = 50 + 1.4 + 0.6 + 8 + 16 + (30 / 0.92 * 0.15);
      expect(r.ingredientCost, closeTo(expected, 1e-9));
      expect(r.totalBatchCost, closeTo(expected, 1e-9));
      expect(r.ingredientLines.length, 6);
    });

    test('empty recipe is rejected', () {
      expect(() => _calc(Product(name: 'x', expectedYield: 10), ings),
          throwsA(isA<AppException>()));
    });

    test('duplicate is independent of the original', () {
      final copy = pita.duplicate('Pita (copy)');
      expect(copy.id, isNull);
      expect(identical(copy.lines, pita.lines), isFalse);
      expect(copy.lines.length, pita.lines.length);
    });
  });

  group('3. Cost per unit uses the real yield', () {
    final ings = _map([_ing(1, 'Batch', 1, AppUnit.piece, 1600)]);
    final p = Product(
      name: 'Rolls',
      expectedYield: 110,
      lines: const [RecipeLine(ingredientId: 1, quantity: 1, unit: AppUnit.piece)],
    );

    test('1,600 / 110 = 14.5454...', () {
      final r = _calc(p, ings);
      expect(r.totalBatchCost, closeTo(1600, 1e-9));
      expect(r.costPerPiece, closeTo(1600 / 110, 1e-12));
      expect(r.costPerPiece, closeTo(14.545454545454545, 1e-9));
    });

    test('changing the yield recalculates', () {
      final r = _calc(p, ings, y: const YieldInput(YieldMode.actualYield, 100));
      expect(r.costPerPiece, closeTo(16, 1e-12));
    });

    test('yield must be positive', () {
      expect(
          () => _calc(p, ings, y: const YieldInput(YieldMode.actualYield, 0)),
          throwsA(isA<AppException>()));
      expect(
          () => _calc(p, ings, y: const YieldInput(YieldMode.actualYield, -5)),
          throwsA(isA<AppException>()));
    });

    test('cost per kg uses unit weight', () {
      final heavy = Product(
        name: 'Loaf',
        expectedYield: 50,
        unitWeightG: 80,
        lines: p.lines,
      );
      final i = _map([_ing(1, 'Batch', 1, AppUnit.piece, 200)]);
      final r = _calc(heavy, i); // 50 * 80 g = 4 kg, cost 200
      expect(r.costPerKg, closeTo(50, 1e-9));
      expect(_calc(p, ings).costPerKg, isNull);
    });

    test('gas, labor and other expenses are added to the batch', () {
      final withExtras = Product(
        name: 'Rolls',
        expectedYield: 110,
        gasElectricity: 10,
        labor: 20,
        otherExpenses: 5,
        lines: p.lines,
      );
      final r = _calc(withExtras, ings);
      expect(r.totalBatchCost, closeTo(1635, 1e-9));
      expect(r.gasElectricity, 10);
      expect(r.labor, 20);
      expect(r.otherExpenses, 5);
    });
  });

  group('4. Packaging allocation (4 tubs per bag)', () {
    final ings = _map([_ing(1, 'Yogurt base', 1, AppUnit.piece, 100)]);
    const lines = [RecipeLine(ingredientId: 1, quantity: 1, unit: AppUnit.piece)];

    Product build({double yieldQty = 40, List<PackagingItem>? pack}) => Product(
          name: 'Yogurt',
          expectedYield: yieldQty,
          piecesPerPackage: 4,
          lines: lines,
          packaging: pack ??
              const [
                PackagingItem(
                    name: 'Bag',
                    customUnitCost: 2,
                    quantity: 1,
                    basis: PackBasis.perPackage),
                PackagingItem(
                    name: 'Label',
                    customUnitCost: 0.5,
                    quantity: 1,
                    basis: PackBasis.perPiece,
                    includeInPrice: false),
                PackagingItem(
                    name: 'Box',
                    customUnitCost: 5,
                    quantity: 1,
                    basis: PackBasis.perBatch),
              ],
        );

    test('per piece, per package and per batch', () {
      final r = _calc(build(), ings);
      // bags: 10 x 2 = 20, labels: 40 x 0.5 = 20, box: 5
      expect(r.packagingCost, closeTo(45, 1e-9));
      expect(r.totalBatchCost, closeTo(145, 1e-9));
      expect(r.costPerPiece, closeTo(145 / 40, 1e-12));
      expect(r.costPerPackage, closeTo(145 / 40 * 4, 1e-12));
      expect(r.piecesPerPackage, 4);
    });

    test('items excluded from price leave the pricing cost lower', () {
      final r = _calc(build(), ings);
      expect(r.packagingCostInPrice, closeTo(25, 1e-9));
      expect(r.pricingBatchCost, closeTo(125, 1e-9));
      expect(r.pricingCostPerPiece, closeTo(125 / 40, 1e-12));
      expect(r.totalBatchCost, closeTo(145, 1e-9)); // real cost unchanged
    });

    test('a partly filled bag still costs a whole bag', () {
      final r = _calc(
        build(yieldQty: 41, pack: const [
          PackagingItem(
              name: 'Bag',
              customUnitCost: 2,
              quantity: 1,
              basis: PackBasis.perPackage),
        ]),
        ings,
      );
      expect(r.packagingCost, closeTo(22, 1e-9)); // ceil(41/4) = 11 bags
    });

    test('packaging taken from the ingredient list', () {
      final i = _map([
        _ing(1, 'Yogurt base', 1, AppUnit.piece, 100),
        _ing(2, 'Plastic bags', 100, AppUnit.piece, 150), // 1.5 each
      ]);
      final p = build(pack: const [
        PackagingItem(
            name: 'Plastic bags',
            ingredientId: 2,
            quantity: 1,
            basis: PackBasis.perPackage),
      ]);
      expect(_calc(p, i).packagingCost, closeTo(15, 1e-9));
    });
  });

  group('5. Production waste', () {
    final ings = _map([_ing(1, 'Batch', 1, AppUnit.piece, 900)]);
    final p = Product(
      name: 'Bread',
      expectedYield: 100,
      lines: const [RecipeLine(ingredientId: 1, quantity: 1, unit: AppUnit.piece)],
    );

    test('10% waste -> 90 pieces, 10 per piece', () {
      final r = _calc(p, ings, y: const YieldInput(YieldMode.wastePercent, 10));
      expect(r.finalYield, closeTo(90, 1e-9));
      expect(r.costPerPiece, closeTo(10, 1e-9));
      expect(r.costPerPieceWithoutWaste, closeTo(9, 1e-9));
      expect(r.wasteImpactPerPiece, closeTo(1, 1e-9));
      expect(r.impliedWastePercent, closeTo(10, 1e-9));
    });

    test('entering the actual yield gives the same answer (no double count)', () {
      final byPct =
          _calc(p, ings, y: const YieldInput(YieldMode.wastePercent, 10));
      final byYield =
          _calc(p, ings, y: const YieldInput(YieldMode.actualYield, 90));
      expect(byYield.costPerPiece, closeTo(byPct.costPerPiece, 1e-12));
      expect(byYield.totalBatchCost, closeTo(900, 1e-9)); // cost never inflated
    });

    test('waste must be 0 to under 100', () {
      for (final bad in [-1.0, 100.0, 150.0]) {
        expect(
            () => _calc(p, ings, y: YieldInput(YieldMode.wastePercent, bad)),
            throwsA(isA<AppException>()));
      }
      expect(
          _calc(p, ings, y: const YieldInput(YieldMode.wastePercent, 0))
              .costPerPiece,
          closeTo(9, 1e-9));
    });
  });

  group('6. Currency conversion', () {
    const conv = CurrencyConverter({'PHP': 56, 'SDG': 600, 'EGP': 50});

    test('USD is the pivot', () {
      expect(conv.convert(1, 'USD', 'PHP'), closeTo(56, 1e-9));
      expect(conv.convert(56, 'PHP', 'USD'), closeTo(1, 1e-9));
      expect(conv.convert(56, 'PHP', 'SDG'), closeTo(600, 1e-9));
      expect(conv.convert(100, 'PHP', 'PHP'), 100);
    });

    test('round trip is stable', () {
      final there = conv.convert(123.45, 'EGP', 'SDG');
      expect(conv.convert(there, 'SDG', 'EGP'), closeTo(123.45, 1e-9));
    });

    test('a missing rate throws instead of guessing', () {
      expect(() => conv.convert(1, 'SAR', 'PHP'),
          throwsA(isA<MissingRateException>()));
      expect(
          () => const CurrencyConverter({'PHP': 0}).convert(1, 'PHP', 'USD'),
          throwsA(isA<MissingRateException>()));
      expect(conv.has('SAR'), isFalse);
      expect(conv.has('USD'), isTrue);
    });

    test('ingredients in different currencies roll up into the chosen one', () {
      final i = _map([
        _ing(1, 'Imported', 1, AppUnit.kg, 10, cur: 'USD'), // $10/kg
        _ing(2, 'Local', 1, AppUnit.kg, 560, cur: 'PHP'),
      ]);
      final p = Product(
        name: 'Mix',
        expectedYield: 10,
        lines: const [
          RecipeLine(ingredientId: 1, quantity: 1, unit: AppUnit.kg),
          RecipeLine(ingredientId: 2, quantity: 1, unit: AppUnit.kg),
        ],
      );
      expect(_calc(p, i, conv: conv, currency: 'PHP').totalBatchCost,
          closeTo(1120, 1e-9));
      expect(_calc(p, i, conv: conv, currency: 'USD').totalBatchCost,
          closeTo(20, 1e-9));
      expect(_calc(p, i, conv: conv, currency: 'SDG').totalBatchCost,
          closeTo(12000, 1e-9));
    });

    test('expenses are converted from their own currency', () {
      final i = _map([_ing(1, 'B', 1, AppUnit.piece, 100)]);
      final p = Product(
        name: 'P',
        expectedYield: 10,
        labor: 1, // 1 USD
        expensesCurrency: 'USD',
        lines: const [RecipeLine(ingredientId: 1, quantity: 1, unit: AppUnit.piece)],
      );
      final r = _calc(p, i, conv: conv);
      expect(r.labor, closeTo(56, 1e-9));
      expect(r.totalBatchCost, closeTo(156, 1e-9));
    });
  });

  group('7-9. Pricing: margin, markup, wholesale', () {
    PriceTier tier(String key,
            {PriceMethod method = PriceMethod.margin,
            double percent = 30,
            double fixed = 0,
            double discount = 0,
            double? manual}) =>
        PriceTier(
          key: key,
          method: method,
          percent: percent,
          fixedProfit: fixed,
          discountPercent: discount,
          manualPrice: manual,
        );

    test('margin: price = cost / (1 - margin)', () {
      final cost = 1600 / 110;
      final r = PricingEngine.price(
          tier: tier('retail', percent: 40), unitCost: cost, finalYield: 110);
      expect(r.sellingPrice, closeTo(cost / 0.6, 1e-9));
      expect(r.marginPercent, closeTo(40, 1e-9));
      expect(r.markupPercent, closeTo(66.6666667, 1e-6));
      expect(r.grossProfit, closeTo(cost / 0.6 - cost, 1e-9));
      expect(r.batchRevenue, closeTo(cost / 0.6 * 110, 1e-9));
      expect(r.batchProfit, closeTo((cost / 0.6 - cost) * 110, 1e-9));
    });

    test('markup: price = cost * (1 + markup)', () {
      final r = PricingEngine.price(
          tier: tier('retail', method: PriceMethod.markup, percent: 50),
          unitCost: 10,
          finalYield: 100);
      expect(r.sellingPrice, closeTo(15, 1e-9));
      expect(r.markupPercent, closeTo(50, 1e-9));
      expect(r.marginPercent, closeTo(33.3333333, 1e-6)); // not 50
    });

    test('same 30% gives different prices for margin and markup', () {
      final m = PricingEngine.price(
          tier: tier('r', percent: 30), unitCost: 70, finalYield: 1);
      final k = PricingEngine.price(
          tier: tier('r', method: PriceMethod.markup, percent: 30),
          unitCost: 70,
          finalYield: 1);
      expect(m.sellingPrice, closeTo(100, 1e-9));
      expect(k.sellingPrice, closeTo(91, 1e-9));
    });

    test('wholesale: margin, fixed profit, then discount', () {
      final r = PricingEngine.price(
          tier: tier('wholesale', percent: 20, fixed: 1, discount: 10),
          unitCost: 10,
          finalYield: 200);
      // (10 / 0.8 + 1) * 0.9 = 12.15
      expect(r.suggestedPrice, closeTo(12.15, 1e-9));
      expect(r.sellingPrice, closeTo(12.15, 1e-9));
      expect(r.batchRevenue, closeTo(2430, 1e-9));
      expect(r.batchProfit, closeTo(430, 1e-9));
      expect(r.overridden, isFalse);
    });

    test('three tiers are independent', () {
      final defaults = PriceTier.defaults();
      expect(defaults.keys.toSet(), {'retail', 'business', 'wholesale'});
      final prices = [
        for (final k in priceTierKeys)
          PricingEngine.price(
                  tier: defaults[k]!, unitCost: 10, finalYield: 100)
              .sellingPrice
      ];
      expect(prices[0] > prices[1] && prices[1] > prices[2], isTrue);
    });

    test('manual price overrides the suggestion', () {
      final r = PricingEngine.price(
          tier: tier('retail', percent: 40, manual: 20),
          unitCost: 10,
          finalYield: 10);
      expect(r.overridden, isTrue);
      expect(r.sellingPrice, 20);
      expect(r.suggestedPrice, closeTo(10 / 0.6, 1e-9));
      expect(r.marginPercent, closeTo(50, 1e-9));
      expect(r.batchProfit, closeTo(100, 1e-9));
    });

    test('validation: margin must be under 100%, no division by zero', () {
      expect(
          () => PricingEngine.price(
              tier: tier('r', percent: 100), unitCost: 10, finalYield: 1),
          throwsA(isA<AppException>()));
      expect(
          () => PricingEngine.price(
              tier: tier('r', percent: 20), unitCost: 10, finalYield: 0),
          throwsA(isA<AppException>()));
      expect(
          () => PricingEngine.price(
              tier: tier('r', percent: 20, discount: 100),
              unitCost: 10,
              finalYield: 1),
          throwsA(isA<AppException>()));
      // zero cost does not divide by zero
      final z = PricingEngine.price(
          tier: tier('r', percent: 20), unitCost: 0, finalYield: 1);
      expect(z.markupPercent, 0);
    });
  });

  group('Profit is measured against the real cost', () {
    // Real cost per piece 3.625; 0.5 of it is packaging switched off for pricing,
    // so the price is built from 3.125.
    const tier = PriceTier(
        key: 'retail', method: PriceMethod.margin, percent: 40);

    test('price uses the pricing cost, profit uses the real cost', () {
      final r = PricingEngine.price(
          tier: tier, unitCost: 3.625, priceBaseCost: 3.125, finalYield: 40);
      expect(r.suggestedPrice, closeTo(3.125 / 0.6, 1e-9)); // 5.2083
      expect(r.unitCost, 3.625);
      expect(r.grossProfit, closeTo(3.125 / 0.6 - 3.625, 1e-9)); // 1.5833
      // price - cost shown together must agree with the profit shown
      expect(r.sellingPrice - r.unitCost, closeTo(r.grossProfit, 1e-12));
      expect(r.marginPercent, closeTo((3.125 / 0.6 - 3.625) / (3.125 / 0.6) * 100, 1e-9));
      expect(r.batchProfit, closeTo(r.grossProfit * 40, 1e-9));
    });

    test('without a separate pricing cost nothing changes', () {
      final a = PricingEngine.price(tier: tier, unitCost: 10, finalYield: 1);
      final b = PricingEngine.price(
          tier: tier, unitCost: 10, priceBaseCost: 10, finalYield: 1);
      expect(a.sellingPrice, b.sellingPrice);
      expect(a.grossProfit, b.grossProfit);
    });

    test('end to end with excluded packaging', () {
      final ings = _map([_ing(1, 'Base', 1, AppUnit.piece, 100)]);
      final p = Product(
        name: 'Yogurt',
        expectedYield: 40,
        piecesPerPackage: 4,
        lines: const [RecipeLine(ingredientId: 1, quantity: 1, unit: AppUnit.piece)],
        packaging: const [
          PackagingItem(
              name: 'Bag',
              customUnitCost: 2,
              quantity: 1,
              basis: PackBasis.perPackage),
          PackagingItem(
              name: 'Label',
              customUnitCost: 0.5,
              quantity: 1,
              basis: PackBasis.perPiece,
              includeInPrice: false),
          PackagingItem(
              name: 'Box',
              customUnitCost: 5,
              quantity: 1,
              basis: PackBasis.perBatch),
        ],
      );
      final c = _calc(p, ings);
      final t = PricingEngine.price(
          tier: tier,
          unitCost: c.costPerPiece,
          priceBaseCost: c.pricingCostPerPiece,
          finalYield: c.finalYield);
      expect(c.costPerPiece, closeTo(145 / 40, 1e-12));
      expect(c.pricingCostPerPiece, closeTo(125 / 40, 1e-12));
      expect(t.sellingPrice, closeTo(125 / 40 / 0.6, 1e-9));
      expect(t.batchProfit, closeTo(t.sellingPrice * 40 - 145, 1e-9));
    });
  });
}
