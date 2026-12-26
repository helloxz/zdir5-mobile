import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../shared/models/auth_models.dart';
import '../l10n/generated/app_localizations.dart';

/// Top-level navigation destinations in Phase 1.
///
/// Administrator accounts see all 5 destinations; regular users strictly see
/// `files`, `transfers`, and `settings` (labeled "Account").
enum AppDestination {
  files('/files'),
  transfers('/transfers'),
  shares('/shares'),
  trash('/trash'),
  settings('/settings');

  const AppDestination(this.routePath);

  final String routePath;

  /// Whether this destination requires an administrator role.
  bool get requiresAdmin => this == shares || this == trash;

  /// Returns the ordered navigation destinations permitted for [role].
  static List<AppDestination> forRole(UserRole role) {
    if (role.isAdmin) {
      return const [files, transfers, shares, trash, settings];
    }
    return const [files, transfers, settings];
  }

  /// Matches a route path to its [AppDestination], defaulting to [files].
  static AppDestination fromPath(String path) {
    for (final dest in values) {
      if (path == dest.routePath || path.startsWith('${dest.routePath}/')) {
        return dest;
      }
    }
    return files;
  }

  /// Returns the Lucide icon for this destination.
  IconData iconForRole(UserRole role) {
    return switch (this) {
      files => LucideIcons.folder,
      transfers => LucideIcons.arrowLeftRight,
      shares => LucideIcons.share2,
      trash => LucideIcons.trash2,
      settings => role.isAdmin ? LucideIcons.settings : LucideIcons.userRound,
    };
  }

  /// Returns the localized label for this destination according to [role].
  String labelForRole(AppLocalizations l10n, UserRole role) {
    return switch (this) {
      files => l10n.navFiles,
      transfers => l10n.navTransfers,
      shares => l10n.navShares,
      trash => l10n.navTrash,
      settings => role.isAdmin ? l10n.navSettings : l10n.navAccount,
    };
  }
}
