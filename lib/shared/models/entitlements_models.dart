/// Lightweight Pro entitlement view returned by `GET /api/v1/entitlements`.
///
/// Only queried for authenticated administrator sessions; regular users must
/// never request `/api/v1/entitlements`.
class EntitlementsView {
  const EntitlementsView({
    required this.pro,
    required this.state,
  });

  /// Whether Pro capabilities are active for the current server host.
  final bool pro;

  /// Server-reported license state (e.g. `active`, `unconfigured`, `expired`,
  /// `host_mismatch`, `checking`, `unavailable`).
  final String state;

  /// Default empty entitlement before loading completes.
  static const EntitlementsView inactive = EntitlementsView(
    pro: false,
    state: 'unconfigured',
  );

  /// Whether the server is still asynchronously checking its license.
  bool get isChecking => state == 'checking';

  factory EntitlementsView.fromJson(Map<String, dynamic> json) {
    return EntitlementsView(
      pro: json['pro'] == true,
      state: json['state'] as String? ?? 'unconfigured',
    );
  }
}
