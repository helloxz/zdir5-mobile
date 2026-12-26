import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/storage/preferences_service.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/auth_models.dart';
import '../../../shared/widgets/brand_mark.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import '../../servers/presentation/server_form_sheet.dart';
import '../../servers/presentation/server_list_sheet.dart';
import 'auth_controller.dart';

/// Primary sign-in screen supporting multi-server selection, username/password
/// authentication, and one-time graphical captcha verification.
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _captchaController = TextEditingController();

  bool _obscurePassword = true;
  bool _submitting = false;
  bool _captchaLoading = false;
  String? _captchaErrorKey;
  CaptchaChallenge? _captcha;
  Uint8List? _captchaBytes;
  String? _formErrorKey;
  int? _retryAfterSeconds;
  int? _boundServerId;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _captchaController.dispose();
    super.dispose();
  }

  void _syncServerSelection(Server? server) {
    if (server?.id == _boundServerId) return;
    _boundServerId = server?.id;
    _captcha = null;
    _captchaBytes = null;
    _captchaErrorKey = null;
    _formErrorKey = null;
    _retryAfterSeconds = null;
    _captchaController.clear();
    _usernameController.text = server?.username ?? '';
    _passwordController.clear();
    _obscurePassword = true;
    if (server != null) {
      Future.microtask(() => _loadCaptcha(server));
    }
  }

  Future<void> _loadCaptcha(Server server) async {
    if (!mounted) return;
    setState(() {
      _captchaLoading = true;
      _captchaErrorKey = null;
      _captchaController.clear();
    });

    try {
      final challenge =
          await ref.read(authRepositoryProvider).fetchCaptcha(server);
      if (!mounted || _boundServerId != server.id) return;
      final decoded = challenge.decodeImageBytes();
      setState(() {
        _captcha = challenge;
        _captchaBytes = decoded;
        _captchaLoading = false;
        _captchaErrorKey =
            decoded == null ? 'ui.errors.invalid_response' : null;
      });
    } on ApiException catch (err) {
      if (!mounted || _boundServerId != server.id) return;
      setState(() {
        _captcha = null;
        _captchaBytes = null;
        _captchaLoading = false;
        _captchaErrorKey = err.errorKey;
      });
    } catch (_) {
      if (!mounted || _boundServerId != server.id) return;
      setState(() {
        _captcha = null;
        _captchaBytes = null;
        _captchaLoading = false;
        _captchaErrorKey = 'ui.errors.network';
      });
    }
  }

  Future<void> _submit(Server? server) async {
    final l10n = AppLocalizations.of(context);
    if (server == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.validationSelectServer)),
      );
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_captcha == null || _captcha!.id.isEmpty) {
      await _loadCaptcha(server);
      return;
    }

    setState(() {
      _submitting = true;
      _formErrorKey = null;
      _retryAfterSeconds = null;
    });

    try {
      await ref.read(authControllerProvider.notifier).signIn(
            username: _usernameController.text,
            password: _passwordController.text,
            captchaId: _captcha!.id,
            captchaCode: _captchaController.text,
          );
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _formErrorKey = err.errorKey;
        _retryAfterSeconds = err.retryAfterSeconds;
      });
      // Zdir5 consumes the graphical captcha on every attempt; always refresh on failure.
      await _loadCaptcha(server);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _formErrorKey = 'ui.errors.network';
      });
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _cycleTheme() async {
    final current = ref.read(themeModeProvider);
    final next = switch (current) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
    await ref.read(themeModeProvider.notifier).setThemeMode(next);
  }

  Future<void> _toggleLanguage(Locale activeLocale) async {
    final next = activeLocale.languageCode.startsWith('zh')
        ? AppLocalePreference.en
        : AppLocalePreference.zh;
    await ref.read(localePreferenceProvider.notifier).setLocalePreference(next);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final authState = ref.watch(authControllerProvider);
    final themeMode = ref.watch(themeModeProvider);
    final server = authState.server;

    _syncServerSelection(server);

    final themeIcon = switch (themeMode) {
      ThemeMode.light => LucideIcons.sun,
      ThemeMode.dark => LucideIcons.moon,
      ThemeMode.system => LucideIcons.monitorSmartphone,
    };

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: Column(
          children: [
            // Top utility bar for instant theme & language switching
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _HeaderPillButton(
                    icon: LucideIcons.languages,
                    label: locale.languageCode.startsWith('zh') ? 'EN' : '中文',
                    onTap: () => _toggleLanguage(locale),
                  ),
                  const SizedBox(width: 8),
                  _HeaderPillButton(
                    icon: themeIcon,
                    onTap: _cycleTheme,
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Center(child: BrandMark(size: 56)),
                        const SizedBox(height: 16),
                        Text(
                          l10n.loginTitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                            color: tokens.ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          l10n.loginSubtitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: tokens.inkSecondary,
                          ),
                        ),
                        if (authState.sessionExpiredNotice) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.warning.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(
                                  CloudAirTokens.radiusItem),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  LucideIcons.clockAlert,
                                  size: 16,
                                  color: tokens.warning,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    l10n.sessionExpiredBanner,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: tokens.warning,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 22),

                        // Server selector card
                        CloudAirCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: InkWell(
                            onTap: () async {
                              if (server == null) {
                                final created =
                                    await ServerFormSheet.show(context);
                                if (created != null && mounted) {
                                  await ref
                                      .read(authControllerProvider.notifier)
                                      .syncAfterServerMutation(
                                        preferredServer: created,
                                      );
                                }
                              } else {
                                await ServerListSheet.show(context);
                              }
                            },
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: tokens.brandSoft,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    server == null
                                        ? LucideIcons.plus
                                        : LucideIcons.server,
                                    size: 19,
                                    color: tokens.brand,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        server?.name ?? l10n.serverSectionTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: tokens.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      if (server != null)
                                        Text(
                                          server.baseUrl,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: tokens.inkSecondary,
                                          ),
                                        )
                                      else
                                        Text(
                                          l10n.serverEmptySubtitle,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: tokens.inkSecondary,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Text(
                                  server == null
                                      ? l10n.serverAddTitle
                                      : l10n.serverManageAction,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.brandText,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  LucideIcons.chevronRight,
                                  size: 16,
                                  color: tokens.brandText,
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Credentials & captcha form card (shown only when a server is selected)
                        if (server != null) ...[
                          const SizedBox(height: 16),
                          CloudAirCard(
                            padding: const EdgeInsets.all(20),
                            child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  TextFormField(
                                    controller: _usernameController,
                                    enabled: !_submitting,
                                    autocorrect: false,
                                    textInputAction: TextInputAction.next,
                                    validator: (v) =>
                                        (v == null || v.trim().isEmpty)
                                            ? l10n.validationRequired
                                            : null,
                                    decoration: InputDecoration(
                                      labelText: l10n.usernameLabel,
                                      hintText: l10n.usernameHint,
                                      prefixIcon: const Icon(
                                        LucideIcons.userRound,
                                        size: 18,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  TextFormField(
                                    controller: _passwordController,
                                    enabled: !_submitting,
                                    obscureText: _obscurePassword,
                                    textInputAction: TextInputAction.next,
                                    validator: (v) => (v == null || v.isEmpty)
                                        ? l10n.validationRequired
                                        : null,
                                    decoration: InputDecoration(
                                      labelText: l10n.passwordLabel,
                                      hintText: l10n.passwordHint,
                                      prefixIcon: const Icon(
                                        LucideIcons.lock,
                                        size: 18,
                                      ),
                                      suffixIcon: IconButton(
                                        onPressed: () => setState(() {
                                          _obscurePassword = !_obscurePassword;
                                        }),
                                        icon: Icon(
                                          _obscurePassword
                                              ? LucideIcons.eye
                                              : LucideIcons.eyeOff,
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                  ),

                                  const SizedBox(height: 14),

                                  // Graphical Captcha Row
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          controller: _captchaController,
                                          enabled: !_submitting,
                                          autocorrect: false,
                                          textInputAction: TextInputAction.done,
                                          onFieldSubmitted: (_) =>
                                              _submit(server),
                                          validator: (v) =>
                                              (v == null || v.trim().isEmpty)
                                                  ? l10n.validationRequired
                                                  : null,
                                          decoration: InputDecoration(
                                            labelText: l10n.captchaLabel,
                                            hintText: l10n.captchaHint,
                                            prefixIcon: const Icon(
                                              LucideIcons.shieldCheck,
                                              size: 18,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      _CaptchaTile(
                                        loading: _captchaLoading,
                                        bytes: _captchaBytes,
                                        hasServer: true,
                                        hasError: _captchaErrorKey != null,
                                        onTap: _captchaLoading
                                            ? null
                                            : () => _loadCaptcha(server),
                                      ),
                                    ],
                                  ),

                                  if (_captchaErrorKey != null) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      BackendErrorMapper.translate(
                                        _captchaErrorKey!,
                                        locale,
                                      ),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: tokens.danger,
                                      ),
                                    ),
                                  ],

                                  if (_formErrorKey != null) ...[
                                    const SizedBox(height: 14),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: tokens.danger
                                            .withValues(alpha: 0.11),
                                        borderRadius: BorderRadius.circular(
                                            CloudAirTokens.radiusItem),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            LucideIcons.circleAlert,
                                            size: 16,
                                            color: tokens.danger,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              BackendErrorMapper.translate(
                                                _formErrorKey!,
                                                locale,
                                                retryAfterSeconds:
                                                    _retryAfterSeconds,
                                              ),
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: tokens.danger,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],

                                  const SizedBox(height: 20),
                                  FilledButton(
                                    onPressed: _submitting
                                        ? null
                                        : () => _submit(server),
                                    child: _submitting
                                        ? Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              const SizedBox(
                                                width: 16,
                                                height: 16,
                                                child: CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Text(l10n.signingIn),
                                            ],
                                          )
                                        : Text(l10n.signInButton),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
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

class _HeaderPillButton extends StatelessWidget {
  const _HeaderPillButton({
    required this.icon,
    this.label,
    required this.onTap,
  });

  final IconData icon;
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Material(
      color: tokens.surface,
      borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: label != null ? 12 : 10,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
            border: Border.all(color: tokens.hairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: tokens.ink),
              if (label != null) ...[
                const SizedBox(width: 5),
                Text(
                  label!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tokens.ink,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CaptchaTile extends StatelessWidget {
  const _CaptchaTile({
    required this.loading,
    required this.bytes,
    required this.hasServer,
    required this.hasError,
    required this.onTap,
  });

  final bool loading;
  final Uint8List? bytes;
  final bool hasServer;
  final bool hasError;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);

    return Tooltip(
      message: l10n.captchaRefreshTooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
        child: Container(
          width: 132,
          height: 52,
          decoration: BoxDecoration(
            color: bytes != null
                ? const Color(0xFFF5F7FB)
                : tokens.surfaceVariant,
            borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
            border: Border.all(color: tokens.hairline),
          ),
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.center,
          child: loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : bytes != null
                  ? Image.memory(
                      bytes!,
                      fit: BoxFit.contain,
                      width: 132,
                      height: 52,
                      gaplessPlayback: true,
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          LucideIcons.refreshCw,
                          size: 15,
                          color: hasError ? tokens.danger : tokens.inkSecondary,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hasServer ? l10n.captchaLoadFailed : '—',
                          style: TextStyle(
                            fontSize: 11,
                            color:
                                hasError ? tokens.danger : tokens.inkSecondary,
                          ),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }
}
