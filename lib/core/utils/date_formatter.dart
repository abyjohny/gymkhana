import 'package:intl/intl.dart';

class DateFormatter {
  // Format a DateTime object based on a format pattern (e.g., 'dd-MM-yyyy')
  static String format(DateTime? dateTime, {String pattern = 'dd-MM-yyyy'}) {
    if (dateTime == null) return '';
    return DateFormat(pattern).format(dateTime);
  }

  // Parse a string to DateTime based on the pattern
  static DateTime? parse(String dateStr, {String pattern = 'dd-MM-yyyy'}) {
    try {
      return DateFormat(pattern).parse(dateStr);
    } catch (_) {
      return null;
    }
  }

  // Helper to format check-in/checkout times (e.g. '08:30 AM')
  static String formatTime(DateTime? dateTime) {
    if (dateTime == null) return '';
    return DateFormat('hh:mm a').format(dateTime);
  }

  // Helper to format calendar day for indexing (YYYY-MM-DD)
  static String toCalendarDay(DateTime dateTime) {
    return DateFormat('yyyy-MM-dd').format(dateTime);
  }

  // Helper to calculate age from date of birth
  static int calculateAge(DateTime dob) {
    final now = DateTime.now();
    int age = now.year - dob.year;
    if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) {
      age--;
    }
    return age;
  }
}
