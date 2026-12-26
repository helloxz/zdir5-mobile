import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../data/account_repository.dart';

/// Cloud Air modal sheet enabling regular users (`role == 'user'`) to manage
/// their personal `/dav` WebDAV access, copy connection details, set a custom
/// password, or regenerate a dedicated WebDAV password.
class WebDavSettingsSheet extends ConsumerStatefulWidget {
  const WebDavSettingsSheet({
    super.key,
    required this.server,
  });

  final Server server;

  static Future<void> show({
    required BuildContext context,
    required Server server,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => WebDavSettingsSheet(server: server),
    );
  }

  @override
  ConsumerState<WebDavSettingsSheet> createState() =>
      _WebDavSettingsSheetState();
}

class _WebDavSettingsSheetState extends ConsumerState<WebDavSettingsSheet> {
  final _customPasswordController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _showPassword = false;
  bool _enabled = false;
  AccountWebDavInfo? _info;
  String? _loadError;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _customPasswordController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final info =
          await ref.read(accountRepositoryProvider).fetchWebDav(widget.server);
      if (!mounted) return;
      setState(() {
        _info = info;
        _enabled = info.webdavEnabled;
        _loading = false;
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _loadError = err.errorKey;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadError = 'ui.errors.network';
        _loading = false;
      });
    }
  }

  Future<void> _copy(String value, String toastText) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(toastText)),
    );
  }

  Future<void> _save({bool generate = false}) async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final customPwd = _customPasswordController.text.trim();

    if (!generate &&
        customPwd.isNotEmpty &&
        (customPwd.length < 8 || customPwd.length > 128)) {
      setState(() => _saveError = l10n.settingsPasswordLengthRule);
      return;
    }

    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      final updated = await ref.read(accountRepositoryProvider).updateWebDav(
            server: widget.server,
            webdavEnabled: _enabled,
            webdavPassword: customPwd.isNotEmpty ? customPwd : null,
            generate: generate,
          );
      if (!mounted) return;
      setState(() {
        _info = updated;
        _enabled = updated.webdavEnabled;
        _customPasswordController.clear();
        if (generate) _showPassword = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            generate ? l10n.webdavRegeneratedSuccess : l10n.webdavSavedSuccess,
          ),
        ),
      );
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _saveError = BackendErrorMapper.translate(err.errorKey, locale);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _saveError = l10n.networkError);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final endpoint = AccountWebDavInfo.endpointUrl(widget.server.baseUrl);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + bottomInset),
      child: SingleChildScrollView(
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
              l10n.webdavTitle,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: tokens.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.webdavSubtitle,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: tokens.inkSecondary,
              ),
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
              )
            else if (_loadError != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Column(
                  children: [
                    Text(
                      BackendErrorMapper.translate(_loadError!, locale),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: tokens.danger),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _load,
                      child: Text(l10n.retryAction),
                    ),
                  ],
                ),
              )
            else ...[
              // Endpoint, Username, and Password read-only info card
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: tokens.canvas,
                  borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
                  border: Border.all(color: tokens.hairline),
                ),
                child: Column(
                  children: [
                    _InfoCopyRow(
                      label: l10n.webdavEndpointLabel,
                      value: endpoint,
                      onCopy: () => _copy(endpoint, l10n.webdavCopiedEndpoint),
                    ),
                    Divider(height: 16, color: tokens.hairline),
                    _InfoCopyRow(
                      label: l10n.usernameLabel,
                      value: _info?.username ?? '',
                      onCopy: () => _copy(
                        _info?.username ?? '',
                        l10n.webdavCopiedUsername,
                      ),
                    ),
                    Divider(height: 16, color: tokens.hairline),
                    _PasswordCopyRow(
                      label: l10n.webdavPasswordLabel,
                      password: _info?.webdavPassword ?? '',
                      revealed: _showPassword,
                      unsetLabel: l10n.webdavPasswordUnset,
                      onToggleReveal: () =>
                          setState(() => _showPassword = !_showPassword),
                      onCopy: () => _copy(
                        _info?.webdavPassword ?? '',
                        l10n.webdavCopiedPassword,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Enable switch
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.webdavEnableLabel,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: tokens.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.webdavEnableHelp,
                          style: TextStyle(
                            fontSize: 12,
                            color: tokens.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: _enabled,
                    onChanged: (v) => setState(() => _enabled = v),
                  ),
                ],
              ),

              if (_enabled) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _customPasswordController,
                  maxLength: 128,
                  decoration: InputDecoration(
                    labelText: l10n.webdavCustomPasswordLabel,
                    hintText: l10n.webdavCustomPasswordHint,
                    counterText: '',
                  ),
                ),
              ],

              if (_saveError != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: tokens.danger.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _saveError!,
                    style: TextStyle(fontSize: 12, color: tokens.danger),
                  ),
                ),
              ],

              const SizedBox(height: 16),
              Row(
                children: [
                  if (_enabled) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed:
                            _saving ? null : () => _save(generate: true),
                        icon: const Icon(LucideIcons.refreshCw, size: 15),
                        label: Text(l10n.webdavRegenerateButton),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : () => _save(generate: false),
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(l10n.saveAction),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoCopyRow extends StatelessWidget {
  const _InfoCopyRow({
    required this.label,
    required this.value,
    required this.onCopy,
  });

  final String label;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 11, color: tokens.inkSecondary),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w500,
                  color: tokens.ink,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: value.isEmpty ? null : onCopy,
          icon: Icon(LucideIcons.copy, size: 16, color: tokens.brand),
        ),
      ],
    );
  }
}

class _PasswordCopyRow extends StatelessWidget {
  const _PasswordCopyRow({
    required this.label,
    required this.password,
    required this.revealed,
    required this.unsetLabel,
    required this.onToggleReveal,
    required this.onCopy,
  });

  final String label;
  final String password;
  final bool revealed;
  final String unsetLabel;
  final VoidCallback onToggleReveal;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final hasPassword = password.isNotEmpty;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 11, color: tokens.inkSecondary),
              ),
              const SizedBox(height: 2),
              Text(
                hasPassword
                    ? (revealed ? password : '••••••••••••')
                    : unsetLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontFamily: hasPassword ? 'monospace' : null,
                  color: hasPassword ? tokens.ink : tokens.inkTertiary,
                ),
              ),
            ],
          ),
        ),
        if (hasPassword) ...[
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onToggleReveal,
            icon: Icon(
              revealed ? LucideIcons.eyeOff : LucideIcons.eye,
              size: 16,
              color: tokens.inkSecondary,
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onCopy,
            icon: Icon(LucideIcons.copy, size: 16, color: tokens.brand),
          ),
        ],
      ],
    );
  }
}
