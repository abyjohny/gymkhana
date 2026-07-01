import 'package:flutter_test/flutter_test.dart';
import 'package:gymkhana/core/utils/currency_formatter.dart';

void main() {
  group('CurrencyFormatter Tests', () {
    test('format formats cents to standard currency with symbol prefix', () {
      expect(CurrencyFormatter.format(10000, symbol: '₹'), '₹100.00');
      expect(CurrencyFormatter.format(50050, symbol: '₹'), '₹500.50');
      expect(CurrencyFormatter.format(0, symbol: '₹'), '₹0.00');
    });

    test('format formats cents to standard currency with symbol suffix', () {
      expect(CurrencyFormatter.format(10000, symbol: '₹', position: 'after'), '100.00 ₹');
    });

    test('toCents parses text amounts to integer cents', () {
      expect(CurrencyFormatter.toCents('100'), 10000);
      expect(CurrencyFormatter.toCents('₹500.50'), 50050);
      expect(CurrencyFormatter.toCents(''), 0);
    });

    test('doubleToCents and centsToDouble conversions are exact', () {
      expect(CurrencyFormatter.doubleToCents(99.99), 9999);
      expect(CurrencyFormatter.centsToDouble(9999), 99.99);
    });
  });
}
