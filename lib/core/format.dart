import 'package:intl/intl.dart';

import 'currency.dart';

String _pattern(int decimals, {bool trim = false}) {
  if (decimals <= 0) return '#,##0';
  return '#,##0.${(trim ? '#' : '0') * decimals}';
}

/// Money with the currency symbol. Wrapped in LRM marks so mixed
/// Arabic/Latin text never reorders the number.
String fmtMoney(double v, String code, {int decimals = 2}) {
  if (!v.isFinite) return '—';
  final n = NumberFormat(_pattern(decimals), 'en').format(v);
  return '‎${currencySymbol(code)} $n‎';
}

String fmtNum(double v, {int decimals = 2}) {
  if (!v.isFinite) return '—';
  return '‎${NumberFormat(_pattern(decimals), 'en').format(v)}‎';
}

/// Quantities: up to 3 decimals, trailing zeros removed.
String fmtQty(double v) {
  if (!v.isFinite) return '—';
  return '‎${NumberFormat(_pattern(3, trim: true), 'en').format(v)}‎';
}

String fmtPercent(double v, {int decimals = 1}) {
  if (!v.isFinite) return '—';
  return '‎${NumberFormat(_pattern(decimals, trim: true), 'en').format(v)}%‎';
}

String fmtRate(double v) {
  if (!v.isFinite) return '—';
  return '‎${NumberFormat(_pattern(4, trim: true), 'en').format(v)}‎';
}

String fmtDate(DateTime d) =>
    '‎${DateFormat('yyyy-MM-dd HH:mm', 'en').format(d.toLocal())}‎';

/// A number for putting back into a text field: no separators, no ".0".
String plainNum(double v) {
  if (!v.isFinite) return '';
  final s = v.toString();
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

/// Plain numbers for CSV files (no separators, fixed decimals).
String csvNum(double v, {int decimals = 2}) =>
    v.isFinite ? v.toStringAsFixed(decimals) : '';
