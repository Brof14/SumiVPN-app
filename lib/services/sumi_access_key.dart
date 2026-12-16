/// Helpers for SumiVPN UUID access keys.
///
/// A key has the canonical UUID form `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`.
class SumiAccessKey {
  SumiAccessKey._();

  static final RegExp _pattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );

  static final RegExp _uuidInText = RegExp(
    r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    caseSensitive: false,
  );

  static final RegExp _plainUuid = RegExp(r'^[0-9a-f]{32}$');

  static final RegExp _whitespace = RegExp(r'\s+');

  /// Extracts the UUID from [raw] and converts it to lower case.
  ///
  /// Accepts a plain key, a key with spaces or braces, a key without hyphens,
  /// or a UUID inside a bot message. Share links are not accepted as keys.
  static String normalize(String raw) {
    final text = raw.trim();
    if (text.contains('://')) {
      return text.toLowerCase().replaceAll(_whitespace, '');
    }
    final match = _uuidInText.firstMatch(text);
    if (match != null) return match.group(0)!.toLowerCase();
    final compact = text.replaceAll(RegExp(r'[^0-9a-fA-F]'), '').toLowerCase();
    if (_plainUuid.hasMatch(compact)) {
      return '${compact.substring(0, 8)}-${compact.substring(8, 12)}-'
          '${compact.substring(12, 16)}-${compact.substring(16, 20)}-'
          '${compact.substring(20)}';
    }
    return text.toLowerCase().replaceAll(_whitespace, '');
  }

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
