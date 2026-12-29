import 'package:dio/dio.dart';

import '../../../core/database/app_database.dart';
import '../../../core/network/zdir_api_client.dart';
import '../../../shared/models/system_status_models.dart';

/// Repository for administrator server telemetry (`GET /api/v1/system/status`).
///
/// The endpoint is strictly administrator-only (session cookie) and returns a
/// live uncached snapshot. Callers should pass a [CancelToken] when polling so
/// navigating away aborts any in-flight request immediately.
class SystemStatusRepository {
  SystemStatusRepository({
    required this._clientFactory,
    this._onUnauthorized,
  });

  final ZdirApiClientFactory _clientFactory;
  final void Function(int serverId)? _onUnauthorized;

  /// Fetches a live read-only server status snapshot for [server].
  Future<SystemStatusSnapshot> fetchStatus(
    Server server, {
    CancelToken? cancelToken,
  }) async {
    final client = _clientFactory.createSessionClient(
      serverId: server.id,
      baseUrl: server.baseUrl,
      onUnauthorized: _onUnauthorized == null
          ? null
          : () => _onUnauthorized(server.id),
    );
    return client.getJson(
      '/system/status',
      cancelToken: cancelToken,
      parseData: (raw) =>
          SystemStatusSnapshot.fromJson(raw as Map<String, dynamic>),
    );
  }
}
