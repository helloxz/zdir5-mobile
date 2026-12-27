import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_constants.dart';
import '../../core/l10n/generated/app_localizations.dart';
import '../../core/router/app_destinations.dart';
import '../../core/theme/cloud_air_tokens.dart';
import '../../features/files/presentation/files_controller.dart';
import '../../features/preview/presentation/audio_session_controller.dart';
import '../../features/preview/presentation/widgets/audio_mini_player_bar.dart';
import '../models/auth_models.dart';
import 'brand_mark.dart';

/// Responsive Cloud Air navigation shell adapting across phone, tablet portrait,
/// and tablet landscape breakpoints while enforcing role-specific destinations
/// and hosting the global floating audio mini player when active.
class AdaptiveShell extends ConsumerWidget {
  const AdaptiveShell({
    super.key,
    required this.currentDestination,
    required this.role,
    required this.username,
    required this.serverName,
    required this.onSelectDestination,
    required this.child,
    this.transferBadgeCount = 0,
  });

  final AppDestination currentDestination;
  final UserRole role;
  final String username;
  final String serverName;
  final ValueChanged<AppDestination> onSelectDestination;
  final Widget child;
  final int transferBadgeCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final destinations = AppDestination.forRole(role);
    final size = MediaQuery.sizeOf(context);
    final isTablet = size.shortestSide >= AppConstants.phoneMaxWidth;
    final hasMiniPlayer = ref.watch(
      audioSessionControllerProvider.select((s) => s.hasActiveSession),
    );
    final filesHasInternalBack = ref.watch(
      filesControllerProvider.select(
        (s) => s.selectionMode || s.currentPath.isNotEmpty,
      ),
    );
    final filesOperation = ref.watch(
      filesControllerProvider.select((s) => s.activeOperation),
    );

    final Widget shell;
    if (isTablet && size.width >= AppConstants.tabletPortraitMaxWidth) {
      shell = _TabletLandscapeShell(
        destinations: destinations,
        currentDestination: currentDestination,
        role: role,
        username: username,
        serverName: serverName,
        transferBadgeCount: transferBadgeCount,
        hasMiniPlayer: hasMiniPlayer,
        onSelectDestination: onSelectDestination,
        child: child,
      );
    } else if (isTablet) {
      shell = _TabletPortraitShell(
        destinations: destinations,
        currentDestination: currentDestination,
        role: role,
        transferBadgeCount: transferBadgeCount,
        hasMiniPlayer: hasMiniPlayer,
        onSelectDestination: onSelectDestination,
        child: child,
      );
    } else {
      shell = _PhoneFloatingNavShell(
        destinations: destinations,
        currentDestination: currentDestination,
        role: role,
        transferBadgeCount: transferBadgeCount,
        hasMiniPlayer: hasMiniPlayer,
        onSelectDestination: onSelectDestination,
        child: child,
      );
    }

    // GoRouter routes system back through the root Navigator while ShellRoute
    // pages live in a nested Navigator, so PopScope must wrap the shell here to
    // intercept Android back gestures before they close the activity.
    return PopScope(
      canPop: currentDestination != AppDestination.files ||
          (!filesHasInternalBack && filesOperation == null),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || currentDestination != AppDestination.files) return;
        final notifier = ref.read(filesControllerProvider.notifier);
        final filesState = ref.read(filesControllerProvider);
        if (filesState.activeOperation != null) return;
        if (filesState.selectionMode) {
          notifier.exitSelectionMode();
        } else if (filesState.currentPath.isNotEmpty) {
          notifier.goUp();
        }
      },
      child: Stack(
        children: [
          shell,
          if (filesOperation != null)
            Positioned.fill(
              child: _FileOperationOverlay(operation: filesOperation),
            ),
        ],
      ),
    );
  }
}

class _FileOperationOverlay extends StatelessWidget {
  const _FileOperationOverlay({required this.operation});

  final FileOperationKind operation;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final label = switch (operation) {
      FileOperationKind.create => l10n.filesOperationCreating,
      FileOperationKind.rename => l10n.filesOperationRenaming,
      FileOperationKind.delete => l10n.filesOperationDeleting,
      FileOperationKind.paste => l10n.filesOperationPasting,
    };

