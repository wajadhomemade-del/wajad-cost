import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../core/calc.dart';
import '../core/errors.dart';
import '../core/format.dart';
import '../core/units.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';

enum ReportType { productCost, ingredientPrice, productionBatch, profitability, sellingPrice }

extension ReportTypeX on ReportType {
  String get titleKey => 'report_$name';
  String get fileStem {
    switch (this) {
      case ReportType.productCost:
        return 'product_cost';
      case ReportType.ingredientPrice:
        return 'ingredient_prices';
      case ReportType.productionBatch:
        return 'production_batches';
      case ReportType.profitability:
        return 'profitability';
      case ReportType.sellingPrice:
        return 'selling_prices';
    }
  }
}

class ReportData {
  ReportData({
    required this.title,
    required this.meta,
    required this.headers,
    required this.rows,
    this.notes = const [],
  });

  final String title;

  /// Lines such as the generation date, currency and exchange rates.
  final List<String> meta;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> notes;

  /// CSV with a UTF-8 BOM so Excel opens Arabic text correctly.
  String toCsv() {
    String esc(String v) {
      final clean = v.replaceAll('‎', '');
      if (clean.contains(',') ||
          clean.contains('"') ||
          clean.contains('\n') ||
          clean.contains('\r')) {
        return '"${clean.replaceAll('"', '""')}"';
      }
      return clean;
    }

    final b = StringBuffer('﻿');
    b.writeln(esc(title));
    for (final m in meta) {
      b.writeln(esc(m));
    }
    b.writeln();
    b.writeln(headers.map(esc).join(','));
    for (final r in rows) {
      b.writeln(r.map(esc).join(','));
    }
    for (final n in notes) {
      b.writeln(esc(n));
    }
    return b.toString();
  }

  /// [fontCss] holds the @font-face rules from [ReportFonts]. The page uses
  /// the family "WajadText", so Latin text uses Noto Sans and Arabic text uses
  /// Noto Sans Arabic. Shaping (letter joining) and right-to-left layout are
  /// done by the platform web engine, not by this code.
  String toHtml({required bool rtl, String fontCss = ''}) {
    const esc = HtmlEscape();
    // <bdi> isolates each value, so an English product name or a number inside
    // an Arabic page (or the reverse) keeps its own reading order.
    String v(String text) => '<bdi>${esc.convert(text)}</bdi>';
    final align = rtl ? 'right' : 'left';
    final b = StringBuffer();
    b.write('<!DOCTYPE html><html dir="${rtl ? 'rtl' : 'ltr'}" lang="${rtl ? 'ar' : 'en'}">');
    b.write('<head><meta charset="utf-8"><style>');
    b.write(fontCss);
    b.write(
        'html,body{font-family:"WajadText",sans-serif}'
        'body{color:#2b2118;margin:0;padding:8px;'
        '-webkit-print-color-adjust:exact;print-color-adjust:exact}'
        'h1{font-size:20px;margin:0 0 4px;text-align:$align}'
        'p.meta{font-size:11px;color:#6b5a4a;margin:2px 0;text-align:$align}'
        'table{border-collapse:collapse;width:100%;margin-top:12px;font-size:11px}'
        'thead{display:table-header-group}'
        'tr{page-break-inside:avoid}'
        'th{background:#8a5a2b;color:#fff;padding:6px;text-align:$align}'
        'td{padding:5px 6px;border-bottom:1px solid #e3d8cb;text-align:$align}'
        'tr:nth-child(even) td{background:#faf5ee}'
        'p.note{font-size:10px;color:#6b5a4a;margin-top:8px;text-align:$align}'
        '</style></head><body>');
    b.write('<h1>${v(title)}</h1>');
    for (final m in meta) {
      b.write('<p class="meta">${v(m)}</p>');
    }
    b.write('<table><thead><tr>');
    for (final h in headers) {
      b.write('<th>${v(h)}</th>');
    }
    b.write('</tr></thead><tbody>');
    for (final r in rows) {
      b.write('<tr>');
      for (final c in r) {
        b.write('<td>${v(c)}</td>');
      }
      b.write('</tr>');
    }
    b.write('</tbody></table>');
    for (final n in notes) {
      b.write('<p class="note">${v(n)}</p>');
    }
    b.write('</body></html>');
    return b.toString();
  }

