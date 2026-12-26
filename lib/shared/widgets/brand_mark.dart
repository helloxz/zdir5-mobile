import 'package:material_ui/material_ui.dart';

import '../../core/theme/cloud_air_tokens.dart';

/// Zdir5 smooth squircle brand icon rendered from the bundled app icon asset
/// across splash, authentication, and tablet navigation surfaces.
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
    final squircle = ContinuousRectangleBorder(
      borderRadius: BorderRadius.circular(size * 0.50),
    );
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cachePx = (size * dpr).round().clamp(64, 512);

    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        color: tokens.brand,
        shape: squircle,
        shadows: [
          BoxShadow(
            color: tokens.brand.withValues(alpha: 0.24),
            blurRadius: size * 0.30,
            offset: Offset(0, size * 0.10),
          ),
        ],
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: squircle),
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
