import 'package:material_ui/material_ui.dart';

import '../../core/theme/cloud_air_tokens.dart';

/// Signature Cloud Air elevated surface card with generous 18px radius and
/// soft diffuse depth in light mode or crisp subtle hairline in dark mode.
class CloudAirCard extends StatelessWidget {
  const CloudAirCard({
    super.key,
    required this.child,
    this.padding,
    this.radius = CloudAirTokens.radiusCard,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: color ?? tokens.surface,
        borderRadius: BorderRadius.circular(radius),
        border: isDark ? Border.all(color: tokens.hairline) : null,
        boxShadow: tokens.cardShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: padding != null ? Padding(padding: padding!, child: child) : child,
      ),
    );
  }
}
