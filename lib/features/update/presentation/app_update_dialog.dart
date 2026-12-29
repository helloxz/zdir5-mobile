import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../core/update/app_update_service.dart';

/// User choice returned by [AppUpdateDialog.show].
enum AppUpdateDialogAction {
  download,
  skip,
  later,
}

/// Cloud Air modal dialog presenting an available Android app update, its
/// Markdown changelog from `soft.xiaoz.org`, and a browser download trigger.
class AppUpdateDialog extends ConsumerStatefulWidget {
  const AppUpdateDialog({
    super.key,
    required this.result,
    this.allowSkip = true,
  });

  final AppUpdateCheckResult result;
  final bool allowSkip;

  /// Presents the update prompt as a root-navigator modal dialog.
  static Future<AppUpdateDialogAction?> show({
    required BuildContext context,
    required AppUpdateCheckResult result,
    bool allowSkip = true,
  }) {
    return showDialog<AppUpdateDialogAction>(
      context: context,
      useRootNavigator: true,
      builder: (_) => AppUpdateDialog(
        result: result,
        allowSkip: allowSkip,
      ),
    );
  }

  @override
  ConsumerState<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends ConsumerState<AppUpdateDialog> {
  bool _opening = false;

  String _stripLeadingV(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
      return trimmed.substring(1);
    }
    return trimmed;
  }

  Future<void> _onDownloadTap() async {
    if (_opening) return;
    setState(() => _opening = true);
    final updateService = ref.read(appUpdateServiceProvider);
    final launched = await updateService.openDownloadPage(
      widget.result.downloadUrl,
    );
    if (!mounted) return;
    if (launched) {
      Navigator.of(context).pop(AppUpdateDialogAction.download);
      return;
    }
    setState(() => _opening = false);
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(l10n.updateOpenBrowserFailed),
        backgroundColor: context.cloudAir.danger,
      ),
    );
  }

  Future<void> _onSkipTap() async {
    await ref
        .read(appUpdateServiceProvider)
        .skipVersion(widget.result.latestVersion);
    if (!mounted) return;
    Navigator.of(context).pop(AppUpdateDialogAction.skip);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final currentClean = _stripLeadingV(widget.result.currentVersion);
    final latestClean = _stripLeadingV(widget.result.latestVersion);
    final notes = widget.result.notes.trim();

    return Dialog(
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CloudAirTokens.radiusCard),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: tokens.brandSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      LucideIcons.sparkles,
                      size: 20,
                      color: tokens.brandText,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.updateAvailableTitle,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: tokens.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          l10n.updateCurrentToLatest(currentClean, latestClean),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.brandText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                constraints: const BoxConstraints(maxHeight: 260),
                decoration: BoxDecoration(
                  color: tokens.canvas,
                  borderRadius:
                      BorderRadius.circular(CloudAirTokens.radiusItem),
                  border: Border.all(color: tokens.hairline),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: notes.isNotEmpty
                      ? MarkdownBody(
                          data: notes,
                          selectable: false,
                          onTapLink: (_, href, _) {
                            if (href != null && href.isNotEmpty) {
                              ref
                                  .read(appUpdateServiceProvider)
                                  .openDownloadPage(href);
                            }
                          },
                          styleSheet: MarkdownStyleSheet(
                            p: TextStyle(
                              fontSize: 13.5,
                              height: 1.55,
                              color: tokens.ink,
                            ),
                            h1: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: tokens.ink,
                            ),
                            h2: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: tokens.ink,
                            ),
                            h3: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: tokens.ink,
                            ),
                            listBullet: TextStyle(
                              fontSize: 13.5,
                              color: tokens.inkSecondary,
                            ),
                            a: TextStyle(color: tokens.brandText),
                            code: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12.5,
                              backgroundColor: tokens.surfaceVariant,
                              color: tokens.ink,
                            ),
                          ),
                        )
                      : Text(
                          l10n.updateNoNotesFallback,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.55,
                            color: tokens.inkSecondary,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.brand,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(CloudAirTokens.radiusItem),
                  ),
                ),
                onPressed: _opening ? null : _onDownloadTap,
                icon: _opening
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(LucideIcons.externalLink, size: 17),
                label: Text(l10n.updateDownloadAction),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (widget.allowSkip)
                    Expanded(
                      child: TextButton(
                        onPressed: _opening ? null : _onSkipTap,
                        style: TextButton.styleFrom(
                          foregroundColor: tokens.inkSecondary,
                        ),
                        child: Text(l10n.updateSkipVersionAction),
                      ),
                    ),
                  Expanded(
                    child: TextButton(
                      onPressed: _opening
                          ? null
                          : () => Navigator.of(context)
                              .pop(AppUpdateDialogAction.later),
                      child: Text(l10n.updateLaterAction),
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
