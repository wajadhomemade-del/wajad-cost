import 'package:flutter_test/flutter_test.dart';
import 'package:wajad_cost/core/validators.dart';

void main() {
  test('parseNum accepts Arabic-Indic digits and separators', () {
    expect(parseNum('١٢٣'), 123);
    expect(parseNum('١٫٥'), 1.5);
    expect(parseNum('1,250.5'), 1250.5);
    expect(parseNum(' 7 '), 7);
    expect(parseNum(''), isNull);
    expect(parseNum('abc'), isNull);
    expect(parseNum('NaN'), isNull);
    expect(parseNum('Infinity'), isNull);
    expect(parseNum(null), isNull);
  });

  test('quantity and yield must be positive', () {
    expect(vPositive('0'), 'err_positive');
    expect(vPositive('-2'), 'err_positive');
    expect(vPositive('x'), 'err_number');
    expect(vPositive('0.5'), isNull);
  });

  test('prices cannot be negative', () {
    expect(vNonNegative('-1'), 'err_negative');
    expect(vNonNegative('0'), isNull);
    expect(vOptionalNonNegative(''), isNull);
  });

  test('margin must be below 100', () {
    expect(vPercentBelow100('100'), 'err_percent_lt_100');
    expect(vPercentBelow100('99.9'), isNull);
    expect(vPercentBelow100('-1'), 'err_negative');
    expect(vOptionalPercentBelow100(null), isNull);
  });
}
