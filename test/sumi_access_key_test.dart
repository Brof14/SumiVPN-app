import 'package:flutter_test/flutter_test.dart';
import 'package:sumi_vpn/services/sumi_access_key.dart';

void main() {
  group('SumiAccessKey', () {
    const key = 'b831381d-6324-4d53-ad4f-8cda48b30811';

    test('normalizes spaces and upper case', () {
      expect(
        SumiAccessKey.normalize('  B831381D-6324-4D53-AD4F-8CDA48B30811 \n'),
        key,
      );
      expect(
        SumiAccessKey.normalize('b831381d - 6324 - 4d53 - ad4f - 8cda48b30811'),
        key,
      );
    });

    test('extracts a UUID from a bot message, braces, or no hyphens', () {
      expect(
        SumiAccessKey.normalize(
          'Ваш ключ SumiVPN: {B831381D-6324-4D53-AD4F-8CDA48B30811}. Спасибо!',
        ),
        key,
      );
      expect(
        SumiAccessKey.normalize('B831381D63244D53AD4F8CDA48B30811'),
        key,
      );
      expect(SumiAccessKey.isValid('Ключ: $key'), isTrue);
    });

    test('accepts UUID and short access keys', () {
      expect(SumiAccessKey.isValid(key), isTrue);
      expect(SumiAccessKey.isValid('B831381D-6324-4D53-AD4F-8CDA48B30811'), isTrue);
      expect(SumiAccessKey.isValid('7tbgGnYK'), isTrue);
      expect(SumiAccessKey.isValid(''), isFalse);
      expect(SumiAccessKey.isValid('not-a-key'), isFalse);
      expect(SumiAccessKey.isValid('b831381d-6324-4d53-ad4f-8cda48b3081'), isFalse);
      expect(SumiAccessKey.isValid('g831381d-6324-4d53-ad4f-8cda48b30811'), isFalse);
      expect(
        SumiAccessKey.isValid('vless://b831381d-6324-4d53-ad4f-8cda48b30811@host'),
        isFalse,
      );
    });

    test('preserves short access key case', () {
      expect(SumiAccessKey.normalize('  7tbgGnYK  '), '7tbgGnYK');
      expect(SumiAccessKey.masked('7tbgGnYK'), '7tbgGnYK');
    });

    test('extracts a key from a subscription URL', () {
      expect(
        SumiAccessKey.normalize('https://sumibot.surf/sub/7tbgGnYK'),
        '7tbgGnYK',
      );
      expect(
        SumiAccessKey.normalize('https://sumibot.surf/sub/7tbgGnYK/'),
        '7tbgGnYK',
      );
      expect(
        SumiAccessKey.normalize('https://sumibot.surf/api/sub/7tbgGnYK'),
        '7tbgGnYK',
      );
      expect(
        SumiAccessKey.normalize(
          'https://sumibot.surf/sub/fd8105d9-6b6d-4308-81a2-b227921e8997',
        ),
        'fd8105d9-6b6d-4308-81a2-b227921e8997',
      );
      expect(
        SumiAccessKey.isValid('https://sumibot.surf/sub/7tbgGnYK'),
        isTrue,
      );
      expect(SumiAccessKey.isValid('https://sumibot.surf/sub/'), isFalse);
      expect(
        SumiAccessKey.isValid('https://sumibot.surf/other/7tbgGnYK'),
        isFalse,
      );
    });

    test('masks the key for the account card', () {
      expect(
        SumiAccessKey.masked(key),
        'b831381d-6324-4d53-ad4f-8cd...',
      );
      expect(SumiAccessKey.masked('short'), 'short');
    });

    test('formats remaining time in Russian', () {
      final now = DateTime.utc(2026, 12, 16, 10);
      expect(
        SumiAccessKey.formatRemaining(
          now.add(const Duration(days: 3, hours: 7)),
          now: now,
        ),
        'Осталось 3 дня 7 часов',
      );
      expect(
        SumiAccessKey.formatRemaining(
          now.add(const Duration(days: 1, hours: 1)),
          now: now,
        ),
        'Осталось 1 день 1 час',
      );
      expect(
        SumiAccessKey.formatRemaining(
          now.add(const Duration(hours: 5)),
          now: now,
        ),
        'Осталось 5 часов',
      );
      expect(
        SumiAccessKey.formatRemaining(
          now.add(const Duration(minutes: 5)),
          now: now,
        ),
        'Осталось 5 минут',
      );
      expect(
        SumiAccessKey.formatRemaining(
          now.subtract(const Duration(minutes: 1)),
          now: now,
        ),
        'Срок действия истёк',
      );
      expect(SumiAccessKey.formatRemaining(null), '');
    });
  });
}
