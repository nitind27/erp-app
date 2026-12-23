import 'package:intl/intl.dart';

/// Defensive parsing and formatting helpers for API JSON responses.
class Formatters {
  Formatters._();

  static final NumberFormat _inr = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  static final NumberFormat _inrDecimal = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static String inr(dynamic value, {bool decimals = false}) {
    final amount = toDouble(value);
    return decimals ? _inrDecimal.format(amount) : _inr.format(amount);
  }

  static double toDouble(dynamic value, {double fallback = 0}) {
    if (value == null) return fallback;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? fallback;
  }

  static int toInt(dynamic value, {int fallback = 0}) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString()) ?? fallback;
  }

  static DateTime? parseDate(dynamic raw) {
    if (raw == null) return null;
    final text = raw.toString().trim();
    if (text.isEmpty || text == 'null') return null;
    return DateTime.tryParse(text);
  }

  static String date(dynamic raw, {String fallback = '—'}) {
    final dt = parseDate(raw);
    if (dt == null) return fallback;
    return DateFormat('dd MMM yyyy').format(dt.toLocal());
  }

  static String shortDate(dynamic raw, {String fallback = '—'}) {
    final dt = parseDate(raw);
    if (dt == null) return fallback;
    return DateFormat('dd MMM').format(dt.toLocal());
  }

  static String dateTime(dynamic raw, {String fallback = '—'}) {
    final dt = parseDate(raw);
    if (dt == null) return fallback;
    return DateFormat('dd MMM yyyy, hh:mm a').format(dt.toLocal());
  }

  static String isoDate(DateTime dt) => DateFormat('yyyy-MM-dd').format(dt);

  static String timeHHmm(dynamic raw, {String fallback = '—'}) {
    if (raw == null) return fallback;
    final str = raw.toString().trim();
    if (str.isEmpty || str == 'null') return fallback;
    if (str.contains('T')) {
      final dt = DateTime.tryParse(str);
      if (dt != null) return DateFormat('hh:mm a').format(dt.toLocal());
    }
    final parts = str.split(':');
    if (parts.length >= 2) {
      final h = int.tryParse(parts[0]) ?? 0;
      final m = int.tryParse(parts[1]) ?? 0;
      final dt = DateTime(2000, 1, 1, h, m);
      return DateFormat('hh:mm a').format(dt);
    }
    return str;
  }

  static String initials(String? name) {
    final parts = (name ?? '').trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'CE';
    if (parts.length == 1) return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  static String label(String? snakeOrRaw) {
    if (snakeOrRaw == null || snakeOrRaw.trim().isEmpty) return '—';
    return snakeOrRaw
        .replaceAll('_', ' ')
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }
}
