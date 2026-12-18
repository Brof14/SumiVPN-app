/// Helpers for SumiVPN UUID access keys.
///
/// A key can be a canonical UUID (`xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`),
/// a short subscription token such as `7tbgGnYK`, or a full subscription URL
/// such as `https://sumibot.surf/sub/7tbgGnYK`.
class SumiAccessKey {
  SumiAccessKey._();

  static final RegExp _pattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );

  static final RegExp _uuidInText = RegExp(
    r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
    caseSensitive: false,
  );

  static final RegExp _plainUuid = RegExp(r'^[0-9a-f]{32}$');

  static final RegExp _whitespace = RegExp(r'\s+');

  /// Extracts the access key from [raw] and keeps its original case for short
  /// tokens. UUIDs are converted to the canonical lower-case form.
  ///
  /// Accepts a plain key, a key with spaces or braces, a UUID without hyphens,
  /// a UUID inside a bot message, or a subscription URL with a `/sub/{key}`
  /// path. Share links are not accepted as keys.
  static String normalize(String raw) {
    final text = raw.trim();
    if (text.contains('://')) {
      final token = _tokenFromSubscriptionUrl(text);
      if (token != null) return token;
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

    // Short bot tokens are often pasted from a message such as
    // "Ваш ключ: 7tbgGnYK". Keep the token, including its original case.
    // Do not extract a token from a value that looks like a UUID, even when
    // that UUID is incomplete or contains an invalid character.
    // A hyphenated value is never treated as a short token, even if it is an
    // invalid or incomplete UUID.
    if (!text.contains('-')) {
      final tokenCandidate = RegExp(r'[A-Za-z0-9_]{4,}')
          .allMatches(text)
          .map((match) => match.group(0)!)
          .firstWhere(
            (candidate) =>
                RegExp(r'\d').hasMatch(candidate) &&
                RegExp(r'[^0-9a-fA-F]').hasMatch(candidate),
            orElse: () => '',
          );
      if (tokenCandidate.isNotEmpty) return tokenCandidate;
    }

    return text.replaceAll(_whitespace, '');
  }

  static String? _tokenFromSubscriptionUrl(String text) {
    final uri = Uri.tryParse(text);
    if (uri == null) return null;
    final scheme = uri.scheme.toLowerCase();
    if ((scheme != 'http' && scheme != 'https') || uri.host.isEmpty) {
      return null;
    }
    final segments = uri.pathSegments
        .where((segment) => segment.isNotEmpty)
        .toList();
    for (var index = segments.length - 2; index >= 0; index--) {
      if (segments[index].toLowerCase() != 'sub') continue;
      final candidate = segments[index + 1].trim();
      if (_pattern.hasMatch(candidate.toLowerCase())) {
        return candidate.toLowerCase();
      }
      if (RegExp(r'^[A-Za-z0-9_]{4,128}$').hasMatch(candidate)) {
        return candidate;
      }
      return null;
    }
    return null;
  }

  /// Returns true when [raw] is a valid UUID, short key, or subscription URL.
  static bool isValid(String raw) {
    final key = normalize(raw);
    if (_pattern.hasMatch(key)) return true;
    if (key.isEmpty ||
        key.contains('://') ||
        key.length < 4 ||
        key.length > 128) {
      return false;
    }
    return RegExp(r'^[A-Za-z0-9_]+$').hasMatch(key);
  }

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
