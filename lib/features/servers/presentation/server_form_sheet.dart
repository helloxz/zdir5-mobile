import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../core/utils/url_normalizer.dart';

/// Modal sheet for creating or editing a Zdir5 server connection profile,
/// including live connectivity and initialization probing.
class ServerFormSheet extends ConsumerStatefulWidget {
  const ServerFormSheet({
    super.key,
    this.existing,
  });

  final Server? existing;

  /// Opens the sheet and returns the created/updated [Server] if saved.
  static Future<Server?> show(BuildContext context, {Server? existing}) {
    return showModalBottomSheet<Server>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ServerFormSheet(existing: existing),
    );
  }

  @override
  ConsumerState<ServerFormSheet> createState() => _ServerFormSheetState();
}

class _ServerFormSheetState extends ConsumerState<ServerFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _urlController;

  bool _testing = false;
  bool _saving = false;
  String? _testMessage;
  bool _testSuccess = false;
  bool _testWarning = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
    _urlController = TextEditingController(text: widget.existing?.baseUrl ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  String? _validateUrl(String? raw, AppLocalizations l10n) {
    final result = ServerUrlNormalizer.normalize(raw ?? '');
    if (result.isValid) return null;
    return switch (result.errorCode!) {
      UrlValidationError.empty => l10n.validationUrlEmpty,
      UrlValidationError.invalidFormat => l10n.validationUrlInvalid,
      UrlValidationError.unsupportedScheme => l10n.validationUrlScheme,
    };
  }

  Future<void> _testConnection() async {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final normalized = ServerUrlNormalizer.normalize(_urlController.text);
    if (!normalized.isValid) {
      _formKey.currentState?.validate();
      return;
    }

    setState(() {
      _testing = true;
      _testMessage = null;
      _testSuccess = false;
      _testWarning = false;
    });

    try {
      final session = await ref
          .read(authRepositoryProvider)
          .probeServer(normalized.normalizedUrl!);
      if (!mounted) return;
      setState(() {
        _testing = false;
        _testSuccess = session.initialized;
        _testWarning = !session.initialized;
        _testMessage = session.initialized
            ? l10n.serverTestSuccess
            : l10n.serverTestNotInitialized;
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _testSuccess = false;
        _testWarning = false;
        _testMessage = BackendErrorMapper.translate(
          err.errorKey,
          locale,
          retryAfterSeconds: err.retryAfterSeconds,
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _testSuccess = false;
        _testWarning = false;
        _testMessage = l10n.networkError;
      });
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final normalized = ServerUrlNormalizer.normalize(_urlController.text);
    if (!normalized.isValid) return;

    final rawName = _nameController.text.trim();
    final derivedName = rawName.isNotEmpty
        ? rawName
        : (Uri.tryParse(normalized.normalizedUrl!)?.host ?? 'Zdir5');

    setState(() => _saving = true);
    try {
      final repo = ref.read(serverRepositoryProvider);
      Server? saved;
      if (widget.existing == null) {
        saved = await repo.addServer(
          name: derivedName,
          baseUrl: normalized.normalizedUrl!,
        );
      } else {
        saved = await repo.updateServer(
          existing: widget.existing!,
          name: derivedName,
          baseUrl: normalized.normalizedUrl!,
          username: widget.existing!.username,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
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
              const SizedBox(height: 16),
              Text(
                widget.existing == null
                    ? l10n.serverAddTitle
                    : l10n.serverEditTitle,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameController,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: l10n.serverNameLabel,
                  hintText: l10n.serverNameHint,
                  prefixIcon: const Icon(LucideIcons.server, size: 18),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _urlController,
                keyboardType: TextInputType.url,
                autocorrect: false,
                textInputAction: TextInputAction.done,
                validator: (value) => _validateUrl(value, l10n),
                decoration: InputDecoration(
                  labelText: l10n.serverUrlLabel,
                  hintText: l10n.serverUrlHint,
                  helperText: l10n.serverUrlHelper,
                  prefixIcon: const Icon(LucideIcons.globe, size: 18),
                ),
              ),
              if (_testMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: (_testSuccess
                            ? tokens.success
                            : _testWarning
                                ? tokens.warning
                                : tokens.danger)
                        .withValues(alpha: 0.12),
                    borderRadius:
                        BorderRadius.circular(CloudAirTokens.radiusItem),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _testSuccess
                            ? LucideIcons.circleCheck
                            : LucideIcons.circleAlert,
                        size: 16,
                        color: _testSuccess
                            ? tokens.success
                            : _testWarning
                                ? tokens.warning
                                : tokens.danger,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _testMessage!,
                          style: TextStyle(
                            fontSize: 13,
                            color: _testSuccess
                                ? tokens.success
                                : _testWarning
                                    ? tokens.warning
                                    : tokens.danger,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _testing || _saving ? null : _testConnection,
                      icon: _testing
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(LucideIcons.wifi, size: 16),
                      label: Text(
                        _testing ? l10n.serverTesting : l10n.serverTestConnection,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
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
          ),
        ),
      ),
    );
  }
}
