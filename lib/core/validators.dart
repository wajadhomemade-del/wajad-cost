/// Parses user-typed numbers. Accepts Arabic-Indic digits and separators.
/// Returns null when the text is not a valid finite number.
double? parseNum(String? raw) {
  if (raw == null) return null;
  var t = raw.trim();
  if (t.isEmpty) return null;
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  final b = StringBuffer();
  for (final ch in t.split('')) {
    final a = arabic.indexOf(ch);
    final p = persian.indexOf(ch);
    if (a >= 0) {
      b.write(a);
    } else if (p >= 0) {
      b.write(p);
    } else if (ch == '٫') {
      b.write('.');
    } else if (ch == '٬' || ch == ',' || ch == ' ') {
      // thousands separator: ignore
    } else {
      b.write(ch);
    }
  }
  t = b.toString();
  final v = double.tryParse(t);
  if (v == null || !v.isFinite) return null;
  return v;
}

/// Validation result: null when valid, otherwise a translation key.
String? vRequired(String? v) =>
    (v == null || v.trim().isEmpty) ? 'err_required' : null;

String? vPositive(String? v) {
  final n = parseNum(v);
  if (n == null) return 'err_number';
  if (n <= 0) return 'err_positive';
  return null;
}

String? vNonNegative(String? v) {
  final n = parseNum(v);
  if (n == null) return 'err_number';
  if (n < 0) return 'err_negative';
  return null;
}

/// Empty is allowed and treated as zero.
String? vOptionalNonNegative(String? v) {
  if (v == null || v.trim().isEmpty) return null;
  return vNonNegative(v);
}

String? vPercentBelow100(String? v) {
  final n = parseNum(v);
  if (n == null) return 'err_number';
  if (n < 0) return 'err_negative';
  if (n >= 100) return 'err_percent_lt_100';
  return null;
}

String? vOptionalPercentBelow100(String? v) {
  if (v == null || v.trim().isEmpty) return null;
  return vPercentBelow100(v);
}
