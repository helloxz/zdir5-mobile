import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../shared/models/auth_models.dart';
import '../l10n/generated/app_localizations.dart';

/// Top-level and grouped navigation destinations across Phone, Tablet Portrait,
/// and Tablet Landscape layouts.
///
/// Role boundaries:
/// - **Admin (compact nav — Phone / Tablet Portrait)**: 5 destinations:
///   `files`, `transfers` (Local + Offline segmented), `vault`, `manage`
///   ("More" hub for Shares, Trash & System Status), and `settings`.
/// - **Admin (Tablet Landscape grouped sidebar)**:
///   - Primary group: `files`, `transfers`, `offlineDownloads`, `vault`
///   - Secondary ("More") group: `shares`, `trash`, `systemStatus`
///   - Footer: `settings`
/// - **Regular user**: strictly `files`, `transfers`, and `settings`
///   (labeled "Account"). All administrator destinations are forbidden.
enum AppDestination {
  files('/files'),
  transfers('/transfers'),
  offlineDownloads('/downloads'),
  vault('/vault'),
  manage('/manage'),
  shares('/shares'),
  trash('/trash'),
  systemStatus('/system-status'),
  settings('/settings');

  const AppDestination(this.routePath);

  final String routePath;

  /// Whether this destination requires an administrator role.
  bool get requiresAdmin => switch (this) {
        files || transfers || settings => false,
        offlineDownloads ||
        vault ||
        manage ||
        shares ||
        trash ||
        systemStatus =>
          true,
      };

  /// Whether this destination is accessed as a child screen under [manage]
  /// on compact (phone / tablet portrait) viewports.
  bool get isManageChild =>
      this == shares || this == trash || this == systemStatus;

  /// Returns the compact navigation destinations for Phone floating pill and
  /// Tablet Portrait `NavigationRail`.
  static List<AppDestination> forRole(UserRole role) {
    if (role.isAdmin) {
      return const [files, transfers, vault, manage, settings];
    }
    return const [files, transfers, settings];
  }

  /// Primary sidebar group for Tablet Landscape viewports.
  static List<AppDestination> tabletPrimaryForRole(UserRole role) {
    if (role.isAdmin) {
      return const [files, transfers, offlineDownloads, vault];
    }
    return const [files, transfers];
  }

  /// Secondary ("More") sidebar group for Tablet Landscape viewports.
  static List<AppDestination> tabletManageForRole(UserRole role) {
    if (role.isAdmin) {
      return const [shares, trash, systemStatus];
    }
    return const [];
  }

  /// Maps any destination to the compact nav item that should appear selected
  /// on Phone / Tablet Portrait viewports.
  AppDestination get compactHighlight {
    if (isManageChild) return manage;
    if (this == offlineDownloads) return transfers;
    return this;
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
      offlineDownloads => LucideIcons.cloudDownload,
      vault => LucideIcons.shield,
      manage => LucideIcons.layoutGrid,
      shares => LucideIcons.share2,
      trash => LucideIcons.trash2,
      systemStatus => LucideIcons.activity,
      settings => role.isAdmin ? LucideIcons.settings : LucideIcons.userRound,
    };
  }

  /// Returns the localized label for this destination according to [role].
  String labelForRole(AppLocalizations l10n, UserRole role) {
    return switch (this) {
      files => l10n.navFiles,
      transfers => l10n.navTransfers,
      offlineDownloads => l10n.navOfflineDownloads,
      vault => l10n.navVault,
      manage => l10n.navManage,
      shares => l10n.navShares,
      trash => l10n.navTrash,
      systemStatus => l10n.navSystemStatus,
      settings => role.isAdmin ? l10n.navSettings : l10n.navAccount,
    };
  }
}
