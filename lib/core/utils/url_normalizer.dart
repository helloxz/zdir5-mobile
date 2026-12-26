/// Validation result when normalizing a user-provided Zdir5 server URL.
class UrlNormalizationResult {
  const UrlNormalizationResult({
    this.normalizedUrl,
    this.errorCode,
  });

  final String? normalizedUrl;
  final UrlValidationError? errorCode;

  bool get isValid => normalizedUrl != null && errorCode == null;
}

/// Specific validation errors for server URL input.
enum UrlValidationError {
  empty,
  invalidFormat,
  unsupportedScheme,
}

/// Normalizes user-entered Zdir5 server addresses into canonical origin URLs
/// (`scheme://host[:port]`).
///
/// Examples:
/// - ` 192.168.1.10：8060/login ` -> `http://192.168.1.10:8060`
/// - `files.example.com/admin/files` -> `https://files.example.com`
/// - `https://zdir.example.com/api/v1/` -> `https://zdir.example.com`
abstract final class ServerUrlNormalizer {
  static final RegExp _ipv4Pattern = RegExp(
    r'^(\d{1,3}\.){3}\d{1,3}(:\d+)?(/.*)?$',
  );

  /// Validates and normalizes [rawInput] into a canonical `scheme://host[:port]`
  /// origin URL, cleaning full-width punctuation/whitespace and stripping any
  /// pasted web paths, query strings, fragments, or `/api/v1` suffixes.
  static UrlNormalizationResult normalize(String rawInput) {
    var trimmed = rawInput
        .replaceAll('\u3000', ' ')
        .replaceAll('：', ':')
        .replaceAll('／', '/')
        .trim();
    if (trimmed.isEmpty) {
      return const UrlNormalizationResult(errorCode: UrlValidationError.empty);
    }

    // Infer scheme if omitted: LAN/IP/localhost defaults to HTTP, public domains to HTTPS.
    if (!trimmed.contains('://')) {
      final lower = trimmed.toLowerCase();
      final isLocalOrIp = _ipv4Pattern.hasMatch(trimmed) ||
          lower.startsWith('localhost') ||
          lower.startsWith('[') ||
          lower.contains('.local') ||
          lower.contains('.lan') ||
          lower.contains(':');
      trimmed = '${isLocalOrIp ? 'http' : 'https'}://$trimmed';
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return const UrlNormalizationResult(
        errorCode: UrlValidationError.invalidFormat,
      );
    }

    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      return const UrlNormalizationResult(
        errorCode: UrlValidationError.unsupportedScheme,
      );
    }

    // Strip any pasted web route path, query string, or fragment to yield the
    // canonical Zdir5 server origin (`scheme://host[:port]`).
    final cleanUri = Uri(
      scheme: scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
    );

    return UrlNormalizationResult(normalizedUrl: cleanUri.toString());
  }
}
