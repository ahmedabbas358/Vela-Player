import 'dart:math' as math;
import 'dart:typed_data';

import '../models/character_palette.dart';
import 'readability_guard.dart';

/// 3D Point in CIE-L*a*b* perceptually uniform color space.
class LabColor {
  final double l; // 0 to 100
  final double a; // -128 to +127
  final double b; // -128 to +127

  const LabColor(this.l, this.a, this.b);

  /// Euclidean Delta-E76 perceptual color distance.
  double distanceTo(LabColor other) {
    final dl = l - other.l;
    final da = a - other.a;
    final db = b - other.b;
    return math.sqrt(dl * dl + da * da + db * db);
  }

  factory LabColor.fromArgb(int argb) {
    return LabColor.fromRGB(
      (argb >> 16) & 0xFF,
      (argb >> 8) & 0xFF,
      argb & 0xFF,
    );
  }

  /// Converts RGB (0-255) to CIE-L*a*b*.
  factory LabColor.fromRGB(int r, int g, int b) {
    double toLinear(int c) {
      final v = c / 255.0;
      return v > 0.04045
          ? math.pow((v + 0.055) / 1.055, 2.4).toDouble()
          : v / 12.92;
    }

    final lr = toLinear(r);
    final lg = toLinear(g);
    final lb = toLinear(b);

    final x = (lr * 0.4124564 + lg * 0.3575761 + lb * 0.1804375) / 0.95047;
    final y = (lr * 0.2126729 + lg * 0.7151522 + lb * 0.0721750) / 1.00000;
    final z = (lr * 0.0193339 + lg * 0.1191920 + lb * 0.9503041) / 1.08883;

    double f(double t) {
      return t > 0.008856
          ? math.pow(t, 1.0 / 3.0).toDouble()
          : (7.787 * t) + (16.0 / 116.0);
    }

    final fx = f(x);
    final fy = f(y);
    final fz = f(z);

    return LabColor(
      (116.0 * fy) - 16.0,
      500.0 * (fx - fy),
      200.0 * (fy - fz),
    );
  }

  /// Converts CIE-L*a*b* back to ARGB integer.
  int toArgb() {
    final fy = (l + 16.0) / 116.0;
    final fx = (a / 500.0) + fy;
    final fz = fy - (b / 200.0);

    double fInv(double t) {
      return t > 0.206893
          ? math.pow(t, 3.0).toDouble()
          : (t - 16.0 / 116.0) / 7.787;
    }

    final x = fInv(fx) * 0.95047;
    final y = fInv(fy) * 1.00000;
    final z = fInv(fz) * 1.08883;

    final lr = x * 3.2404542 + y * -1.5371385 + z * -0.4985314;
    final lg = x * -0.9692660 + y * 1.8760108 + z * 0.0415560;
    final lb = x * 0.0556434 + y * -0.2040259 + z * 1.0572252;

    int toGamma(double v) {
      final clamped = v.clamp(0.0, 1.0);
      final g = clamped > 0.0031308
          ? (1.055 * math.pow(clamped, 1.0 / 2.4) - 0.055)
          : (12.92 * clamped);
      return (g * 255.0).round().clamp(0, 255);
    }

    return 0xFF000000 |
        (toGamma(lr) << 16) |
        (toGamma(lg) << 8) |
        toGamma(lb);
  }
}

