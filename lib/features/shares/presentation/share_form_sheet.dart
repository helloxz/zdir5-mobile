import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/share_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../auth/presentation/auth_controller.dart';
import 'shares_controller.dart';

enum _ExpiryPreset { permanent, oneDay, sevenDays, thirtyDays, custom }

/// Cloud Air modal sheet for creating a new share link or editing an existing
/// share's remark, description, access password, and expiration timestamp.
class ShareFormSheet extends ConsumerStatefulWidget {
  const ShareFormSheet({
    super.key,
    required this.storageId,
    required this.targetPath,
    required this.targetName,
    this.existing,
  });

  final int storageId;
  final String targetPath;
  final String targetName;
  final ShareItem? existing;

  /// Opens the create/edit share sheet and returns the created/updated [ShareItem].
  static Future<ShareItem?> show({
    required BuildContext context,
    required int storageId,
    required String targetPath,
    required String targetName,
    ShareItem? existing,
  }) {
    return showModalBottomSheet<ShareItem>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ShareFormSheet(
        storageId: storageId,
        targetPath: targetPath,
        targetName: targetName,
        existing: existing,
      ),
    );
  }

  @override
  ConsumerState<ShareFormSheet> createState() => _ShareFormSheetState();
}

class _ShareFormSheetState extends ConsumerState<ShareFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late final TextEditingController _passwordController;

  late bool _passwordEnabled;
  late _ExpiryPreset _expiryPreset;
  DateTime? _customExpiry;
  bool _expiryDirty = false;
  bool _saving = false;
  String? _errorMessage;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _descController = TextEditingController(text: existing?.description ?? '');
    _passwordController = TextEditingController(text: existing?.password ?? '');
    _passwordEnabled = existing?.hasPassword ?? false;
    if (existing?.expiresAt != null) {
      _expiryPreset = _ExpiryPreset.custom;
      _customExpiry = existing!.expiresAt;
    } else {
      _expiryPreset = _ExpiryPreset.sevenDays;
      if (_isEditing) _expiryPreset = _ExpiryPreset.permanent;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _selectExpiryPreset(_ExpiryPreset preset) {
    setState(() {
      _expiryPreset = preset;
      _expiryDirty = true;
    });
  }

  DateTime? _resolveExpiresAt() {
    final now = DateTime.now();
    // Share expirations have minute precision, so relative presets start from
    // the current minute instead of carrying hidden seconds into the payload.
    final minuteNow = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
    );
    return switch (_expiryPreset) {
      _ExpiryPreset.permanent => null,
      _ExpiryPreset.oneDay => minuteNow.add(const Duration(days: 1)),
      _ExpiryPreset.sevenDays => minuteNow.add(const Duration(days: 7)),
      _ExpiryPreset.thirtyDays => minuteNow.add(const Duration(days: 30)),
      _ExpiryPreset.custom => _customExpiry,
    };
  }

  Future<void> _pickCustomDate() async {
    final now = DateTime.now();
    final initial =
        (_customExpiry != null && _customExpiry!.isAfter(now))
            ? _customExpiry!
            : now.add(const Duration(days: 7));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365 * 5)),
    );
    if (picked != null && mounted) {
      setState(() {
        _customExpiry = DateTime(picked.year, picked.month, picked.day, 23, 59);
        _expiryPreset = _ExpiryPreset.custom;
        _expiryDirty = true;
      });
    }
  }

  Future<void> _submit() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);

    final resolvedExpiry = _resolveExpiresAt();
    if (_expiryPreset == _ExpiryPreset.custom &&
        (resolvedExpiry == null || !resolvedExpiry.isAfter(DateTime.now()))) {
      setState(() => _errorMessage = l10n.sharesExpiryInvalid);
      return;
    }

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      final controller = ref.read(sharesControllerProvider.notifier);
      final passwordValue =
          _passwordEnabled ? _passwordController.text.trim() : '';

      final ShareItem result;
      if (_isEditing) {
        result = await controller.updateShare(
          id: widget.existing!.id,
          name: _nameController.text.trim(),
          description: _descController.text.trim(),
          password: passwordValue,
          expiresAt: resolvedExpiry,
          // Leave untouched expirations alone so editing unrelated fields
          // never silently shortens a legacy timestamp that still has seconds.
          includeExpiresAt: _expiryDirty,
        );
      } else {
        result = await controller.createShare(
          storageId: widget.storageId,
          targetPath: widget.targetPath,
          name: _nameController.text.trim(),
          description: _descController.text.trim(),
          password: passwordValue.isNotEmpty ? passwordValue : null,
          expiresAt: resolvedExpiry,
        );
      }

      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = BackendErrorMapper.translate(err.errorKey, locale);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorMessage = l10n.networkError);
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
              const SizedBox(height: 14),
              Text(
                _isEditing ? l10n.sharesEditTitle : l10n.sharesCreateTitle,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.targetName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
              ),
              const SizedBox(height: 16),

              // Remark / Name
              TextFormField(
                controller: _nameController,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: l10n.sharesRemarkLabel,
                  hintText: l10n.sharesRemarkHint,
                  counterText: '',
                ),
              ),
              const SizedBox(height: 12),

              // Description
              TextFormField(
                controller: _descController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: l10n.sharesDescriptionLabel,
                  hintText: l10n.sharesDescriptionHint,
                ),
              ),
              const SizedBox(height: 14),

              // Access password toggle
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.sharesPasswordProtect,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: tokens.ink,
                      ),
                    ),
                  ),
                  Switch(
                    value: _passwordEnabled,
                    onChanged: (v) => setState(() => _passwordEnabled = v),
                  ),
                ],
              ),
              if (_passwordEnabled) ...[
                const SizedBox(height: 8),
                TextFormField(
                  controller: _passwordController,
                  maxLength: 64,
                  validator: (raw) {
                    if (!_passwordEnabled) return null;
                    if (raw == null || raw.trim().isEmpty) {
                      return l10n.validationRequired;
                    }
                    return null;
                  },
                  decoration: InputDecoration(
                    labelText: l10n.sharesPasswordLabel,
                    hintText: l10n.sharesPasswordHint,
                    counterText: '',
                  ),
                ),
              ],
              const SizedBox(height: 14),

              // Expiry presets
              Text(
                l10n.sharesExpiryLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: tokens.inkSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ExpiryChip(
                    label: l10n.sharesExpiryPermanent,
                    selected: _expiryPreset == _ExpiryPreset.permanent,
                    onTap: () => _selectExpiryPreset(_ExpiryPreset.permanent),
                  ),
                  _ExpiryChip(
                    label: l10n.sharesExpiry1Day,
                    selected: _expiryPreset == _ExpiryPreset.oneDay,
                    onTap: () => _selectExpiryPreset(_ExpiryPreset.oneDay),
                  ),
                  _ExpiryChip(
                    label: l10n.sharesExpiry7Days,
                    selected: _expiryPreset == _ExpiryPreset.sevenDays,
                    onTap: () => _selectExpiryPreset(_ExpiryPreset.sevenDays),
                  ),
                  _ExpiryChip(
                    label: l10n.sharesExpiry30Days,
                    selected: _expiryPreset == _ExpiryPreset.thirtyDays,
                    onTap: () => _selectExpiryPreset(_ExpiryPreset.thirtyDays),
                  ),
                  _ExpiryChip(
                    label: _expiryPreset == _ExpiryPreset.custom &&
                            _customExpiry != null
                        ? Formatters.fullDateTime(_customExpiry!).split(' ').first
                        : l10n.sharesExpiryCustom,
                    selected: _expiryPreset == _ExpiryPreset.custom,
                    onTap: _pickCustomDate,
                  ),
                ],
              ),

              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: tokens.danger.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(fontSize: 12, color: tokens.danger),
                  ),
                ),
              ],

              const SizedBox(height: 18),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(_isEditing ? l10n.saveAction : l10n.sharesCreateAction),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Presents a newly created share link with one-tap copy and OS share actions.
