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

    test('strips /api/v1 and arbitrary trailing web paths and cleans full-width symbols', () {
      final apiResult =
          ServerUrlNormalizer.normalize('https://zdir.example.com/api/v1/');
      expect(apiResult.isValid, isTrue);
      expect(apiResult.normalizedUrl, 'https://zdir.example.com');

      final loginResult = ServerUrlNormalizer.normalize(
        '　https://pan.example.com/login?next=/files#top　',
      );
      expect(loginResult.isValid, isTrue);
      expect(loginResult.normalizedUrl, 'https://pan.example.com');

      final lanResult = ServerUrlNormalizer.normalize(
        ' 192.168.1.10：8060／admin／files ',
      );
      expect(lanResult.isValid, isTrue);
      expect(lanResult.normalizedUrl, 'http://192.168.1.10:8060');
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