  /// Renders the report to PDF with the platform web engine (offline). The
  /// bundled Noto fonts are embedded in the page, so the result does not
  /// depend on which fonts the phone has.
  Future<List<int>> toPdf({required bool rtl}) async {
    final css = await ReportFonts.css();
    return Printing.convertHtml(
      html: toHtml(rtl: rtl, fontCss: css),
      format: PdfPageFormat.a4.landscape,
    );
  }
}

/// Builds the @font-face rules for the fonts bundled in assets/fonts.
class ReportFonts {
  static const String latinRegular = 'assets/fonts/NotoSans-Regular.ttf';
  static const String latinBold = 'assets/fonts/NotoSans-Bold.ttf';
  static const String arabicRegular = 'assets/fonts/NotoSansArabic-Regular.ttf';
  static const String arabicBold = 'assets/fonts/NotoSansArabic-Bold.ttf';

  /// Characters that must use the Arabic font. Everything else uses the Latin
  /// font, which also carries digits, punctuation and the peso sign.
  static const String arabicRange =
      'U+0600-06FF,U+0750-077F,U+08A0-08FF,U+FB50-FDFF,U+FE70-FEFF';

  static String? _cached;

  /// Pure function (no file access) so it can be unit tested.
  static String buildCss({
    required List<int> latinRegularBytes,
    required List<int> latinBoldBytes,
    required List<int> arabicRegularBytes,
    required List<int> arabicBoldBytes,
  }) {
    String face(List<int> bytes, int weight, {bool arabic = false}) =>
        '@font-face{font-family:"WajadText";font-weight:$weight;'
        'font-style:normal;'
        '${arabic ? 'unicode-range:$arabicRange;' : ''}'
        'src:url(data:font/ttf;base64,${base64Encode(bytes)}) format("truetype");}';
    // The Arabic faces come last so they win for Arabic characters.
    return face(latinRegularBytes, 400) +
        face(latinBoldBytes, 700) +
        face(arabicRegularBytes, 400, arabic: true) +
        face(arabicBoldBytes, 700, arabic: true);
  }

  static Future<List<int>> _load(AssetBundle bundle, String path) async {
    final d = await bundle.load(path);
    return d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
  }

  /// Loads the bundled fonts once. If an asset is missing the report still
  /// renders, using the device's own fonts.
  static Future<String> css({AssetBundle? bundle}) async {
    if (_cached != null) return _cached!;
    try {
      final b = bundle ?? rootBundle;
      final css = buildCss(
        latinRegularBytes: await _load(b, latinRegular),
        latinBoldBytes: await _load(b, latinBold),
        arabicRegularBytes: await _load(b, arabicRegular),
        arabicBoldBytes: await _load(b, arabicBold),
      );
      _cached = css;
      return css;
    } catch (_) {
      return '';
    }
  }
}

class ReportBuilder {
  ReportBuilder(this.app, this.s);

  final AppState app;
  final S s;

  List<String> _meta() {
    final cur = app.primaryCurrency;
    final lines = <String>[
      '${s.t('generated_on')}: ${fmtDate(DateTime.now())}',
      '${s.t('primary_currency')}: $cur',
    ];
    final conv = app.converter;
    final used = <String>[];
    for (final info in _currenciesForRates()) {
      if (info == 'USD') continue;
      final e = app.activeRate(info);
      if (e == null) continue;
      final src = app.sourceFor(info);
      var label = s.t(src.labelKey);
      if (src.name == 'parallel') label = '$label – ${s.t('unofficial_manual')}';
      used.add('1 USD = ${fmtRate(e.perUsd)} $info ($label, ${fmtDate(e.updatedAt)})');
    }
    if (used.isNotEmpty) {
      lines.add('${s.t('exchange_rates')}: ${used.join(' | ')}');
    } else if (!conv.has(cur)) {
      lines.add(s.t('no_rates_set'));
    }
    return lines;
  }

