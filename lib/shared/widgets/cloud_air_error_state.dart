import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/cloud_air_tokens.dart';

/// Borderless Cloud Air inline error state for full-page load failures.
///
/// Renders the failure directly on the canvas instead of inside an elevated
/// card: a soft tinted danger badge, an optional heading, a concise message,
/// and a compact tonal retry action. The content spans the available width
/// with 24px side insets while keeping text at a comfortable reading measure.
class CloudAirErrorState extends StatelessWidget {
  const CloudAirErrorState({
    super.key,
    this.title,
    required this.message,
    required this.retryLabel,
    required this.onRetry,
    this.scrollable = false,
  });

  /// Optional heading displayed above [message].
  final String? title;

  /// Localized failure reason shown below the badge or [title].
  final String message;

  /// Label of the retry action, usually `l10n.retryAction`.
  final String retryLabel;

  /// Invoked when the user taps the retry action.
  final VoidCallback onRetry;

  /// Wraps the state in an always-scrollable viewport so a parent
  /// [RefreshIndicator] keeps working while the error state is visible.
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: tokens.danger.withValues(alpha: isDark ? 0.16 : 0.10),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  LucideIcons.circleAlert,
                  size: 26,
                  color: tokens.danger,
                ),
              ),
              if (title != null) ...[
                const SizedBox(height: 14),
                Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: tokens.ink,
                  ),
                ),
                const SizedBox(height: 6),
              ] else
                const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.55,
                    color: tokens.inkSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.brandSoft,
                  foregroundColor: tokens.brandText,
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  tapTargetSize: MaterialTapTargetSize.padded,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      CloudAirTokens.radiusItem,
                    ),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: onRetry,
                icon: const Icon(LucideIcons.rotateCw, size: 16),
                label: Text(retryLabel),
              ),
            ],
          ),
        ),
      ),
    );

    if (!scrollable) return content;

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: content),
          ),
        );
      },
    );
  }
}