/// Normalized rectangle (0..1) inside a video frame or character portrait.
class NormalizedRect {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const NormalizedRect({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  static const NormalizedRect full = NormalizedRect(
    left: 0,
    top: 0,
    right: 1,
    bottom: 1,
  );
}

/// Result of extracting real pigments from a video frame or character image.
class ExtractedFramePalette {
  final int primaryHairArgb;
  final int? secondaryHairArgb;
  final int primaryEyeArgb;
  final int? secondaryEyeArgb; // Non-null if heterochromia (Delta-E > 22)
  final int clothingArgb;
  final int backgroundArgb;
  final int dominantArgb;
  final double confidence;

  const ExtractedFramePalette({
    required this.primaryHairArgb,
    this.secondaryHairArgb,
    required this.primaryEyeArgb,
    this.secondaryEyeArgb,
    required this.clothingArgb,
    required this.backgroundArgb,
    required this.dominantArgb,
    required this.confidence,
  });
}

/// Advanced visual color extraction engine for anime and live-action character palettes.
/// Operates on real RGBA image pixels using K-Means clustering in CIE-L*a*b* space,
/// filtering specular white highlights, deep shadows, and neutralizing background spill.
class CharacterColorExtractor {
  /// Extracts the dominant pigment color from a set of ARGB pixels.
  static int extractDominantColor(List<int> argbPixels, {int k = 3}) {
    final ranked = extractRankedPigments(argbPixels, k: k);
    return ranked.isNotEmpty ? ranked.first : 0xFFFFFFFF;
  }

  /// Extracts ranked dominant pigment clusters (most frequent first), filtering highlights/shadows.
  static List<int> extractRankedPigments(
    List<int> argbPixels, {
    int k = 3,
    bool preferSaturated = false,
  }) {
    if (argbPixels.isEmpty) return const [0xFFFFFFFF];

    final labPoints = <LabColor>[];
    for (final pixel in argbPixels) {
      final r = (pixel >> 16) & 0xFF;
      final g = (pixel >> 8) & 0xFF;
      final b = pixel & 0xFF;
      final lab = LabColor.fromRGB(r, g, b);
      // Exclude pure specular white highlights and pitch-black line art / outlines.
      if (lab.l >= 8.0 && lab.l <= 95.0) {
        labPoints.add(lab);
      }
    }

    if (labPoints.isEmpty) return [argbPixels.first];

    final clusters = _runKMeans(labPoints, k: math.min(k, labPoints.length));
    final nonEmpty = clusters.where((c) => c.members.isNotEmpty).toList();
    if (nonEmpty.isEmpty) return [argbPixels.first];

    if (preferSaturated) {
      // Useful for anime irises where vibrant pigment matters more than sclera/skin!
      nonEmpty.sort((a, b) {
        final chromaA = math.sqrt(a.centroid.a * a.centroid.a +
            a.centroid.b * a.centroid.b);
        final chromaB = math.sqrt(b.centroid.a * b.centroid.a +
            b.centroid.b * b.centroid.b);
        final scoreA = chromaA * math.sqrt(a.members.length);
        final scoreB = chromaB * math.sqrt(b.members.length);
        return scoreB.compareTo(scoreA);
      });
    } else {
      nonEmpty.sort((a, b) => b.members.length.compareTo(a.members.length));
    }

    return nonEmpty.map((c) => c.centroid.toArgb()).toList();
  }

  /// Extracts hair, secondary hair, left/right eye (heterochromia-aware), clothing,
  /// and background luminance from a REAL raw RGBA pixel buffer (`width * height * 4`).
  static ExtractedFramePalette extractFromRgbaFrame({
    required Uint8List rgbaBytes,
    required int width,
    required int height,
    NormalizedRect subjectRegion = const NormalizedRect(
      left: 0.25,
      top: 0.08,
      right: 0.75,
      bottom: 0.92,
    ),
    NormalizedRect? explicitHairBox,
    NormalizedRect? explicitEyeBox,
  }) {
    if (width <= 0 || height <= 0 || rgbaBytes.length < width * height * 4) {
      return const ExtractedFramePalette(
        primaryHairArgb: 0xFFE2E8F0,
        primaryEyeArgb: 0xFF38BDF8,
        clothingArgb: 0xFF6366F1,
        backgroundArgb: 0xFF0A0D16,
        dominantArgb: 0xFF38BDF8,
        confidence: 0.0,
      );
    }

    List<int> sampleRect(NormalizedRect rect, {int maxSamples = 600}) {
      final x0 = (rect.left.clamp(0.0, 1.0) * width).floor();
      final x1 = (rect.right.clamp(0.0, 1.0) * width).ceil().clamp(x0 + 1, width);
      final y0 = (rect.top.clamp(0.0, 1.0) * height).floor();
      final y1 =
          (rect.bottom.clamp(0.0, 1.0) * height).ceil().clamp(y0 + 1, height);

      final area = (x1 - x0) * (y1 - y0);
      final step = math.max(1, math.sqrt(area / maxSamples).floor());
      final out = <int>[];
      for (int y = y0; y < y1; y += step) {
        final rowOffset = y * width * 4;
        for (int x = x0; x < x1; x += step) {
          final i = rowOffset + x * 4;
          final r = rgbaBytes[i];
          final g = rgbaBytes[i + 1];
          final b = rgbaBytes[i + 2];
          final a = rgbaBytes[i + 3];
          if (a < 64) continue;
          out.add(0xFF000000 | (r << 16) | (g << 8) | b);
        }
      }
      return out;
    }

    final sw = subjectRegion.right - subjectRegion.left;
    final sh = subjectRegion.bottom - subjectRegion.top;

    final hairBox = explicitHairBox ??
        NormalizedRect(
          left: subjectRegion.left + sw * 0.12,
          top: subjectRegion.top,
          right: subjectRegion.right - sw * 0.12,
          bottom: subjectRegion.top + sh * 0.34,
        );
    final eyeBox = explicitEyeBox ??
        NormalizedRect(
          left: subjectRegion.left + sw * 0.18,
          top: subjectRegion.top + sh * 0.30,
          right: subjectRegion.right - sw * 0.18,
          bottom: subjectRegion.top + sh * 0.56,
        );
    final leftEyeBox = NormalizedRect(
      left: eyeBox.left,
      top: eyeBox.top,
      right: (eyeBox.left + eyeBox.right) * 0.5,
      bottom: eyeBox.bottom,
    );
    final rightEyeBox = NormalizedRect(
      left: (eyeBox.left + eyeBox.right) * 0.5,
      top: eyeBox.top,
      right: eyeBox.right,
      bottom: eyeBox.bottom,
    );
    final clothBox = NormalizedRect(
      left: subjectRegion.left + sw * 0.15,
      top: subjectRegion.top + sh * 0.62,
      right: subjectRegion.right - sw * 0.15,
      bottom: subjectRegion.bottom,
    );

    final hairPixels = sampleRect(hairBox);
    final leftEyePixels = sampleRect(leftEyeBox, maxSamples: 320);
    final rightEyePixels = sampleRect(rightEyeBox, maxSamples: 320);
    final clothPixels = sampleRect(clothBox, maxSamples: 450);

    // Sample outer frame border for background luminance.
    final bgPixels = <int>[
      ...sampleRect(const NormalizedRect(left: 0, top: 0, right: 0.12, bottom: 1), maxSamples: 200),
      ...sampleRect(const NormalizedRect(left: 0.88, top: 0, right: 1, bottom: 1), maxSamples: 200),
    ];

    final hairRanked = extractRankedPigments(hairPixels, k: 3);
    final primaryHair = hairRanked.first;
    int? secondaryHair;
    if (hairRanked.length > 1) {
      final d = LabColor.fromArgb(primaryHair)
          .distanceTo(LabColor.fromArgb(hairRanked[1]));
      if (d > 20.0) secondaryHair = hairRanked[1];
    }

    final leftEyeRanked = extractRankedPigments(
      leftEyePixels,
      k: 3,
      preferSaturated: true,
    );
    final rightEyeRanked = extractRankedPigments(
      rightEyePixels,
      k: 3,
      preferSaturated: true,
    );
    final primaryEye = leftEyeRanked.first;
    int? secondaryEye;
    if (rightEyeRanked.isNotEmpty) {
      final eyeDelta = LabColor.fromArgb(primaryEye)
          .distanceTo(LabColor.fromArgb(rightEyeRanked.first));
      if (eyeDelta > 24.0) {
        secondaryEye = rightEyeRanked.first;
      }
    }

    final clothRanked = extractRankedPigments(clothPixels, k: 3);
    final bgRanked = extractRankedPigments(bgPixels, k: 2);
    final allDominant = extractRankedPigments(
      [...hairPixels, ...leftEyePixels, ...rightEyePixels, ...clothPixels],
      k: 4,
      preferSaturated: true,
    );

    final confidence = ((hairPixels.length + leftEyePixels.length) / 500.0)
        .clamp(0.35, 0.96);

    return ExtractedFramePalette(
      primaryHairArgb: primaryHair,
      secondaryHairArgb: secondaryHair,
      primaryEyeArgb: primaryEye,
      secondaryEyeArgb: secondaryEye,
      clothingArgb: clothRanked.first,
      backgroundArgb: bgRanked.first,
      dominantArgb: allDominant.first,
      confidence: confidence,
    );
  }

  /// Resolves the raw subtitle color ARGB according to the chosen strategy.
  static int resolveStrategyColor({
    required CharacterColorStrategy strategy,
    String? hairColorHex,
    String? eyeColorHex,
    String? clothingColorHex,
    String? customColorHex,
    double eyeBlendWeight = 0.5,
    int estimatedBackgroundArgb = 0xFF0A0D16,
  }) {
    final hair = _hexToArgb(hairColorHex) ?? 0xFFE2E8F0;
    final eye = _hexToArgb(eyeColorHex) ?? 0xFF38BDF8;
    final cloth = _hexToArgb(clothingColorHex) ?? hair;
    final custom = _hexToArgb(customColorHex) ?? eye;

    switch (strategy) {
      case CharacterColorStrategy.eye:
        return eye;
      case CharacterColorStrategy.hair:
        return hair;
      case CharacterColorStrategy.eyeHairBlend:
        final w = eyeBlendWeight.clamp(0.0, 1.0);
        final labEye = LabColor.fromArgb(eye);
        final labHair = LabColor.fromArgb(hair);
        return LabColor(
          labHair.l + (labEye.l - labHair.l) * w,
          labHair.a + (labEye.a - labHair.a) * w,
          labHair.b + (labEye.b - labHair.b) * w,
        ).toArgb();
      case CharacterColorStrategy.dominant:
        return cloth;
      case CharacterColorStrategy.custom:
        return custom;
      case CharacterColorStrategy.adaptiveContrast:
        final hairContrast = ReadabilityGuard.calculateContrastRatio(
          hair,
          estimatedBackgroundArgb,
        );
        final eyeContrast = ReadabilityGuard.calculateContrastRatio(
          eye,
          estimatedBackgroundArgb,
        );
        final best = eyeContrast >= hairContrast ? eye : hair;
        return ReadabilityGuard.enforceReadability(
          candidateColorArgb: best,
          estimatedBackgroundArgb: estimatedBackgroundArgb,
        ).primaryColorArgb;
    }
  }

  /// Creates a finalized, WCAG-validated character profile from detected hair and eye pixels.
  static CharacterProfile createCharacterProfile({
    required String characterId,
    required String characterName,
    String? gender,
    required List<int> hairPixels,
    required List<int> eyePixels,
    CharacterColorStrategy strategy = CharacterColorStrategy.hair,
    double eyeBlendWeight = 0.5,
    double confidence = 0.95,
  }) {
    final dominantHairArgb = extractDominantColor(hairPixels);
    final dominantEyeArgb = extractDominantColor(eyePixels);

    final hairHex = _toHex(dominantHairArgb);
    final eyeHex = _toHex(dominantEyeArgb);

    final chosenArgb = resolveStrategyColor(
      strategy: strategy,
      hairColorHex: hairHex,
      eyeColorHex: eyeHex,
      eyeBlendWeight: eyeBlendWeight,
    );

    final readableStyle = ReadabilityGuard.enforceReadability(
      candidateColorArgb: chosenArgb,
    );

    return CharacterProfile(
      characterId: characterId,
      name: characterName,
      gender: gender,
      hairColorHex: hairHex,
      eyeColorHex: eyeHex,
      colorStrategy: strategy,
      eyeBlendWeight: eyeBlendWeight,
      assignedSubtitleColorHex: readableStyle.primaryColorHex,
      confidence: confidence,
      updatedAt: DateTime.now(),
    );
  }

  static String toHex(int argb) => _toHex(argb);

  static String _toHex(int argb) {
    return '#${(argb & 0x00FFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static int? _hexToArgb(String? hex) {
    if (hex == null || hex.trim().isEmpty) return null;
    var clean = hex.replaceAll('#', '').trim();
    if (clean.length == 6) clean = 'FF$clean';
    return int.tryParse(clean, radix: 16);
  }

  static List<_KMeansCluster> _runKMeans(List<LabColor> points, {int k = 3}) {
    final random = math.Random(42);
    final centroids = <LabColor>[
      for (int i = 0; i < k; i++) points[random.nextInt(points.length)],
    ];

    List<_KMeansCluster> clusters = [];
    for (int iter = 0; iter < 8; iter++) {
      clusters = List.generate(k, (i) => _KMeansCluster(centroids[i]));
      for (final p in points) {
        int nearestIdx = 0;
        double minDist = double.infinity;
        for (int i = 0; i < k; i++) {
          final dist = p.distanceTo(centroids[i]);
          if (dist < minDist) {
            minDist = dist;
            nearestIdx = i;
          }
        }
        clusters[nearestIdx].members.add(p);
      }

      for (int i = 0; i < k; i++) {
        if (clusters[i].members.isNotEmpty) {
          double sumL = 0, sumA = 0, sumB = 0;
          for (final m in clusters[i].members) {
            sumL += m.l;
            sumA += m.a;
            sumB += m.b;
          }
          final count = clusters[i].members.length;
          centroids[i] = LabColor(sumL / count, sumA / count, sumB / count);
          clusters[i] = _KMeansCluster(centroids[i], clusters[i].members);
        }
      }
    }
    return clusters;
  }
}

class _KMeansCluster {
  final LabColor centroid;
  final List<LabColor> members;

  _KMeansCluster(this.centroid, [List<LabColor>? members])
      : members = members ?? [];
}
