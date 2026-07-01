import 'package:intl/intl.dart';

class CurrencyFormatter {
  // Format an integer amount (cents/paise) into a displayable string
  static String format(int amountCents, {String symbol = '₹', String position = 'before'}) {
    final double amount = amountCents / 100.0;
    final formatter = NumberFormat.currency(
      symbol: '', // we handle the symbol manually based on position
      decimalDigits: 2,
    );
    final formattedAmount = formatter.format(amount).trim();

    if (position == 'before') {
      return '$symbol$formattedAmount';
    } else {
      return '$formattedAmount $symbol';
    }
  }

  // Parse a double text input (e.g. "99.50") into integer cents (9950)
  static int toCents(String text) {
    if (text.isEmpty) return 0;
    final cleanText = text.replaceAll(RegExp(r'[^\d.]'), '');
    final val = double.tryParse(cleanText) ?? 0.0;
    return (val * 100).round();
  }

  // Helper to convert dynamic double value to cents
  static int doubleToCents(double value) {
    return (value * 100).round();
  }

  // Helper to convert cents to double
  static double centsToDouble(int cents) {
    return cents / 100.0;
  }
}
