/// Helpers for SumiVPN UUID access keys.
///
/// A key has the canonical UUID form `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`.
class SumiAccessKey {
  SumiAccessKey._();

  static final RegExp _pattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );

  static final RegExp _whitespace = RegExp(r'\s+');

  /// Trims the input, removes spaces, and converts it to lower case.
  static String normalize(String raw) =>
      raw.trim().toLowerCase().replaceAll(_whitespace, '');

  /// Returns true when [raw] is a valid UUID access key.
  static bool isValid(String raw) => _pattern.hasMatch(normalize(raw));

  /// Returns a short form for cards and labels.
  static String masked(String raw) {
    final key = normalize(raw);
    if (key.length <= 27) return key;
    return '${key.substring(0, 27)}...';
  }

  /// Formats the time left until [expiresAt], for example `3 дня 7 часов`.
  static String formatRemaining(DateTime? expiresAt, {DateTime? now}) {
    if (expiresAt == null) return '';
    final difference =
        expiresAt.toUtc().difference((now ?? DateTime.now()).toUtc());
    if (difference <= Duration.zero) return 'Срок действия истёк';
    final days = difference.inDays;
    final hours = difference.inHours.remainder(24);
    final minutes = difference.inMinutes.remainder(60);
    final parts = <String>[];
    if (days > 0) parts.add('$days ${_dayWord(days)}');
    if (hours > 0) parts.add('$hours ${_hourWord(hours)}');
    if (parts.isEmpty) {
      parts.add('${minutes < 1 ? 1 : minutes} ${_minuteWord(minutes < 1 ? 1 : minutes)}');
    }
    return 'Осталось ${parts.join(' ')}';
  }

  static String _dayWord(int count) {
    final lastTwo = count % 100;
    final lastDigit = count % 10;
    if (lastTwo >= 11 && lastTwo <= 14) return 'дней';
    if (lastDigit == 1) return 'день';
    if (lastDigit >= 2 && lastDigit <= 4) return 'дня';
    return 'дней';
  }

  static String _hourWord(int count) {
    final lastTwo = count % 100;
    final lastDigit = count % 10;
    if (lastTwo >= 11 && lastTwo <= 14) return 'часов';
    if (lastDigit == 1) return 'час';
    if (lastDigit >= 2 && lastDigit <= 4) return 'часа';
    return 'часов';
  }

  static String _minuteWord(int count) {
    final lastTwo = count % 100;
    final lastDigit = count % 10;
    if (lastTwo >= 11 && lastTwo <= 14) return 'минут';
    if (lastDigit == 1) return 'минуту';
    if (lastDigit >= 2 && lastDigit <= 4) return 'минуты';
    return 'минут';
  }
}
