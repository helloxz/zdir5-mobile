import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/app_providers.dart';

/// Reactive stream of all configured Zdir5 server profiles.
final serversStreamProvider = StreamProvider<List<Server>>((ref) {
  return ref.watch(serverRepositoryProvider).watchServers();
});
