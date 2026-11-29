import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/currency.dart';
import '../core/errors.dart';

class ExchangeFetchResult {
  const ExchangeFetchResult(this.perUsd, this.providerTime);

  /// Units of each supported currency per 1 USD, only for currencies the
  /// provider actually returned.
  final Map<String, double> perUsd;
  final DateTime? providerTime;
}

/// Fetches a global reference rate from a free public provider. If the
/// provider cannot be reached, an [AppException] is thrown and the app keeps
/// working with the rates already saved. Nothing is ever invented.
class ExchangeService {
  static const String endpoint = 'https://open.er-api.com/v6/latest/USD';

  Future<ExchangeFetchResult> fetch({http.Client? client}) async {
    final c = client ?? http.Client();
    try {
      final resp =
          await c.get(Uri.parse(endpoint)).timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) {
        throw const AppException('err_rates_unavailable');
      }
      final body = jsonDecode(resp.body);
      if (body is! Map || body['result'] != 'success' || body['rates'] is! Map) {
        throw const AppException('err_rates_unavailable');
      }
      final rates = body['rates'] as Map;
      final out = <String, double>{};
      for (final cur in supportedCurrencies) {
        if (cur.code == 'USD') continue;
        final v = rates[cur.code];
        if (v is num && v > 0) out[cur.code] = v.toDouble();
      }
      if (out.isEmpty) throw const AppException('err_rates_unavailable');
      final t = body['time_last_update_unix'];
      final time = t is num
          ? DateTime.fromMillisecondsSinceEpoch(t.toInt() * 1000, isUtc: true)
          : null;
      return ExchangeFetchResult(out, time);
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException('err_rates_unavailable');
    } finally {
      if (client == null) c.close();
    }
  }
}