    return AbsorbPointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ModalBarrier(
            dismissible: false,
            color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.18),
          ),
          Center(
            child: Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius:
                      BorderRadius.circular(CloudAirTokens.radiusCard),
                  border: Border.all(color: tokens.hairline),
                  boxShadow: tokens.navShadow,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: tokens.brand,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: tokens.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhoneFloatingNavShell extends StatelessWidget {
  const _PhoneFloatingNavShell({
    required this.destinations,
    required this.currentDestination,
    required this.role,
    required this.transferBadgeCount,
    required this.hasMiniPlayer,
    required this.onSelectDestination,
    required this.child,
  });

  final List<AppDestination> destinations;
  final AppDestination currentDestination;
  final UserRole role;
  final int transferBadgeCount;
  final bool hasMiniPlayer;
  final ValueChanged<AppDestination> onSelectDestination;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: (hasMiniPlayer ? 142 : 76) + bottomInset,
              ),
              child: child,
            ),
          ),
          if (hasMiniPlayer)
            Positioned(
              left: 16,
              right: 16,
              bottom: 78 + bottomInset,
              child: const AudioMiniPlayerBar(),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 12 + bottomInset,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
                boxShadow: tokens.navShadow,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.navGlass,
                    borderRadius:
                        BorderRadius.circular(CloudAirTokens.radiusPill),
                    border: Border.all(color: tokens.hairline),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      for (final dest in destinations)
                        _FloatingNavItem(
                          icon: dest.iconForRole(role),
                          label: dest.labelForRole(l10n, role),
                          selected: dest == currentDestination,
                          badgeCount: dest == AppDestination.transfers
                              ? transferBadgeCount
                              : 0,
                          onTap: () => onSelectDestination(dest),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingNavItem extends StatelessWidget {
  const _FloatingNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final color = selected ? tokens.brandText : tokens.inkSecondary;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            decoration: BoxDecoration(
              color: selected ? tokens.brandSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _BadgedNavIcon(
                  icon: icon,
                  size: 20,
                  color: color,
                  badgeCount: badgeCount,
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabletPortraitShell extends StatelessWidget {
  const _TabletPortraitShell({
    required this.destinations,
    required this.currentDestination,
    required this.role,
    required this.transferBadgeCount,
    required this.hasMiniPlayer,
    required this.onSelectDestination,
    required this.child,
  });

  final List<AppDestination> destinations;
  final AppDestination currentDestination;
  final UserRole role;
  final int transferBadgeCount;
  final bool hasMiniPlayer;
  final ValueChanged<AppDestination> onSelectDestination;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final selectedIndex =
        destinations.indexOf(currentDestination).clamp(0, destinations.length - 1);

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              color: tokens.sidebar,
              border: Border(right: BorderSide(color: tokens.hairline)),
            ),
            child: SafeArea(
              right: false,
              child: NavigationRail(
              backgroundColor: Colors.transparent,
              selectedIndex: selectedIndex,
              labelType: NavigationRailLabelType.all,
              indicatorColor: tokens.brandSoft,
              leading: const Padding(
                padding: EdgeInsets.only(top: 12, bottom: 16),
                child: BrandMark(size: 36),
              ),
              selectedIconTheme: IconThemeData(color: tokens.brandText),
              unselectedIconTheme: IconThemeData(color: tokens.inkSecondary),
              selectedLabelTextStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: tokens.brandText,
              ),
              unselectedLabelTextStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: tokens.inkSecondary,
              ),
              onDestinationSelected: (idx) =>
                  onSelectDestination(destinations[idx]),
              destinations: [
                for (final dest in destinations)
                  NavigationRailDestination(
                    icon: _BadgedNavIcon(
                      icon: dest.iconForRole(role),
                      size: 20,
                      color: dest == currentDestination
                          ? tokens.brandText
                          : tokens.inkSecondary,
                      badgeCount: dest == AppDestination.transfers
                          ? transferBadgeCount
                          : 0,
                    ),
                    label: Text(dest.labelForRole(l10n, role)),
                  ),
              ],
            ),
            ),
          ),
          Expanded(
            child: _TabletContentWithMiniPlayer(
              hasMiniPlayer: hasMiniPlayer,
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _TabletLandscapeShell extends StatelessWidget {
  const _TabletLandscapeShell({
    required this.destinations,
    required this.currentDestination,
    required this.role,
    required this.username,
    required this.serverName,
    required this.transferBadgeCount,
    required this.hasMiniPlayer,
    required this.onSelectDestination,
    required this.child,
  });

  final List<AppDestination> destinations;
  final AppDestination currentDestination;
  final UserRole role;
  final String username;
  final String serverName;
  final int transferBadgeCount;
  final bool hasMiniPlayer;
  final ValueChanged<AppDestination> onSelectDestination;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final avatarInitial =
        username.isNotEmpty ? username.characters.first.toUpperCase() : 'Z';
    final leftInset = MediaQuery.paddingOf(context).left;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: Row(
        children: [
          Container(
            width: 232 + leftInset,
            decoration: BoxDecoration(
              color: tokens.sidebar,
              border: Border(right: BorderSide(color: tokens.hairline)),
            ),
            child: SafeArea(
              right: false,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          const BrandMark(size: 32),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              l10n.appTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: tokens.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            flex: 0,
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 96),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.brandSoft,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                role.isAdmin ? l10n.roleAdmin : l10n.roleUser,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.brandText,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView.separated(
                        itemCount: destinations.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 4),
                        itemBuilder: (context, index) {
                          final dest = destinations[index];
                          final selected = dest == currentDestination;
                          final color =
                              selected ? tokens.brandText : tokens.inkSecondary;
                          return Material(
                            color: selected
                                ? tokens.brandSoft
                                : Colors.transparent,
                            borderRadius:
                                BorderRadius.circular(CloudAirTokens.radiusItem),
                            child: InkWell(
                              onTap: () => onSelectDestination(dest),
                              borderRadius: BorderRadius.circular(
                                  CloudAirTokens.radiusItem),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 11,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      dest.iconForRole(role),
                                      size: 19,
                                      color: color,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        dest.labelForRole(l10n, role),
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: selected
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                          color: selected
                                              ? tokens.brandText
                                              : tokens.ink,
                                        ),
                                      ),
                                    ),
                                    if (dest == AppDestination.transfers &&
                                        transferBadgeCount > 0)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: tokens.brand,
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                        child: Text(
                                          transferBadgeCount > 99
                                              ? '99+'
                                              : '$transferBadgeCount',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    Divider(color: tokens.hairline, height: 24),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 17,
                            backgroundColor: tokens.brand,
                            child: Text(
                              avatarInitial,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  username,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.ink,
                                  ),
                                ),
                                Text(
                                  serverName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: tokens.inkSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _TabletContentWithMiniPlayer(
              hasMiniPlayer: hasMiniPlayer,
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _TabletContentWithMiniPlayer extends StatelessWidget {
  const _TabletContentWithMiniPlayer({
    required this.hasMiniPlayer,
    required this.child,
  });

  final bool hasMiniPlayer;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: hasMiniPlayer ? 74 + bottomInset : 0,
            ),
            child: child,
          ),
        ),
        if (hasMiniPlayer)
          Positioned(
            left: 16,
            right: 16,
            bottom: 14 + bottomInset,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: const AudioMiniPlayerBar(),
              ),
            ),
          ),
      ],
    );
  }
}

class _BadgedNavIcon extends StatelessWidget {
  const _BadgedNavIcon({
    required this.icon,
    required this.size,
    required this.color,
    required this.badgeCount,
  });

  final IconData icon;
  final double size;
  final Color color;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    if (badgeCount <= 0) {
      return Icon(icon, size: size, color: color);
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon, size: size, color: color),
        Positioned(
          right: -9,
          top: -5,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
            decoration: BoxDecoration(
              color: tokens.brand,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Center(
              child: Text(
                badgeCount > 99 ? '99+' : '$badgeCount',
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  height: 1.1,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
