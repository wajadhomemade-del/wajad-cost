import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wajad_cost/core/currency.dart';
import 'package:wajad_cost/core/errors.dart';
import 'package:wajad_cost/core/units.dart';
import 'package:wajad_cost/data/database.dart';
import 'package:wajad_cost/data/models.dart';
import 'package:wajad_cost/state/app_state.dart';

Ingredient _flour([String name = 'Flour']) => Ingredient(
      name: name,
      category: 'flour',
      purchaseQty: 25,
      purchaseUnit: AppUnit.kg,
      purchasePrice: 1250,
      currency: 'PHP',
      supplier: 'Mill',
    );

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dir;
  late String path;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('wajad_test');
    path = '${dir.path}/wajad.db';
  });

  tearDown(() => dir.deleteSync(recursive: true));

  group('10. Data persistence', () {
    test('everything survives closing and reopening the database', () async {
      var db = await AppDatabase.open(path);
      final ingId = await db.saveIngredient(_flour());
      final pid = await db.saveProduct(Product(
        name: 'Pita',
        category: 'pita',
        expectedYield: 50,
        unitWeightG: 80,
        piecesPerPackage: 5,
        labor: 30,
        notes: 'Proof 1h',
        lines: [
          RecipeLine(ingredientId: ingId, quantity: 1000, unit: AppUnit.g)
        ],
        packaging: const [
          PackagingItem(
              name: 'Bag',
              customUnitCost: 2,
              quantity: 1,
              basis: PackBasis.perPackage,
              includeInPrice: false)
        ],
        tiers: {
          ...PriceTier.defaults(),
          'retail': const PriceTier(
              key: 'retail',
              method: PriceMethod.markup,
              percent: 55,
              manualPrice: 9.5),
        },
      ));
      await db.saveRate(RateSource.parallel, 'SDG',
          RateEntry(perUsd: 3500, updatedAt: DateTime(2026, 11, 1), origin: 'manual'));
      await db.setSetting('language', 'ar');
      await db.close();

      db = await AppDatabase.open(path);
      final ings = await db.getIngredients();
      expect(ings.single.name, 'Flour');
      expect(ings.single.supplier, 'Mill');
      expect(ings.single.pricePer(AppUnit.kg), closeTo(50, 1e-9));

      final p = (await db.getProducts()).single;
      expect(p.id, pid);
      expect(p.expectedYield, 50);
      expect(p.unitWeightG, 80);
      expect(p.piecesPerPackage, 5);
      expect(p.lines.single.quantity, 1000);
      expect(p.packaging.single.includeInPrice, isFalse);
      expect(p.tier('retail').method, PriceMethod.markup);
      expect(p.tier('retail').manualPrice, 9.5);
      expect(p.tier('wholesale').percent, 20);

      final rates = await db.getRates();
      expect(rates[RateSource.parallel]!['SDG']!.perUsd, 3500);
      expect((await db.getSettings())['language'], 'ar');
      await db.close();
    });

    test('saved batches keep their numbers when rates change later', () async {
      final db = await AppDatabase.open(path);
      await db.saveRate(RateSource.global, 'PHP',
          RateEntry(perUsd: 56, updatedAt: DateTime(2026, 1, 1), origin: 'manual'));
      await db.saveBatch(BatchRecord(
        productName: 'Pita',
        createdAt: DateTime(2026, 1, 1),
        currency: 'PHP',
        finalYield: 110,
        totalCost: 1600,
        unitCost: 1600 / 110,
        snapshot: {
          'rates': {'PHP': {'per_usd': 56, 'source': 'global'}}
        },
      ));
      // The rate changes afterwards.
      await db.saveRate(RateSource.global, 'PHP',
          RateEntry(perUsd: 60, updatedAt: DateTime(2026, 6, 1), origin: 'manual'));

      final b = (await db.getBatches()).single;
      expect(b.totalCost, 1600);
      expect(b.unitCost, closeTo(14.545454545, 1e-8));
      expect(b.snapshot['rates']['PHP']['per_usd'], 56);
      await db.close();
    });

    test('batch history survives deleting the product', () async {
      final db = await AppDatabase.open(path);
      final i = await db.saveIngredient(_flour());
      final pid = await db.saveProduct(Product(
          name: 'X',
          expectedYield: 1,
          lines: [RecipeLine(ingredientId: i, quantity: 1, unit: AppUnit.kg)]));
      await db.saveBatch(BatchRecord(
          productId: pid,
          productName: 'X',
          createdAt: DateTime.now(),
          currency: 'PHP',
          finalYield: 1,
          totalCost: 50,
          unitCost: 50,
          snapshot: {}));
      await db.deleteProduct(pid);
      expect(await db.getProducts(), isEmpty);
      expect((await db.getBatches()).length, 1);
      await db.close();
    });
  });

  group('Data rules', () {
    test('duplicate ingredient names are refused (case-insensitive)', () async {
      final db = await AppDatabase.open(path);
      await db.saveIngredient(_flour('Sugar'));
      expect(() => db.saveIngredient(_flour('sugar')),
          throwsA(isA<AppException>()));
      await db.close();
    });

    test('an ingredient used in a recipe cannot be deleted', () async {
      final db = await AppDatabase.open(path);
      final i = await db.saveIngredient(_flour());
      await db.saveProduct(Product(
          name: 'X',
          expectedYield: 1,
          lines: [RecipeLine(ingredientId: i, quantity: 1, unit: AppUnit.kg)]));
      expect(() => db.deleteIngredient(i), throwsA(isA<AppException>()));
      expect((await db.getIngredients()).length, 1);
      await db.close();
    });

    test('editing a product replaces its lines without duplicating', () async {
      final db = await AppDatabase.open(path);
      final i = await db.saveIngredient(_flour());
      final line = RecipeLine(ingredientId: i, quantity: 1, unit: AppUnit.kg);
      final id = await db.saveProduct(
          Product(name: 'X', expectedYield: 1, lines: [line, line]));
      await db.saveProduct(Product(
          id: id, name: 'X', expectedYield: 2, lines: [line]));
      final p = (await db.getProducts()).single;
      expect(p.lines.length, 1);
      expect(p.expectedYield, 2);
      await db.close();
    });

    test('duplicating a product leaves the original unchanged', () async {
      final db = await AppDatabase.open(path);
      final state = AppState(db);
      await state.load();
      final i = await state.saveIngredient(_flour());
      final id = await state.saveProduct(Product(
          name: 'Pita',
          expectedYield: 50,
          lines: [RecipeLine(ingredientId: i, quantity: 1, unit: AppUnit.kg)]));
      await state.duplicateProduct(state.productById(id)!, 'copy');
      expect(state.products.length, 2);
      final copy = state.products.firstWhere((p) => p.id != id);
      expect(copy.name, 'Pita (copy)');
      // change the copy only
      await state.saveProduct(Product(
          id: copy.id,
          name: copy.name,
          expectedYield: 99,
          lines: [RecipeLine(ingredientId: i, quantity: 5, unit: AppUnit.kg)]));
      final original = state.productById(id)!;
      expect(original.expectedYield, 50);
      expect(original.lines.single.quantity, 1);
      await db.close();
    });
  });

  group('Backup and restore', () {
    test('export then restore into a fresh database', () async {
      final a = await AppDatabase.open(path);
      final i = await a.saveIngredient(_flour());
      await a.saveProduct(Product(
          name: 'Pita',
          expectedYield: 50,
          lines: [RecipeLine(ingredientId: i, quantity: 1, unit: AppUnit.kg)]));
      await a.setSetting('primary_currency', 'SAR');
      final backup = await a.exportAll();
      await a.close();

      final b = await AppDatabase.open('${dir.path}/other.db');
      await b.importAll(backup);
      expect((await b.getIngredients()).single.name, 'Flour');
      expect((await b.getProducts()).single.lines.length, 1);
      expect((await b.getSettings())['primary_currency'], 'SAR');
      await b.close();
    });

    test('an invalid backup is rejected and existing data is kept', () async {
      final db = await AppDatabase.open(path);
      await db.saveIngredient(_flour());
      expect(() => db.importAll({'format': 'nope'}),
          throwsA(isA<AppException>()));
      expect(
          () => db.importAll({
                'format': kBackupFormat,
                'version': 1,
                'tables': {
                  'ingredients': [
                    {'bogus_column': 1}
                  ]
                }
              }),
          throwsA(isA<AppException>()));
      expect((await db.getIngredients()).length, 1);
      await db.close();
    });
  });

  group('AppState', () {
    test('settings and exchange rates persist and drive conversion', () async {
      var db = await AppDatabase.open(path);
      var state = AppState(db);
      await state.load();
      await state.setLanguage('ar');
      await state.setPrimaryCurrency('SDG');
      await state.saveRate(RateSource.official, 'SDG', 600);
      await state.saveRate(RateSource.parallel, 'SDG', 3500);
      await state.setActiveSource('SDG', RateSource.parallel);
      await db.close();

      db = await AppDatabase.open(path);
      state = AppState(db);
      await state.load();
      expect(state.language, 'ar');
      expect(state.primaryCurrency, 'SDG');
      expect(state.sourceFor('SDG'), RateSource.parallel);
      expect(state.converter.convert(1, 'USD', 'SDG'), 3500);
      await state.setActiveSource('SDG', RateSource.official);
      expect(state.converter.convert(1, 'USD', 'SDG'), 600);
      await db.close();
    });

    test('invalid rates are refused', () async {
      final db = await AppDatabase.open(path);
      final state = AppState(db);
      await state.load();
      for (final bad in [0.0, -3.0, double.nan, double.infinity]) {
        expect(() => state.saveRate(RateSource.global, 'PHP', bad),
            throwsA(isA<AppException>()));
      }
      expect(state.activeRate('PHP'), isNull); // nothing was invented
      await db.close();
    });

    test('costFor uses the active rates', () async {
      final db = await AppDatabase.open(path);
      final state = AppState(db);
      await state.load();
      await state.saveRate(RateSource.global, 'PHP', 56);
      final i = await state.saveIngredient(Ingredient(
          name: 'Imported',
          category: 'other',
          purchaseQty: 1,
          purchaseUnit: AppUnit.kg,
          purchasePrice: 10,
          currency: 'USD'));
      final pid = await state.saveProduct(Product(
          name: 'P',
          expectedYield: 10,
          lines: [RecipeLine(ingredientId: i, quantity: 1, unit: AppUnit.kg)]));
      final r = state.costFor(state.productById(pid)!, currency: 'PHP');
      expect(r.totalBatchCost, closeTo(560, 1e-9));
      expect(r.costPerPiece, closeTo(56, 1e-9));
      await db.close();
    });
  });
}
