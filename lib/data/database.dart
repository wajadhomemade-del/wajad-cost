import 'package:sqflite/sqflite.dart';

import '../core/currency.dart';
import '../core/errors.dart';
import 'models.dart';

const int kSchemaVersion = 1;
const String kBackupFormat = 'wajad_cost_backup';

/// Tables in dependency order (parents first). Used for backup/restore.
const List<String> _tables = [
  'settings',
  'exchange_rates',
  'ingredients',
  'products',
  'recipe_lines',
  'packaging_items',
  'price_tiers',
  'batches',
];

class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  /// Opens (or creates) the database at [path]. Upgrades must only add or
  /// migrate; they must never delete user data.
  static Future<AppDatabase> open(String path) async {
    final db = await openDatabase(
      path,
      version: kSchemaVersion,
      onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
      onCreate: (d, v) => _create(d),
      onUpgrade: (d, oldV, newV) async {
        // Future migrations go here, e.g. `if (oldV < 2) { ALTER TABLE ... }`.
      },
    );
    return AppDatabase._(db);
  }

  Future<void> close() => db.close();

  static Future<void> _create(Database d) async {
    await d.execute('''
      CREATE TABLE ingredients(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        purchase_qty REAL NOT NULL,
        purchase_unit TEXT NOT NULL,
        purchase_price REAL NOT NULL,
        currency TEXT NOT NULL,
        supplier TEXT,
        notes TEXT,
        density REAL,
        updated_at TEXT NOT NULL
      )''');
    await d.execute('''
      CREATE TABLE products(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        recipe_name TEXT,
        expected_yield REAL NOT NULL,
        unit_weight_g REAL,
        pieces_per_package INTEGER NOT NULL DEFAULT 1,
        gas_electricity REAL NOT NULL DEFAULT 0,
        labor REAL NOT NULL DEFAULT 0,
        other_expenses REAL NOT NULL DEFAULT 0,
        expenses_currency TEXT NOT NULL,
        notes TEXT,
        updated_at TEXT NOT NULL
      )''');
    await d.execute('''
      CREATE TABLE recipe_lines(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
        ingredient_id INTEGER NOT NULL REFERENCES ingredients(id) ON DELETE RESTRICT,
        quantity REAL NOT NULL,
        unit TEXT NOT NULL,
        position INTEGER NOT NULL DEFAULT 0
      )''');
    await d.execute('''
      CREATE TABLE packaging_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        ingredient_id INTEGER REFERENCES ingredients(id) ON DELETE RESTRICT,
        custom_unit_cost REAL NOT NULL DEFAULT 0,
        custom_currency TEXT NOT NULL,
        quantity REAL NOT NULL,
        basis TEXT NOT NULL,
        include_in_price INTEGER NOT NULL DEFAULT 1,
        position INTEGER NOT NULL DEFAULT 0
      )''');
    await d.execute('''
      CREATE TABLE price_tiers(
        product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
        tier TEXT NOT NULL,
        method TEXT NOT NULL,
        percent REAL NOT NULL,
        fixed_profit REAL NOT NULL DEFAULT 0,
        discount_percent REAL NOT NULL DEFAULT 0,
        min_order_qty REAL NOT NULL DEFAULT 1,
        manual_price REAL,
        PRIMARY KEY(product_id, tier)
      )''');
    // No foreign key on product_id: history survives product deletion.
    await d.execute('''
      CREATE TABLE batches(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER,
        product_name TEXT NOT NULL,
        created_at TEXT NOT NULL,
        currency TEXT NOT NULL,
        final_yield REAL NOT NULL,
        total_cost REAL NOT NULL,
        unit_cost REAL NOT NULL,
        snapshot TEXT NOT NULL
      )''');
    await d.execute('''
      CREATE TABLE exchange_rates(
        source TEXT NOT NULL,
        currency TEXT NOT NULL,
        per_usd REAL NOT NULL,
        updated_at TEXT NOT NULL,
        origin TEXT NOT NULL,
        PRIMARY KEY(source, currency)
      )''');
    await d.execute('''
      CREATE TABLE settings(
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )''');
    await d.execute('CREATE INDEX idx_lines_product ON recipe_lines(product_id)');
    await d.execute('CREATE INDEX idx_pack_product ON packaging_items(product_id)');
    await d.execute('CREATE INDEX idx_batches_product ON batches(product_id)');
  }

  // ---------------------------------------------------------------- ingredients

  Future<List<Ingredient>> getIngredients() async {
    final rows = await db.query('ingredients', orderBy: 'name COLLATE NOCASE');
    return rows.map(Ingredient.fromMap).toList();
  }

  Future<int> saveIngredient(Ingredient i) async {
    final dup = await db.query(
      'ingredients',
      columns: ['id'],
      where: 'name COLLATE NOCASE = ? AND id != ?',
      whereArgs: [i.name.trim(), i.id ?? -1],
    );
    if (dup.isNotEmpty) throw const AppException('err_duplicate_name');
    if (i.id == null) return db.insert('ingredients', i.toMap());
    await db.update('ingredients', i.toMap(), where: 'id = ?', whereArgs: [i.id]);
    return i.id!;
  }

  Future<int> ingredientUsage(int id) async {
    final a = Sqflite.firstIntValue(await db.rawQuery(
            'SELECT COUNT(*) FROM recipe_lines WHERE ingredient_id = ?', [id])) ??
        0;
    final b = Sqflite.firstIntValue(await db.rawQuery(
            'SELECT COUNT(*) FROM packaging_items WHERE ingredient_id = ?',
            [id])) ??
        0;
    return a + b;
  }

  Future<void> deleteIngredient(int id) async {
    final used = await ingredientUsage(id);
    if (used > 0) {
      throw AppException('err_ingredient_in_use', {'count': '$used'});
    }
    await db.delete('ingredients', where: 'id = ?', whereArgs: [id]);
  }

  // ------------------------------------------------------------------- products

  Future<List<Product>> getProducts() async {
    final pr = await db.query('products', orderBy: 'name COLLATE NOCASE');
    final lr = await db.query('recipe_lines', orderBy: 'product_id, position');
    final kr = await db.query('packaging_items', orderBy: 'product_id, position');
    final tr = await db.query('price_tiers');

    final lines = <int, List<RecipeLine>>{};
    for (final m in lr) {
      lines.putIfAbsent(m['product_id'] as int, () => []).add(RecipeLine.fromMap(m));
    }
    final pack = <int, List<PackagingItem>>{};
    for (final m in kr) {
      pack
          .putIfAbsent(m['product_id'] as int, () => [])
          .add(PackagingItem.fromMap(m));
    }
    final tiers = <int, Map<String, PriceTier>>{};
    for (final m in tr) {
      final t = PriceTier.fromMap(m);
      tiers.putIfAbsent(m['product_id'] as int, () => {})[t.key] = t;
    }
    return [
      for (final m in pr)
        Product.fromMap(
          m,
          lines[m['id'] as int] ?? [],
          pack[m['id'] as int] ?? [],
          tiers[m['id'] as int] ?? {},
        )
    ];
  }

  /// Saves a product with its recipe, packaging and price settings in one
  /// transaction. Returns the product id.
  Future<int> saveProduct(Product p) {
    return db.transaction((txn) async {
      final dup = await txn.query(
        'products',
        columns: ['id'],
        where: 'name COLLATE NOCASE = ? AND id != ?',
        whereArgs: [p.name.trim(), p.id ?? -1],
      );
      if (dup.isNotEmpty) throw const AppException('err_duplicate_name');

      int id;
      if (p.id == null) {
        id = await txn.insert('products', p.toMap());
      } else {
        id = p.id!;
        await txn.update('products', p.toMap(), where: 'id = ?', whereArgs: [id]);
        await txn.delete('recipe_lines', where: 'product_id = ?', whereArgs: [id]);
        await txn
            .delete('packaging_items', where: 'product_id = ?', whereArgs: [id]);
        await txn.delete('price_tiers', where: 'product_id = ?', whereArgs: [id]);
      }
      for (var i = 0; i < p.lines.length; i++) {
        await txn.insert('recipe_lines', p.lines[i].toMap(id, i));
      }
      for (var i = 0; i < p.packaging.length; i++) {
        await txn.insert('packaging_items', p.packaging[i].toMap(id, i));
      }
      for (final t in p.tiers.values) {
        await txn.insert('price_tiers', t.toMap(id));
      }
      return id;
    });
  }

  Future<void> saveTiers(int productId, Map<String, PriceTier> tiers) async {
    final batch = db.batch();
    for (final t in tiers.values) {
      batch.insert('price_tiers', t.toMap(productId),
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<void> deleteProduct(int id) async {
    await db.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  // -------------------------------------------------------------------- batches

  Future<int> saveBatch(BatchRecord b) => db.insert('batches', b.toMap());

  Future<List<BatchRecord>> getBatches({int? limit}) async {
    final rows =
        await db.query('batches', orderBy: 'created_at DESC', limit: limit);
    return rows.map(BatchRecord.fromMap).toList();
  }

  Future<void> deleteBatch(int id) async {
    await db.delete('batches', where: 'id = ?', whereArgs: [id]);
  }

  // ---------------------------------------------------------------------- rates

  Future<Map<RateSource, Map<String, RateEntry>>> getRates() async {
    final out = <RateSource, Map<String, RateEntry>>{
      for (final s in RateSource.values) s: {}
    };
    final rows = await db.query('exchange_rates');
    for (final m in rows) {
      final src = RateSource.parse(m['source'] as String?);
      out[src]![m['currency'] as String] = RateEntry(
        perUsd: (m['per_usd'] as num).toDouble(),
        updatedAt: DateTime.tryParse(m['updated_at'] as String) ?? DateTime.now(),
        origin: (m['origin'] as String?) ?? 'manual',
      );
    }
    return out;
  }

  Future<void> saveRate(RateSource s, String code, RateEntry e) async {
    await db.insert(
      'exchange_rates',
      {
        'source': s.name,
        'currency': code,
        'per_usd': e.perUsd,
        'updated_at': e.updatedAt.toIso8601String(),
        'origin': e.origin,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ------------------------------------------------------------------- settings

  Future<Map<String, String>> getSettings() async {
    final rows = await db.query('settings');
    return {for (final m in rows) m['key'] as String: m['value'] as String};
  }

  Future<void> setSetting(String key, String value) async {
    await db.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ------------------------------------------------------------ backup/restore

  /// Everything the user has entered, as plain JSON-compatible data.
  Future<Map<String, dynamic>> exportAll() async {
    final tables = <String, dynamic>{};
    for (final t in _tables) {
      tables[t] = await db.query(t);
    }
    return {
      'format': kBackupFormat,
      'version': kSchemaVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'tables': tables,
    };
  }

  /// Replaces all data with a backup. It runs in one transaction, so an
  /// invalid file leaves the existing data untouched.
  Future<void> importAll(Map<String, dynamic> data) async {
    if (data['format'] != kBackupFormat) {
      throw const AppException('err_backup_invalid');
    }
    final version = data['version'];
    if (version is! int || version > kSchemaVersion) {
      throw const AppException('err_backup_invalid');
    }
    final tables = data['tables'];
    if (tables is! Map) throw const AppException('err_backup_invalid');

    try {
      await db.transaction((txn) async {
        for (final t in _tables.reversed) {
          await txn.delete(t);
        }
        for (final t in _tables) {
          final rows = tables[t];
          if (rows is! List) continue;
          for (final r in rows) {
            if (r is! Map) throw const AppException('err_backup_invalid');
            await txn.insert(t, Map<String, Object?>.from(r));
          }
        }
      });
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException('err_backup_invalid');
    }
  }
}
