/// The name a new tournament starts with, so the organiser can just tap
/// "إنشاء": the weekday and the date, like "We 9-Dec-2026". The field
/// stays editable.
abstract final class DefaultTournamentName {
  /// DateTime.weekday: 1 = Monday.
  static const List<String> _days = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// "We 9-Dec-2026" for [date].
  static String forDate(DateTime date) =>
      '${_days[date.weekday - 1]} ${date.day}-${_months[date.month - 1]}-'
      '${date.year}';

  /// [base], or "[base] (2)", "(3)"… when a tournament already has that
  /// name (two tournaments made on one day). Names are compared trimmed.
  /// Only the default gets a number: a name the user typed is kept as is.
  static String unique(String base, Iterable<String> taken) {
    final names = {for (final name in taken) name.trim()};
    if (!names.contains(base)) return base;
    var number = 2;
    while (names.contains('$base ($number)')) {
      number++;
    }
    return '$base ($number)';
  }
}
