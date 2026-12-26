import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/core/utils/url_normalizer.dart';

void main() {
  group('ServerUrlNormalizer', () {
    test('infers http for LAN IP and strips trailing slashes', () {
      final result = ServerUrlNormalizer.normalize('192.168.1.10:8060///');
      expect(result.isValid, isTrue);
      expect(result.normalizedUrl, 'http://192.168.1.10:8060');
    });

    test('infers https for public domains', () {
      final result = ServerUrlNormalizer.normalize('files.example.com');
      expect(result.isValid, isTrue);
      expect(result.normalizedUrl, 'https://files.example.com');
    });

    test('strips /api/v1 suffix when pasted by users', () {
      final result =
          ServerUrlNormalizer.normalize('https://zdir.example.com/api/v1/');
      expect(result.isValid, isTrue);
      expect(result.normalizedUrl, 'https://zdir.example.com');
    });

    test('rejects empty input and unsupported schemes', () {
      expect(
        ServerUrlNormalizer.normalize('   ').errorCode,
        UrlValidationError.empty,
      );
      expect(
        ServerUrlNormalizer.normalize('ftp://files.example.com').errorCode,
        UrlValidationError.unsupportedScheme,
      );
    });
  });
}