  Iterable<String> _currenciesForRates() sync* {
    final seen = <String>{};
    for (final i in app.ingredients) {
      if (seen.add(i.currency)) yield i.currency;
    }
    for (final p in app.products) {
      if (seen.add(p.expensesCurrency)) yield p.expensesCurrency;
      for (final k in p.packaging) {
        if (seen.add(k.customCurrency)) yield k.customCurrency;
      }
    }
    if (seen.add(app.primaryCurrency)) yield app.primaryCurrency;
  }

  Future<ReportData> build(ReportType t) async {
    switch (t) {
      case ReportType.productCost:
        return _productCost();
      case ReportType.ingredientPrice:
        return _ingredientPrice();
      case ReportType.productionBatch:
        return _productionBatch();
      case ReportType.profitability:
        return _profitability();
      case ReportType.sellingPrice:
        return _sellingPrice();
    }
  }

  String _unavailable() => '—';

  ReportData _productCost() {
    final cur = app.primaryCurrency;
    var skipped = false;
    final rows = <List<String>>[];
    for (final p in app.products) {
      try {
        final r = app.costFor(p);
        rows.add([
          p.name,
          s.t('pcat_${p.category}'),
          fmtQty(p.expectedYield),
          csvOrFmt(r.ingredientCost),
          csvOrFmt(r.packagingCost),
          csvOrFmt(r.gasElectricity + r.labor + r.otherExpenses),
          csvOrFmt(r.totalBatchCost),
          csvOrFmt(r.costPerPiece),
        ]);
      } on AppException {
        skipped = true;
        rows.add([p.name, s.t('pcat_${p.category}'), fmtQty(p.expectedYield),
          _unavailable(), _unavailable(), _unavailable(), _unavailable(), _unavailable()]);
      }
    }
    return ReportData(
      title: s.t('report_productCost'),
      meta: _meta(),
      headers: [
        s.t('product'),
        s.t('category'),
        s.t('expected_yield'),
        '${s.t('ingredient_cost')} ($cur)',
        '${s.t('packaging_cost')} ($cur)',
        '${s.t('other_expenses_total')} ($cur)',
        '${s.t('total_batch_cost')} ($cur)',
        '${s.t('cost_per_piece')} ($cur)',
      ],
      rows: rows,
      notes: skipped ? [s.t('note_rows_unavailable')] : [],
    );
  }

  String csvOrFmt(double v) => fmtNum(v);

  ReportData _ingredientPrice() {
    final cur = app.primaryCurrency;
    var skipped = false;
    final rows = <List<String>>[];
    for (final i in app.ingredients) {
      final du = i.purchaseUnit.displayUnit;
      final perDisplay = i.pricePer(du);
      String converted;
      try {
        converted = fmtNum(app.converter.convert(perDisplay, i.currency, cur));
      } on AppException {
        converted = _unavailable();
        skipped = true;
      }
      rows.add([
        i.name,
        s.t('cat_${i.category}'),
        '${fmtQty(i.purchaseQty)} ${s.t(i.purchaseUnit.labelKey)}',
        fmtNum(i.purchasePrice),
        i.currency,
        '${fmtNum(perDisplay)} / ${s.t(du.labelKey)}',
        converted,
        i.supplier ?? '',
      ]);
    }
    return ReportData(
      title: s.t('report_ingredientPrice'),
      meta: _meta(),
      headers: [
        s.t('ingredient'),
        s.t('category'),
        s.t('purchase_quantity'),
        s.t('purchase_price'),
        s.t('currency'),
        s.t('cost_per_unit'),
        '${s.t('price_per_display_unit')} ($cur)',
        s.t('supplier'),
      ],
      rows: rows,
      notes: skipped ? [s.t('note_rows_unavailable')] : [],
    );
  }

