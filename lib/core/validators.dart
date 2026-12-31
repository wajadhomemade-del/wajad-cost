/// Parses user-typed numbers. Accepts Arabic-Indic digits and separators.
/// Returns null when the text is not a valid finite number.
///
/// Commas are read carefully so a quantity is never silently multiplied:
/// - "2,5" and "0,25" are decimals (one comma followed by 1-2 digits, or a
///   leading 0), so 2,5 is 2.5 and not 25.
/// - "1,250" and "1,250,000" are thousands separators.
/// - "1,250.5" is 1250.5.
/// Anything ambiguous or malformed (for example "1,5000") is rejected.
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
      b.write('.'); // Arabic decimal separator
    } else if (ch == '،') {
      b.write(','); // Arabic comma
    } else if (ch == '٬' || ch == ' ' || ch == '\u00A0' || ch == '\u202F') {
      // Arabic thousands separator and spaces: ignore
    } else {
      b.write(ch);
    }
  }
  t = b.toString();
  var negative = false;
  if (t.startsWith('-')) {
    negative = true;
    t = t.substring(1);
  } else if (t.startsWith('+')) {
    t = t.substring(1);
  }
  if (t.contains(',')) {
    if (t.contains('.')) {
      if (!RegExp(r'^\d{1,3}(,\d{3})*(\.\d+)?$').hasMatch(t)) return null;
      t = t.replaceAll(',', '');
    } else {
      final parts = t.split(',');
      final decimalComma = parts.length == 2 &&
          RegExp(r'^\d+$').hasMatch(parts[1]) &&
          (parts[1].length <= 2 || parts[0].isEmpty || parts[0] == '0');
      if (decimalComma) {
        t = '${parts[0]}.${parts[1]}';
      } else if (RegExp(r'^\d{1,3}(,\d{3})+$').hasMatch(t)) {
        t = t.replaceAll(',', '');
      } else {
        return null;
      }
    }
  }
  if (!RegExp(r'^(\d+\.?\d*|\.\d+)$').hasMatch(t)) return null;
  final v = double.tryParse(t);
  if (v == null || !v.isFinite) return null;
  return negative ? -v : v;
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
