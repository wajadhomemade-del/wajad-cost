import 'package:flutter/material.dart';

import '../core/calc.dart';
import '../core/currency.dart';
import '../core/errors.dart';
import '../data/database.dart';
import '../data/models.dart';
import '../services/exchange_service.dart';

class AppState extends ChangeNotifier {
  AppState(this.db, {ExchangeService? exchange})
      : _exchange = exchange ?? ExchangeService();

  final AppDatabase db;
  final ExchangeService _exchange;

  bool loaded = false;
  String language = 'en';
  ThemeMode themeMode = ThemeMode.system;
  String primaryCurrency = 'PHP';
  final Map<String, RateSource> _activeSource = {};
  Map<RateSource, Map<String, RateEntry>> rates = {
    for (final s in RateSource.values) s: {}
  };
  DateTime? lastFetch;
  List<Ingredient> ingredients = [];
  List<Product> products = [];

  Locale get locale => Locale(language);

  Future<void> load() async {
    final s = await db.getSettings();
    language = s['language'] == 'ar' ? 'ar' : 'en';
    themeMode = switch (s['theme']) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final pc = s['primary_currency'];
    if (pc != null && supportedCurrencies.any((c) => c.code == pc)) {
      primaryCurrency = pc;
    }
    _activeSource.clear();
    for (final c in supportedCurrencies) {
      final v = s['source_${c.code}'];
      if (v != null) _activeSource[c.code] = RateSource.parse(v);
    }
    lastFetch = DateTime.tryParse(s['rates_last_fetch'] ?? '');
    rates = await db.getRates();
    ingredients = await db.getIngredients();
    products = await db.getProducts();
    loaded = true;
    notifyListeners();
  }

  // ------------------------------------------------------------------ settings

  Future<void> setLanguage(String code) async {
    language = code == 'ar' ? 'ar' : 'en';
    await db.setSetting('language', language);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode m) async {
    themeMode = m;
    await db.setSetting('theme', m.name);
    notifyListeners();
  }

  Future<void> setPrimaryCurrency(String code) async {
    primaryCurrency = code;
    await db.setSetting('primary_currency', code);
    notifyListeners();
  }

  // ----------------------------------------------------------------- currency

  RateSource sourceFor(String code) => _activeSource[code] ?? RateSource.global;

  Future<void> setActiveSource(String code, RateSource s) async {
    _activeSource[code] = s;
    await db.setSetting('source_$code', s.name);
    notifyListeners();
  }

  RateEntry? rateEntry(RateSource s, String code) => rates[s]?[code];

  RateEntry? activeRate(String code) => rateEntry(sourceFor(code), code);

  /// The converter for the rates the user chose to calculate with.
  CurrencyConverter get converter {
    final m = <String, double>{};
    for (final c in supportedCurrencies) {
      if (c.code == 'USD') continue;
      final e = activeRate(c.code);
      if (e != null) m[c.code] = e.perUsd;
    }
    return CurrencyConverter(m);
  }

  Future<void> saveRate(RateSource s, String code, double perUsd) async {
    if (code == 'USD') return;
    if (!perUsd.isFinite || perUsd <= 0) {
      throw const AppException('err_rate_invalid');
    }
    final e = RateEntry(
        perUsd: perUsd, updatedAt: DateTime.now(), origin: 'manual');
    await db.saveRate(s, code, e);
    rates[s]![code] = e;
    notifyListeners();
  }

  /// Fetches the global reference rate. On failure an [AppException] is
  /// thrown and the saved rates stay as they were.
  Future<int> fetchGlobalRates() async {
    final res = await _exchange.fetch();
    final stamp = res.providerTime ?? DateTime.now();
    for (final entry in res.perUsd.entries) {
      final e = RateEntry(perUsd: entry.value, updatedAt: stamp, origin: 'fetched');
      await db.saveRate(RateSource.global, entry.key, e);
      rates[RateSource.global]![entry.key] = e;
    }
    lastFetch = DateTime.now();
    await db.setSetting('rates_last_fetch', lastFetch!.toIso8601String());
    notifyListeners();
    return res.perUsd.length;
  }

  // -------------------------------------------------------------- ingredients

  Map<int, Ingredient> get ingredientMap => {
        for (final i in ingredients)
          if (i.id != null) i.id!: i
      };

  Future<void> _reloadCatalog() async {
    ingredients = await db.getIngredients();
    products = await db.getProducts();
    notifyListeners();
  }

  Future<int> saveIngredient(Ingredient i) async {
    final id = await db.saveIngredient(i);
    await _reloadCatalog();
    return id;
  }

  Future<void> duplicateIngredient(Ingredient i, String suffix) async {
    final name = _uniqueName(i.name, suffix, ingredients.map((e) => e.name));
    await db.saveIngredient(i.copyAs(name: name));
    await _reloadCatalog();
  }

  Future<void> deleteIngredient(int id) async {
    await db.deleteIngredient(id);
    await _reloadCatalog();
  }

  // ----------------------------------------------------------------- products

  Product? productById(int? id) {
    if (id == null) return null;
    for (final p in products) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<int> saveProduct(Product p) async {
    final id = await db.saveProduct(p);
    await _reloadCatalog();
    return id;
  }

  Future<void> duplicateProduct(Product p, String suffix) async {
    final name = _uniqueName(p.name, suffix, products.map((e) => e.name));
    await db.saveProduct(p.duplicate(name));
    await _reloadCatalog();
  }

  Future<void> deleteProduct(int id) async {
    await db.deleteProduct(id);
    await _reloadCatalog();
  }

  Future<void> saveTiers(int productId, Map<String, PriceTier> tiers) async {
    await db.saveTiers(productId, tiers);
    products = await db.getProducts();
    notifyListeners();
  }

  String _uniqueName(String base, String suffix, Iterable<String> existing) {
    final taken = existing.map((e) => e.toLowerCase()).toSet();
    var candidate = '$base ($suffix)';
    var n = 2;
    while (taken.contains(candidate.toLowerCase())) {
      candidate = '$base ($suffix $n)';
      n++;
    }
    return candidate;
  }

  // -------------------------------------------------------------- calculation

  /// Cost of a product in [currency] (defaults to the primary currency).
  CostResult costFor(Product p, {YieldInput? yieldInput, String? currency}) {
    return CostEngine.calculate(
      product: p,
      ingredients: ingredientMap,
      converter: converter,
      currency: currency ?? primaryCurrency,
      yieldInput: yieldInput ?? YieldInput(YieldMode.actualYield, p.expectedYield),
    );
  }

  /// The rates in use right now, for storing alongside a saved calculation.
  Map<String, dynamic> ratesSnapshot() {
    final out = <String, dynamic>{};
    for (final c in supportedCurrencies) {
      if (c.code == 'USD') continue;
      final e = activeRate(c.code);
      if (e == null) continue;
      out[c.code] = {
        'per_usd': e.perUsd,
        'source': sourceFor(c.code).name,
        'updated_at': e.updatedAt.toIso8601String(),
      };
    }
    return out;
  }

  Future<void> saveBatch(BatchRecord b) async {
    await db.saveBatch(b);
    notifyListeners();
  }

  Future<List<BatchRecord>> batches() => db.getBatches();

  Future<void> deleteBatch(int id) async {
    await db.deleteBatch(id);
    notifyListeners();
  }

  // ------------------------------------------------------------------- backup

  Future<Map<String, dynamic>> exportBackup() => db.exportAll();

  Future<void> restoreBackup(Map<String, dynamic> data) async {
    await db.importAll(data);
    await load();
  }
}