  Future<ReportData> _productionBatch() async {
    final batches = await app.batches();
    final rows = <List<String>>[];
    for (final b in batches) {
      final rates = b.snapshot['rates'];
      final parts = <String>[];
      if (rates is Map) {
        rates.forEach((code, v) {
          if (v is Map && v['per_usd'] is num) {
            final src = (v['source'] ?? '').toString();
            var label = src.isEmpty ? '' : s.t('src_$src');
            if (src == 'parallel') label = '$label – ${s.t('unofficial_manual')}';
            parts.add('1 USD = ${fmtRate((v['per_usd'] as num).toDouble())} $code'
                '${label.isEmpty ? '' : ' ($label)'}');
          }
        });
      }
      rows.add([
        fmtDate(b.createdAt),
        b.productName,
        fmtQty(b.finalYield),
        '${fmtNum(b.totalCost)} ${b.currency}',
        '${fmtNum(b.unitCost)} ${b.currency}',
        parts.join('; '),
      ]);
    }
    return ReportData(
      title: s.t('report_productionBatch'),
      meta: [
        '${s.t('generated_on')}: ${fmtDate(DateTime.now())}',
        s.t('batch_report_hint'),
      ],
      headers: [
        s.t('date'),
        s.t('product'),
        s.t('final_yield'),
        s.t('total_batch_cost'),
        s.t('cost_per_piece'),
        s.t('rates_used'),
      ],
      rows: rows,
    );
  }

  ReportData _profitability() {
    final cur = app.primaryCurrency;
    var skipped = false;
    final rows = <List<String>>[];
    for (final p in app.products) {
      try {
        final r = app.costFor(p);
        final row = <String>[p.name, fmtNum(r.costPerPiece)];
        for (final k in priceTierKeys) {
          final tr = PricingEngine.price(
              tier: p.tier(k),
              unitCost: r.costPerPiece,
              priceBaseCost: r.pricingCostPerPiece,
              finalYield: r.finalYield);
          row.add(fmtNum(tr.grossProfit));
          row.add(fmtPercent(tr.marginPercent));
        }
        final retail = PricingEngine.price(
            tier: p.tier('retail'),
            unitCost: r.costPerPiece,
            priceBaseCost: r.pricingCostPerPiece,
            finalYield: r.finalYield);
        row.add(fmtNum(retail.batchProfit));
        rows.add(row);
      } on AppException {
        skipped = true;
        rows.add([p.name, ...List.filled(8, _unavailable())]);
      }
    }
    return ReportData(
      title: s.t('report_profitability'),
      meta: _meta(),
      headers: [
        s.t('product'),
        '${s.t('unit_cost')} ($cur)',
        '${s.t('tier_retail')}: ${s.t('profit_per_unit')}',
        '${s.t('tier_retail')}: ${s.t('margin')}',
        '${s.t('tier_business')}: ${s.t('profit_per_unit')}',
        '${s.t('tier_business')}: ${s.t('margin')}',
        '${s.t('tier_wholesale')}: ${s.t('profit_per_unit')}',
        '${s.t('tier_wholesale')}: ${s.t('margin')}',
        '${s.t('tier_retail')}: ${s.t('batch_profit')} ($cur)',
      ],
      rows: rows,
      notes: skipped ? [s.t('note_rows_unavailable')] : [],
    );
  }

  ReportData _sellingPrice() {
    final cur = app.primaryCurrency;
    var skipped = false;
    final rows = <List<String>>[];
    for (final p in app.products) {
      try {
        final r = app.costFor(p);
        final row = <String>[p.name, s.t('pcat_${p.category}')];
        for (final k in priceTierKeys) {
          final tier = p.tier(k);
          final tr = PricingEngine.price(
              tier: tier,
              unitCost: r.costPerPiece,
              priceBaseCost: r.pricingCostPerPiece,
              finalYield: r.finalYield);
          row.add(fmtNum(tr.sellingPrice) + (tr.overridden ? ' *' : ''));
          row.add(fmtQty(tier.minOrderQty));
        }
        rows.add(row);
      } on AppException {
        skipped = true;
        rows.add([p.name, s.t('pcat_${p.category}'), ...List.filled(6, _unavailable())]);
      }
    }
    return ReportData(
      title: s.t('report_sellingPrice'),
      meta: _meta(),
      headers: [
        s.t('product'),
        s.t('category'),
        '${s.t('tier_retail')} ($cur)',
        s.t('min_order_qty'),
        '${s.t('tier_business')} ($cur)',
        s.t('min_order_qty'),
        '${s.t('tier_wholesale')} ($cur)',
        s.t('min_order_qty'),
      ],
      rows: rows,
      notes: [
        s.t('note_manual_price'),
        if (skipped) s.t('note_rows_unavailable'),
      ],
    );
  }
}