Future<void> showShareCreatedSheet({
  required BuildContext context,
  required WidgetRef ref,
  required ShareItem share,
}) {
  final tokens = context.cloudAir;
  final l10n = AppLocalizations.of(context);
  final baseUrl = ref.read(authControllerProvider).server?.baseUrl ?? '';
  final fullLink = share.fullUrl(baseUrl);
  final copyPayload = share.hasPassword && share.password.isNotEmpty
      ? '$fullLink\n${l10n.sharesPasswordLabel}: ${share.password}'
      : fullLink;

  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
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
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: tokens.success.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    LucideIcons.check,
                    size: 18,
                    color: tokens.success,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.sharesCreatedTitle,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: tokens.ink,
                        ),
                      ),
                      Text(
                        share.displayTitle,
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
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tokens.canvas,
                borderRadius: BorderRadius.circular(CloudAirTokens.radiusItem),
                border: Border.all(color: tokens.hairline),
              ),
              child: SelectableText(
                copyPayload,
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  color: tokens.ink,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      SharePlus.instance.share(ShareParams(text: copyPayload));
                    },
                    icon: const Icon(LucideIcons.share2, size: 16),
                    label: Text(l10n.transfersActionShare),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: copyPayload));
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(l10n.sharesLinkCopied)),
                      );
                    },
                    icon: const Icon(LucideIcons.copy, size: 16),
                    label: Text(l10n.sharesCopyLink),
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

class _ExpiryChip extends StatelessWidget {
  const _ExpiryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Material(
      color: selected ? tokens.brandSoft : tokens.surfaceVariant,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? tokens.brandText : tokens.inkSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
