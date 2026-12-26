import 'package:material_ui/material_ui.dart';

import '../../core/theme/cloud_air_tokens.dart';

/// Zdir5 rounded brand icon rendered from the bundled app icon asset across
/// splash, authentication, and tablet navigation surfaces.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = 44,
  });

  static const String assetPath = 'assets/icons/app_icon.png';

  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final radius = size * 0.24;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cachePx = (size * dpr).round().clamp(64, 512);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tokens.brand,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: tokens.brand.withValues(alpha: 0.26),
            blurRadius: size * 0.30,
            offset: Offset(0, size * 0.10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.asset(
          assetPath,
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: cachePx,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => Center(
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
          ),
        ),
      ),
    );
  }
}
