import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/l10n/backend_error_mapper.dart';

void main() {
  group('BackendErrorMapper', () {
    test('translates known keys in Chinese and English', () {
      expect(
        BackendErrorMapper.translate(
          'auth.invalid_credentials',
          const Locale('zh'),
        ),
        '用户名或密码错误。',
      );
      expect(
        BackendErrorMapper.translate(
          'auth.invalid_credentials',
          const Locale('en'),
        ),
        'Invalid username or password.',
      );
    });

    test('formats Retry-After duration on rate limit errors', () {
      final zh = BackendErrorMapper.translate(
        'auth.rate_limited',
        const Locale('zh'),
        retryAfterSeconds: 120,
      );
      final en = BackendErrorMapper.translate(
        'auth.rate_limited',
        const Locale('en'),
        retryAfterSeconds: 120,
      );

      expect(zh, contains('2 分钟'));
      expect(en, contains('2 minutes'));
    });

    test('falls back safely for unknown keys', () {
      expect(
        BackendErrorMapper.translate('custom.unmapped_key', const Locale('en')),
        'Something went wrong. Please try again.',
      );
    });
  });
}
