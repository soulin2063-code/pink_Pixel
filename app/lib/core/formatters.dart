import 'package:intl/intl.dart';

class AppFormatters {
  const AppFormatters._();

  static final NumberFormat _intFormat = NumberFormat('#,##0', 'fr_FR');
  static final DateFormat _dateFormat = DateFormat('dd/MM/yyyy');
  static final DateFormat _dateTimeFormat = DateFormat('dd/MM/yyyy HH:mm');

  /// Algeria standard time is fixed UTC+1 (no daylight saving time).
  static DateTime toAlgiers(DateTime dt) {
    final utc = dt.isUtc ? dt : dt.toUtc();
    return utc.add(const Duration(hours: 1));
  }

  static String formatDate(DateTime dt) {
    return _dateFormat.format(toAlgiers(dt));
  }

  static String formatDateTime(DateTime dt) {
    return '${_dateTimeFormat.format(toAlgiers(dt))} (UTC+1)';
  }

  static String formatDzd(int amount) {
    final formatted = _intFormat.format(amount).replaceAll('\u00A0', ' ').replaceAll('\u202F', ' ');
    return '$formatted DA';
  }
}
