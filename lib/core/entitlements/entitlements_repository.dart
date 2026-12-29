import '../database/app_database.dart';
import '../network/zdir_api_client.dart';
import '../../shared/models/entitlements_models.dart';

/// Repository for querying administrator Pro entitlement status
/// (`GET /api/v1/entitlements`).
///
/// Must ONLY be invoked for authenticated administrator sessions.
class EntitlementsRepository {
  EntitlementsRepository({
    required this._clientFactory,
    this._onUnauthorized,
  });

  final ZdirApiClientFactory _clientFactory;
  final void Function(int serverId)? _onUnauthorized;

  /// Fetches the current host's lightweight Pro entitlement state.
  Future<EntitlementsView> fetchEntitlements(Server server) async {
    final client = _clientFactory.createSessionClient(
      serverId: server.id,
      baseUrl: server.baseUrl,
      onUnauthorized: _onUnauthorized == null
          ? null
          : () => _onUnauthorized(server.id),
    );
    return client.getJson(
      '/entitlements',
      parseData: (raw) =>
          EntitlementsView.fromJson(raw as Map<String, dynamic>),
    );
  }
}
