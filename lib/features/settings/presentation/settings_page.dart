import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/security/app_lock_controller.dart';
import '../../../core/security/biometric_auth_service.dart';
import '../../../core/storage/preferences_service.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import '../../account/presentation/webdav_settings_sheet.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../servers/presentation/server_list_sheet.dart';
import '../../update/presentation/app_update_dialog.dart';
import 'change_password_sheet.dart';

/// Settings and account page adapting cleanly between administrator and
/// regular user roles, offering personal WebDAV config (regular user only),
/// password changes, local cache statistics & cleanup, theme/language, and
/// multi-server switching.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  int? _cacheBytes;
  bool _clearingCache = false;
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    _loadCacheStats();
  }

  Future<void> _loadCacheStats() async {
    try {
      final thumbBytes =
          await ref.read(thumbnailCacheServiceProvider).calculateDiskBytes();
      final previewBytes =
          await ref.read(previewRepositoryProvider).calculateTempCacheBytes();
      final vaultBytes =
          await ref.read(vaultCacheServiceProvider).calculateBytes();
      if (!mounted) return;
      setState(() => _cacheBytes = thumbBytes + previewBytes + vaultBytes);
    } catch (_) {
      if (!mounted) return;
      setState(() => _cacheBytes = 0);
    }
  }

  Future<void> _confirmClearCache() async {
    if (_clearingCache) return;
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.settingsClearCacheTitle),
        content: Text(l10n.settingsClearCacheConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancelAction),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: tokens.brand),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.confirmAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _clearingCache = true);
    try {
      await ref.read(thumbnailCacheServiceProvider).clearAll();
      await ref.read(previewRepositoryProvider).clearTempCache();
      await ref.read(vaultCacheServiceProvider).clearAll();
      await _loadCacheStats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.settingsCacheCleared)),
      );
    } finally {
      if (mounted) setState(() => _clearingCache = false);
    }
  }

  Future<void> _openChangePassword(Server server) async {
    final l10n = AppLocalizations.of(context);
    final changed = await ChangePasswordSheet.show(
      context: context,
      server: server,
    );
    if (changed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.settingsPasswordChanged)),
      );
    }
  }

  Future<void> _confirmSignOut(String serverName) async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.signOutConfirmTitle),
        content: Text(l10n.signOutConfirmMessage(serverName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancelAction),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: tokens.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.signOutButton),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(authControllerProvider.notifier).signOut();
    }
  }

  Future<void> _pickTheme() async {
    final l10n = AppLocalizations.of(context);
    final current = ref.read(themeModeProvider);
    final chosen = await showModalBottomSheet<ThemeMode>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (ctx) => _OptionPickerSheet<ThemeMode>(
        title: l10n.settingsTheme,
        current: current,
        options: [
          (ThemeMode.system, l10n.themeSystem, LucideIcons.monitorSmartphone),
          (ThemeMode.light, l10n.themeLight, LucideIcons.sun),
          (ThemeMode.dark, l10n.themeDark, LucideIcons.moon),
        ],
      ),
    );
    if (chosen != null) {
      await ref.read(themeModeProvider.notifier).setThemeMode(chosen);
    }
  }

  Future<void> _pickLanguage() async {
    final l10n = AppLocalizations.of(context);
    final current = ref.read(localePreferenceProvider);
    final chosen = await showModalBottomSheet<AppLocalePreference>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (ctx) => _OptionPickerSheet<AppLocalePreference>(
        title: l10n.settingsLanguage,
        current: current,
        options: [
          (
            AppLocalePreference.system,
            l10n.languageSystem,
            LucideIcons.globe,
          ),
          (AppLocalePreference.zh, l10n.languageZh, LucideIcons.languages),
          (AppLocalePreference.en, l10n.languageEn, LucideIcons.languages),
        ],
      ),
    );
    if (chosen != null) {
      await ref
          .read(localePreferenceProvider.notifier)
          .setLocalePreference(chosen);
    }
  }

  Future<void> _pickBiometricLock(bool isAdmin) async {
    final l10n = AppLocalizations.of(context);
    final current = ref.read(appLockControllerProvider).mode;
    final options = <(BiometricLockMode, String, IconData)>[
      (BiometricLockMode.off, l10n.biometricModeOff, LucideIcons.lockOpen),
      if (isAdmin)
        (
          BiometricLockMode.vaultOnly,
          l10n.biometricModeVaultOnly,
          LucideIcons.shield,
        ),
      (
        BiometricLockMode.appWide,
        l10n.biometricModeAppWide,
        LucideIcons.fingerprint,
      ),
    ];

    final chosen = await showModalBottomSheet<BiometricLockMode>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (ctx) => _OptionPickerSheet<BiometricLockMode>(
        title: l10n.settingsBiometricLockTitle,
        current: current,
        options: options,
      ),
    );
    if (chosen == null || chosen == current || !mounted) return;

    final ok = await ref.read(appLockControllerProvider.notifier).setMode(
          chosen,
          messages: BiometricPromptMessages.fromL10n(
            l10n,
            reason: l10n.biometricPromptSettings,
          ),
        );
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.biometricUnavailableOrCancelled),
          backgroundColor: context.cloudAir.danger,
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.settingsBiometricUpdated)),
    );
  }

  Future<void> _checkForUpdates() async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    try {
      final result = await ref.read(appUpdateServiceProvider).checkForUpdate();
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      if (result.hasUpdate) {
        await AppUpdateDialog.show(
          context: context,
          result: result,
          allowSkip: true,
        );
      } else {
        final normalized = result.currentVersion.startsWith('v') ||
                result.currentVersion.startsWith('V')
            ? result.currentVersion.substring(1)
            : result.currentVersion;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.updateAlreadyLatest(normalized))),
        );
      }
    } catch (_) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.updateCheckFailed),
          backgroundColor: context.cloudAir.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final authState = ref.watch(authControllerProvider);
    final themeMode = ref.watch(themeModeProvider);
    final localePref = ref.watch(localePreferenceProvider);
    final biometricMode = ref.watch(
      appLockControllerProvider.select((s) => s.mode),
    );
    final telemetryEnabled = ref.watch(telemetryEnabledProvider);
    final rawVersion = ref.watch(appVersionProvider).valueOrNull?.trim();
    final supportsAppUpdate =
        ref.watch(appUpdateServiceProvider).isSupportedPlatform;

    final user = authState.user;
    final server = authState.server;
    final isRegularUser = authState.isRegularUser;
    final username = user?.username ?? '—';
    final avatarInitial =
        username.isNotEmpty ? username.characters.first.toUpperCase() : 'Z';

    final themeLabel = switch (themeMode) {
      ThemeMode.system => l10n.themeSystem,
      ThemeMode.light => l10n.themeLight,
      ThemeMode.dark => l10n.themeDark,
    };
    final languageLabel = switch (localePref) {
      AppLocalePreference.system => l10n.languageSystem,
      AppLocalePreference.zh => l10n.languageZh,
      AppLocalePreference.en => l10n.languageEn,
    };
    final biometricLabel = switch (biometricMode) {
      BiometricLockMode.off => l10n.biometricModeOff,
      BiometricLockMode.vaultOnly => isRegularUser
          ? l10n.biometricModeOff
          : l10n.biometricModeVaultOnly,
      BiometricLockMode.appWide => l10n.biometricModeAppWide,
    };
    final cacheLabel = _clearingCache
        ? l10n.settingsClearingCache
        : (_cacheBytes == null ? '...' : Formatters.fileSize(_cacheBytes!));

    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              Text(
                isRegularUser ? l10n.accountTitle : l10n.settingsTitle,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 16),

              // Active profile & server card
              CloudAirCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: tokens.brand,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        avatarInitial,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  username,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: tokens.ink,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.brandSoft,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  isRegularUser
                                      ? l10n.roleUser
                                      : l10n.roleAdmin,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.brandText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            server?.baseUrl ?? '—',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: tokens.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => ServerListSheet.show(context),
                      child: Text(l10n.settingsSwitchServer),
                    ),
                  ],
                ),
              ),

              // Account & Security (Personal WebDAV for regular users + Change Password for all)
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 8),
                child: Text(
                  l10n.settingsAccountSection,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tokens.inkSecondary,
                  ),
                ),
              ),
              CloudAirCard(
                child: Column(
                  children: [
                    if (isRegularUser && server != null) ...[
                      _SettingsRow(
                        icon: LucideIcons.hardDrive,
                        title: l10n.webdavTitle,
                        value: '/dav',
                        onTap: () => WebDavSettingsSheet.show(
                          context: context,
                          server: server,
                        ),
                      ),
                      Divider(height: 1, color: tokens.hairline),
                    ],
                    if (server != null) ...[
                      _SettingsRow(
                        icon: LucideIcons.keyRound,
                        title: l10n.settingsChangePasswordTitle,
                        value: '',
                        onTap: () => _openChangePassword(server),
                      ),
                      Divider(height: 1, color: tokens.hairline),
                    ],
                    _SettingsRow(
                      icon: LucideIcons.fingerprint,
                      title: l10n.settingsBiometricLockTitle,
                      value: biometricLabel,
                      onTap: () => _pickBiometricLock(!isRegularUser),
                    ),
                  ],
                ),
              ),

              // Appearance & Language
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 8),
                child: Text(
                  l10n.settingsAppearance,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tokens.inkSecondary,
                  ),
                ),
              ),
              CloudAirCard(
                child: Column(
                  children: [
                    _SettingsRow(
                      icon: LucideIcons.sunMoon,
                      title: l10n.settingsTheme,
                      value: themeLabel,
                      onTap: _pickTheme,
                    ),
                    Divider(height: 1, color: tokens.hairline),
                    _SettingsRow(
                      icon: LucideIcons.languages,
                      title: l10n.settingsLanguage,
                      value: languageLabel,
                      onTap: _pickLanguage,
                    ),
                  ],
                ),
              ),

              // Servers & Local Cache
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 8),
                child: Text(
                  l10n.settingsServers,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tokens.inkSecondary,
                  ),
                ),
              ),
              CloudAirCard(
                child: Column(
                  children: [
                    _SettingsRow(
                      icon: LucideIcons.server,
                      title: l10n.settingsCurrentServer,
                      value: server?.name ?? '—',
                      onTap: () => ServerListSheet.show(context),
                    ),
                    Divider(height: 1, color: tokens.hairline),
                    _SettingsRow(
                      icon: LucideIcons.eraser,
                      title: l10n.settingsLocalCache,
                      value: cacheLabel,
                      onTap: _confirmClearCache,
                    ),
                  ],
                ),
              ),

              // Privacy
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 8),
                child: Text(
                  l10n.settingsPrivacy,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tokens.inkSecondary,
                  ),
                ),
              ),
              CloudAirCard(
                child: _SettingsSwitchRow(
                  icon: LucideIcons.shield,
                  title: l10n.settingsTelemetryTitle,
                  subtitle: l10n.settingsTelemetrySubtitle,
                  value: telemetryEnabled,
                  onChanged: (enabled) => ref
                      .read(telemetryEnabledProvider.notifier)
                      .setEnabled(enabled),
                ),
              ),

              if (supportsAppUpdate) ...[
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.only(left: 6, bottom: 8),
                  child: Text(
                    l10n.settingsAboutSection,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: tokens.inkSecondary,
                    ),
                  ),
                ),
                CloudAirCard(
                  child: _SettingsRow(
                    icon: LucideIcons.arrowUpCircle,
                    title: l10n.settingsCheckUpdateTitle,
                    value: _checkingUpdate
                        ? l10n.settingsCheckingUpdate
                        : (rawVersion != null && rawVersion.isNotEmpty
                            ? (rawVersion.startsWith('v')
                                ? rawVersion
                                : 'v$rawVersion')
                            : ''),
                    onTap: _checkForUpdates,
                  ),
                ),
              ],

              const SizedBox(height: 24),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: tokens.danger,
                  side: BorderSide(color: tokens.danger.withValues(alpha: 0.3)),
                ),
                onPressed: () =>
                    _confirmSignOut(server?.name ?? l10n.appTitle),
                icon: const Icon(LucideIcons.logOut, size: 17),
                label: Text(l10n.signOutButton),
              ),
              const SizedBox(height: 18),
              Text(
                (rawVersion != null && rawVersion.isNotEmpty)
                    ? (rawVersion.startsWith('v')
                        ? '${l10n.appTitle} · $rawVersion'
                        : '${l10n.appTitle} · v$rawVersion')
                    : l10n.appTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: tokens.inkTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 18, color: tokens.inkSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: tokens.ink,
                ),
              ),
            ),
            if (value.isNotEmpty) ...[
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  color: tokens.inkSecondary,
                ),
              ),
              const SizedBox(width: 4),
            ],
            Icon(
              LucideIcons.chevronRight,
              size: 16,
              color: tokens.inkTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsSwitchRow extends StatelessWidget {
  const _SettingsSwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: tokens.inkSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: tokens.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: tokens.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch.adaptive(
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _OptionPickerSheet<T> extends StatelessWidget {
  const _OptionPickerSheet({
    required this.title,
    required this.current,
    required this.options,
  });

  final String title;
  final T current;
  final List<(T, String, IconData)> options;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.inkTertiary.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: tokens.ink,
              ),
            ),
            const SizedBox(height: 12),
            for (final (val, label, icon) in options)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: val == current
                      ? tokens.brandSoft
                      : tokens.surfaceVariant.withValues(alpha: 0.55),
                  borderRadius:
                      BorderRadius.circular(CloudAirTokens.radiusItem),
                  child: InkWell(
                    borderRadius:
                        BorderRadius.circular(CloudAirTokens.radiusItem),
                    onTap: () => Navigator.of(context).pop(val),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            icon,
                            size: 18,
                            color: val == current
                                ? tokens.brandText
                                : tokens.inkSecondary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: val == current
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: val == current
                                    ? tokens.brandText
                                    : tokens.ink,
                              ),
                            ),
                          ),
                          if (val == current)
                            Icon(
                              LucideIcons.check,
                              size: 18,
                              color: tokens.brand,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
