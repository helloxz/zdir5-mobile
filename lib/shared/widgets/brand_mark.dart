import 'package:material_ui/material_ui.dart';

import '../../core/theme/cloud_air_tokens.dart';

/// Zdir5 rounded brand badge rendered purely with native Flutter widgets.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = 44,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final radius = size * 0.28;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tokens.brand,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: tokens.brand.withValues(alpha: 0.28),
            blurRadius: size * 0.32,
            offset: Offset(0, size * 0.12),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        'Z',
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.52,
          fontWeight: FontWeight.w800,
          height: 1,
          letterSpacing: -0.5,
        ),
      ),
    );
  }
}
