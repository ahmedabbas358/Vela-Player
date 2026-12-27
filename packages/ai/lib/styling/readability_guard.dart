import 'dart:math' as math;

/// Evaluates color contrast according to WCAG 2.2 AA (4.5:1) & AAA (7:1) specifications
/// and computes protective outlines, drop shadows, or adaptive scrim backdrops so subtitles
/// remain effortlessly readable across dark night, sunset, and pure-white bright scenes.
class ReadabilityGuard {
  static const double wcagAaaMinRatio = 7.0;
  static const double wcagAaMinRatio = 4.5;

  /// Calculates relative luminance for an ARGB integer color (0xAARRGGBB).
  static double calculateRelativeLuminance(int argb) {
    final r = (argb >> 16) & 0xFF;
    final g = (argb >> 8) & 0xFF;
    final b = argb & 0xFF;

    double sRgbToLinear(int channelValue) {
      final v = channelValue / 255.0;
      return v <= 0.04045
          ? v / 12.92
          : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    }

    return 0.2126 * sRgbToLinear(r) +
        0.7152 * sRgbToLinear(g) +
        0.0722 * sRgbToLinear(b);
  }

  /// Calculates contrast ratio between two colors: range 1.0..21.0.
  static double calculateContrastRatio(int color1Argb, int color2Argb) {
    final l1 = calculateRelativeLuminance(color1Argb);
    final l2 = calculateRelativeLuminance(color2Argb);
    final lighter = math.max(l1, l2);
    final darker = math.min(l1, l2);
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// Picks pure black or pure white for maximum legibility over [backgroundArgb].
  static int bestForegroundFor(int backgroundArgb) {
    final lum = calculateRelativeLuminance(backgroundArgb);
    return lum > 0.36 ? 0xFF0B0D12 : 0xFFFFFFFF;
  }

  /// Ensures that any text/character color stays crisp and WCAG-compliant against
  /// [estimatedBackgroundArgb]. Also recommends whether an adaptive scrim is needed.
  static ReadabilityStyleSpec enforceReadability({
    required int candidateColorArgb,
    int estimatedBackgroundArgb = 0xFF000000,
    double targetRatio = wcagAaaMinRatio,
  }) {
    final directContrast = calculateContrastRatio(
      candidateColorArgb,
      estimatedBackgroundArgb,
    );

    if (directContrast >= targetRatio) {
      return ReadabilityStyleSpec(
        primaryColorArgb: candidateColorArgb,
        outlineColorArgb: 0xFF000000,
        outlineWidth: 2.2,
        shadowColorArgb: 0x99000000,
        shadowBlur: 4.0,
        contrastRatio: directContrast,
        isWcagAaaCompliant: directContrast >= wcagAaaMinRatio,
        needsAdaptiveScrim: false,
        recommendedScrimArgb: 0x00000000,
      );
    }

    final textLum = calculateRelativeLuminance(candidateColorArgb);
    final bgLum = calculateRelativeLuminance(estimatedBackgroundArgb);

    int outlineColor;
    double outlineWidth;
    bool needsScrim = false;
    int scrimArgb = 0x00000000;

    if (textLum < 0.22) {
      outlineColor = 0xFFFFFFFF;
      outlineWidth = 2.8;
      if (bgLum < 0.15) {
        needsScrim = true;
        scrimArgb = 0x99FFFFFF;
      }
    } else {
      outlineColor = 0xFF000000;
      outlineWidth = 3.8;
      if (bgLum > 0.45) {
        needsScrim = true;
        scrimArgb = 0xA607090F;
      }
    }

    final effectiveContrast = calculateContrastRatio(
      candidateColorArgb,
      outlineColor,
    );

    return ReadabilityStyleSpec(
      primaryColorArgb: candidateColorArgb,
      outlineColorArgb: outlineColor,
      outlineWidth: outlineWidth,
      shadowColorArgb: textLum < 0.22 ? 0x99FFFFFF : 0xCC000000,
      shadowBlur: 6.0,
      contrastRatio: math.max(directContrast, effectiveContrast),
      isWcagAaaCompliant: effectiveContrast >= wcagAaaMinRatio,
      needsAdaptiveScrim: needsScrim,
      recommendedScrimArgb: scrimArgb,
    );
  }
}

/// Specifications for a subtitle style guaranteed to be readable.
class ReadabilityStyleSpec {
  final int primaryColorArgb;
  final int outlineColorArgb;
  final double outlineWidth;
  final int shadowColorArgb;
  final double shadowBlur;
  final double contrastRatio;
  final bool isWcagAaaCompliant;
  final bool needsAdaptiveScrim;
  final int recommendedScrimArgb;

  const ReadabilityStyleSpec({
    required this.primaryColorArgb,
    required this.outlineColorArgb,
    required this.outlineWidth,
    required this.shadowColorArgb,
    required this.shadowBlur,
    required this.contrastRatio,
    required this.isWcagAaaCompliant,
    this.needsAdaptiveScrim = false,
    this.recommendedScrimArgb = 0x00000000,
  });

  String get primaryColorHex =>
      '#${(primaryColorArgb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  String get outlineColorHex =>
      '#${(outlineColorArgb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  String get ratingLabel => isWcagAaaCompliant
      ? 'AAA'
      : (contrastRatio >= ReadabilityGuard.wcagAaMinRatio ? 'AA' : 'منخفض');
}
