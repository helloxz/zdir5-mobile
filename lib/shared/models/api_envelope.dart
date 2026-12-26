/// Unified JSON response envelope returned by all Zdir5 `/api/v1/*` endpoints.
class ApiEnvelope<T> {
  const ApiEnvelope({
    required this.code,
    required this.msg,
    required this.data,
  });

  final int code;
  final String msg;
  final T data;

  /// Parses a raw JSON map into an [ApiEnvelope] using [parseData].
  factory ApiEnvelope.fromJson(
    Map<String, dynamic> json,
    T Function(dynamic raw) parseData,
  ) {
    final code = json['code'];
    final msg = json['msg'];
    if (code is! int || msg is! String) {
      throw const FormatException('Invalid Zdir5 API envelope structure');
    }
    return ApiEnvelope<T>(
      code: code,
      msg: msg,
      data: parseData(json['data']),
    );
  }
}
