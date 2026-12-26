import 'package:material_ui/material_ui.dart';

/// Design tokens for the Cloud Air native visual language.
///
/// Provides semantic surfaces, typography colors, brand accents, and subtle
/// depth elevation values for both light and dark modes.
@immutable
class CloudAirTokens extends ThemeExtension<CloudAirTokens> {
  const CloudAirTokens({
    required this.canvas,
    required this.surface,
    required this.surfaceVariant,
    required this.sidebar,
    required this.ink,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.brand,
    required this.brandSoft,
    required this.brandText,
    required this.hairline,
    required this.success,
    required this.successDot,
    required this.warning,
    required this.danger,
    required this.navGlass,
    required this.cardShadow,
    required this.navShadow,
  });

  /// Primary rounded corner radius for grouped cards and main panels.
  static const double radiusCard = 18.0;

  /// Rounded corner radius for list tiles, grid cards, and form controls.
  static const double radiusItem = 14.0;

  /// Top corner radius for bottom sheets.
  static const double radiusSheet = 24.0;

  /// Pill radius for search bars, storage switchers, and floating nav bars.
  static const double radiusPill = 999.0;

  final Color canvas;
  final Color surface;
  final Color surfaceVariant;
  final Color sidebar;
  final Color ink;
  final Color inkSecondary;
  final Color inkTertiary;
  final Color brand;
  final Color brandSoft;
  final Color brandText;
  final Color hairline;
  final Color success;
  final Color successDot;
  final Color warning;
  final Color danger;
  final Color navGlass;
  final List<BoxShadow> cardShadow;
  final List<BoxShadow> navShadow;

  /// Light mode Cloud Air palette.
  static const CloudAirTokens light = CloudAirTokens(
    canvas: Color(0xFFF2F4F8),
    surface: Color(0xFFFFFFFF),
    surfaceVariant: Color(0xFFE9EEF5),
    sidebar: Color(0xFFF7F9FC),
    ink: Color(0xFF12151E),
    inkSecondary: Color(0xFF636B7E),
    inkTertiary: Color(0xFF959EB0),
    brand: Color(0xFF3B6EF6),
    brandSoft: Color(0xFFEBF1FF),
    brandText: Color(0xFF2F5CE0),
    hairline: Color(0x0F12151E),
    success: Color(0xFF0F8A5F),
    successDot: Color(0xFF10B981),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
    navGlass: Color(0xE0FFFFFF),
    cardShadow: [
      BoxShadow(
        color: Color(0x0F0F172A),
        blurRadius: 16,
        offset: Offset(0, 4),
      ),
      BoxShadow(
        color: Color(0x080F172A),
        blurRadius: 2,
        offset: Offset(0, 1),
      ),
    ],
    navShadow: [
      BoxShadow(
        color: Color(0x240F172A),
        blurRadius: 28,
        offset: Offset(0, 8),
      ),
    ],
  );

  /// Dark mode Cloud Air palette (eye-friendly deep carbon gray).
  static const CloudAirTokens dark = CloudAirTokens(
    canvas: Color(0xFF0D1015),
    surface: Color(0xFF171B22),
    surfaceVariant: Color(0xFF212733),
    sidebar: Color(0xFF12161D),
    ink: Color(0xFFF3F5F8),
    inkSecondary: Color(0xFF9AA2B1),
    inkTertiary: Color(0xFF636B7A),
    brand: Color(0xFF638CFF),
    brandSoft: Color(0x29638CFF),
    brandText: Color(0xFF93B1FF),
    hairline: Color(0x12FFFFFF),
    success: Color(0xFF34D399),
    successDot: Color(0xFF34D399),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
    navGlass: Color(0xE0171B22),
    cardShadow: [
      BoxShadow(
        color: Color(0x66000000),
        blurRadius: 20,
        offset: Offset(0, 6),
      ),
    ],
    navShadow: [
      BoxShadow(
        color: Color(0x8A000000),
        blurRadius: 28,
        offset: Offset(0, 10),
      ),
    ],
  );

  @override
  CloudAirTokens copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceVariant,
    Color? sidebar,
    Color? ink,
    Color? inkSecondary,
    Color? inkTertiary,
    Color? brand,
    Color? brandSoft,
    Color? brandText,
    Color? hairline,
    Color? success,
    Color? successDot,
    Color? warning,
    Color? danger,
    Color? navGlass,
    List<BoxShadow>? cardShadow,
    List<BoxShadow>? navShadow,
  }) {
    return CloudAirTokens(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      sidebar: sidebar ?? this.sidebar,
      ink: ink ?? this.ink,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkTertiary: inkTertiary ?? this.inkTertiary,
      brand: brand ?? this.brand,
      brandSoft: brandSoft ?? this.brandSoft,
      brandText: brandText ?? this.brandText,
      hairline: hairline ?? this.hairline,
      success: success ?? this.success,
      successDot: successDot ?? this.successDot,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      navGlass: navGlass ?? this.navGlass,
      cardShadow: cardShadow ?? this.cardShadow,
      navShadow: navShadow ?? this.navShadow,
    );
  }

  @override
  CloudAirTokens lerp(covariant ThemeExtension<CloudAirTokens>? other, double t) {
    if (other is! CloudAirTokens) return this;
    return CloudAirTokens(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkSecondary: Color.lerp(inkSecondary, other.inkSecondary, t)!,
      inkTertiary: Color.lerp(inkTertiary, other.inkTertiary, t)!,
      brand: Color.lerp(brand, other.brand, t)!,
      brandSoft: Color.lerp(brandSoft, other.brandSoft, t)!,
      brandText: Color.lerp(brandText, other.brandText, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      success: Color.lerp(success, other.success, t)!,
      successDot: Color.lerp(successDot, other.successDot, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      navGlass: Color.lerp(navGlass, other.navGlass, t)!,
      cardShadow: t < 0.5 ? cardShadow : other.cardShadow,
      navShadow: t < 0.5 ? navShadow : other.navShadow,
    );
  }
}

/// Convenience accessor for [CloudAirTokens] from any [BuildContext].
extension CloudAirContextX on BuildContext {
  CloudAirTokens get cloudAir =>
      Theme.of(this).extension<CloudAirTokens>() ?? CloudAirTokens.light;
}
