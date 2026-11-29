import 'errors.dart';

class CurrencyInfo {
  const CurrencyInfo(this.code, this.symbol);

  final String code;
  final String symbol;

  String get nameKey => 'cur_$code';
}

const List<CurrencyInfo> supportedCurrencies = [
  CurrencyInfo('PHP', '₱'),
  CurrencyInfo('SDG', 'SDG'),
  CurrencyInfo('USD', '\$'),
  CurrencyInfo('EGP', 'E£'),
  CurrencyInfo('SAR', 'SAR'),
];

String currencySymbol(String code) {
  for (final c in supportedCurrencies) {
    if (c.code == code) return c.symbol;
  }
  return code;
}

enum RateSource {
  official,
  global,
  parallel;

  String get labelKey => 'src_$name';

  static RateSource parse(String? s) =>
      RateSource.values.firstWhere((r) => r.name == s,
          orElse: () => RateSource.global);
}

class RateEntry {
  const RateEntry({
    required this.perUsd,
    required this.updatedAt,
    required this.origin,
  });

  /// Units of the currency that equal 1 USD.
  final double perUsd;
  final DateTime updatedAt;

  /// 'manual' or 'fetched'.
  final String origin;
}

class MissingRateException extends AppException {
  MissingRateException(String code)
      : super('err_missing_rate', {'code': code});
}

/// Converts between currencies using USD as the internal pivot.
/// Rates are "units of currency per 1 USD". Nothing is assumed: a currency
/// without a rate cannot be converted and throws [MissingRateException].
class CurrencyConverter {
  const CurrencyConverter(this.perUsd);

  final Map<String, double> perUsd;

  bool has(String code) => code == 'USD' || (perUsd[code] ?? 0) > 0;

  double _rate(String code) {
    if (code == 'USD') return 1;
    final r = perUsd[code];
    if (r == null || !r.isFinite || r <= 0) throw MissingRateException(code);
    return r;
  }

  double convert(double amount, String from, String to) {
    if (from == to) return amount;
    return amount / _rate(from) * _rate(to);
  }

  /// How many [to] units equal one [from] unit.
  double rateBetween(String from, String to) => convert(1, from, to);
}
