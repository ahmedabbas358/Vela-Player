import 'dart:math' as math;
import 'dart:typed_data';

import 'character_color_extractor.dart';

/// Compact decoded RGBA pixel frame (`width * height * 4`).
class RgbaFrame {
  final Uint8List rgbaBytes;
  final int width;
  final int height;

  const RgbaFrame({
    required this.rgbaBytes,
    required this.width,
    required this.height,
  });

  bool get isValid =>
      width > 0 && height > 0 && rgbaBytes.length >= width * height * 4;
}

/// Detected candidate face/head bounding box inside normalized frame coordinates (0..1).
class SpeakerCandidate {
  final NormalizedRect box;
  final double areaScore;
  final double centralityScore;
  final double mouthMotionScore;
  final double continuityScore;
  final double totalScore;
  final bool fromSkinMask;

  const SpeakerCandidate({
    required this.box,
    required this.areaScore,
    required this.centralityScore,
    required this.mouthMotionScore,
    required this.continuityScore,
    required this.totalScore,
    required this.fromSkinMask,
  });
}

/// Complete real-time visual extraction output for a single video frame.
class RealtimeVisionAnalysisResult {
  final NormalizedRect activeFaceBox;
  final int primaryHairArgb;
  final int? secondaryHairArgb;
  final int primaryEyeArgb;
  final int? secondaryEyeArgb;
  final int sceneBgArgb;
  final double hairConfidence;
  final double eyeConfidence;
  final double darkHairRatio;
  final double activeSpeakerConfidence;
  final bool isSceneCut;
  final int candidateCount;
  final bool hasHeterochromia;
  final Float32List frameLumaGrid; // 32x18 grid for next-frame motion/cut detection

  const RealtimeVisionAnalysisResult({
    required this.activeFaceBox,
    required this.primaryHairArgb,
    this.secondaryHairArgb,
    required this.primaryEyeArgb,
    this.secondaryEyeArgb,
    required this.sceneBgArgb,
    required this.hairConfidence,
    required this.eyeConfidence,
    required this.darkHairRatio,
    required this.activeSpeakerConfidence,
    required this.isSceneCut,
    required this.candidateCount,
    required this.hasHeterochromia,
    required this.frameLumaGrid,
  });
}

/// Pure-Dart, isolate-safe real-time speaking-character vision analyzer.
/// Detects face/head candidates (both live-action human skin & anime cel-shaded skin
/// with saliency fallback), selects the active speaker using mouth-zone motion energy,
/// excludes letterbox black bars & bottom subtitle strip, and extracts exact CIE-L*a*b*
/// hair & iris pigments (including jet-black dark hair & heterochromia).
class RealtimeSpeakerVisionAnalyzer {
  static const int gridW = 32;
  static const int gridH = 18;
  static const double sceneCutThreshold = 0.24;

  /// Converts raw libmpv `screenshot(format: null)` BGRA buffer (possibly stride-padded)
  /// into a compact RGBA frame suitable for ~3ms real-time analysis.
  static RgbaFrame subsampleBgra({
    required Uint8List bgraBytes,
    required int srcWidth,
    required int srcHeight,
    int targetWidth = 240,
    int targetHeight = 135,
  }) {
    if (srcWidth <= 0 || srcHeight <= 0 || bgraBytes.length < srcWidth * srcHeight * 4) {
      return RgbaFrame(rgbaBytes: Uint8List(0), width: 0, height: 0);
    }
    final stride = bgraBytes.length ~/ srcHeight;
    if (stride < srcWidth * 4) {
      return RgbaFrame(rgbaBytes: Uint8List(0), width: 0, height: 0);
    }

    final tw = math.min(targetWidth, srcWidth);
    final th = math.min(targetHeight, srcHeight);
    final out = Uint8List(tw * th * 4);

    for (int ty = 0; ty < th; ty++) {
      final sy = ((ty + 0.5) * srcHeight / th).floor().clamp(0, srcHeight - 1);
      final srcRow = sy * stride;
      final dstRow = ty * tw * 4;
      for (int tx = 0; tx < tw; tx++) {
        final sx = ((tx + 0.5) * srcWidth / tw).floor().clamp(0, srcWidth - 1);
        final si = srcRow + sx * 4;
        final di = dstRow + tx * 4;
        // libmpv raw format is BGRA -> swap B and R to RGBA
        out[di] = bgraBytes[si + 2];     // R
        out[di + 1] = bgraBytes[si + 1]; // G
        out[di + 2] = bgraBytes[si];     // B
        out[di + 3] = 255;               // A
      }
    }

    return RgbaFrame(rgbaBytes: out, width: tw, height: th);
  }

  /// Downsamples an RGBA frame (e.g. from GPU RepaintBoundary) cleanly without swapping channels.
  static RgbaFrame subsampleRgba({
    required Uint8List rgbaBytes,
    required int srcWidth,
    required int srcHeight,
    int targetWidth = 240,
    int targetHeight = 135,
  }) {
    if (srcWidth <= 0 || srcHeight <= 0 || rgbaBytes.length < srcWidth * srcHeight * 4) {
      return RgbaFrame(rgbaBytes: Uint8List(0), width: 0, height: 0);
    }
    final stride = rgbaBytes.length ~/ srcHeight;
    if (stride < srcWidth * 4) {
      return RgbaFrame(rgbaBytes: Uint8List(0), width: 0, height: 0);
    }

    final tw = math.min(targetWidth, srcWidth);
    final th = math.min(targetHeight, srcHeight);
    final out = Uint8List(tw * th * 4);

    for (int ty = 0; ty < th; ty++) {
      final sy = ((ty + 0.5) * srcHeight / th).floor().clamp(0, srcHeight - 1);
      final srcRow = sy * stride;
      final dstRow = ty * tw * 4;
      for (int tx = 0; tx < tw; tx++) {
        final sx = ((tx + 0.5) * srcWidth / tw).floor().clamp(0, srcWidth - 1);
        final si = srcRow + sx * 4;
        final di = dstRow + tx * 4;
        out[di] = rgbaBytes[si];
        out[di + 1] = rgbaBytes[si + 1];
        out[di + 2] = rgbaBytes[si + 2];
        out[di + 3] = 255;
      }
    }

    return RgbaFrame(rgbaBytes: out, width: tw, height: th);
  }

  /// Fast sampled mean luminance (0..255) used to detect blank/black Surface frames.
  static double computeMeanLuma(RgbaFrame frame) {
    if (!frame.isValid) return 0.0;
    final bytes = frame.rgbaBytes;
    final totalPixels = frame.width * frame.height;
    final step = math.max(1, totalPixels ~/ 512);
    double sum = 0.0;
    int count = 0;
    for (int p = 0; p < totalPixels; p += step) {
      final i = p * 4;
      sum += 0.299 * bytes[i] + 0.587 * bytes[i + 1] + 0.114 * bytes[i + 2];
      count++;
    }
    return count > 0 ? sum / count : 0.0;
  }

  /// Main entry point: analyzes an RGBA frame relative to optional previous frame state.
  static RealtimeVisionAnalysisResult analyzeFrame({
    required RgbaFrame frame,
    RgbaFrame? previousFrame,
    Float32List? previousLumaGrid,
    NormalizedRect? previousSpeakerBox,
  }) {
    final emptyGrid = Float32List(gridW * gridH);
    if (!frame.isValid) {
      return RealtimeVisionAnalysisResult(
        activeFaceBox: const NormalizedRect(left: 0.35, top: 0.16, right: 0.65, bottom: 0.62),
        primaryHairArgb: 0xFFE2E8F0,
        primaryEyeArgb: 0xFF38BDF8,
        sceneBgArgb: 0xFF0A0D16,
        hairConfidence: 0.0,
        eyeConfidence: 0.0,
        darkHairRatio: 0.0,
        activeSpeakerConfidence: 0.0,
        isSceneCut: false,
        candidateCount: 0,
        hasHeterochromia: false,
        frameLumaGrid: emptyGrid,
      );
    }

    final w = frame.width;
    final h = frame.height;
    final rgba = frame.rgbaBytes;

    // 1. Detect letterbox bars and exclude bottom 18% subtitle strip from speaker search
    final content = _detectContentBounds(rgba, w, h);
    final activeBottom = content.top + (content.bottom - content.top) * 0.82;
    final searchBounds = NormalizedRect(
      left: content.left,
      top: content.top,
      right: content.right,
      bottom: activeBottom.clamp(content.top + 0.2, content.bottom),
    );

    // 2. Compute 32x18 luma grid & global scene-cut score
    final lumaGrid = _computeLumaGrid(rgba, w, h);
    double sceneDiff = 0.0;
    bool isSceneCut = false;
    if (previousLumaGrid != null && previousLumaGrid.length == gridW * gridH) {
      double acc = 0.0;
      for (int i = 0; i < lumaGrid.length; i++) {
        acc += (lumaGrid[i] - previousLumaGrid[i]).abs();
      }
      sceneDiff = acc / lumaGrid.length;
      isSceneCut = sceneDiff > sceneCutThreshold;
    }

    // 3. Estimate background border Lab palette (left, right & top edges)
    // so bright sky/walls above a character's head are excluded from hair pigments.
    final bgBorderPixels = <int>[
      ..._sampleRgbaRect(
        rgba, w, h,
        NormalizedRect(left: content.left, top: content.top, right: content.left + 0.09, bottom: searchBounds.bottom),
        maxSamples: 120,
      ),
      ..._sampleRgbaRect(
        rgba, w, h,
        NormalizedRect(left: content.right - 0.09, top: content.top, right: content.right, bottom: searchBounds.bottom),
        maxSamples: 120,
      ),
      ..._sampleRgbaRect(
        rgba, w, h,
        NormalizedRect(left: content.left + 0.08, top: content.top, right: content.right - 0.08, bottom: content.top + 0.07),
        maxSamples: 120,
      ),
    ];
    final bgBorderLab = bgBorderPixels.isNotEmpty
        ? _medianLab(bgBorderPixels)
        : const LabColor(12.0, 0.0, 0.0);

    // 4. Detect candidate face/head regions (skin mask -> saliency fallback)
    final rawCandidates = _detectFaceCandidates(
      frame: frame,
      searchBounds: searchBounds,
      bgBorderLab: bgBorderLab,
    );

    // 5. Rank candidates to pick the active speaking character
    final ranked = _rankCandidates(
      candidates: rawCandidates,
      frame: frame,
      previousFrame: isSceneCut ? null : previousFrame,
      previousSpeakerBox: isSceneCut ? null : previousSpeakerBox,
    );

    final active = ranked.isNotEmpty
        ? ranked.first
        : SpeakerCandidate(
            box: NormalizedRect(
              left: content.left + (content.right - content.left) * 0.30,
              top: content.top + (content.bottom - content.top) * 0.18,
              right: content.left + (content.right - content.left) * 0.70,
              bottom: content.top + (content.bottom - content.top) * 0.62,
            ),
            areaScore: 0.4,
            centralityScore: 0.5,
            mouthMotionScore: 0.0,
            continuityScore: 0.0,
            totalScore: 0.35,
            fromSkinMask: false,
          );

    // 6. Extract real anatomical hair & eye pigments anchored to active face box
    final pigments = _extractSpeakerPigments(
      rgba: rgba,
      w: w,
      h: h,
      faceBox: active.box,
      content: content,
      bgBorderLab: bgBorderLab,
    );

    // 7. Sample live subtitle-zone video background color
    final sceneBgPixels = _sampleRgbaRect(
      rgba,
      w,
      h,
      NormalizedRect(
        left: content.left + (content.right - content.left) * 0.15,
        top: content.top + (content.bottom - content.top) * 0.78,
        right: content.left + (content.right - content.left) * 0.85,
        bottom: content.top + (content.bottom - content.top) * 0.94,
      ),
      maxSamples: 220,
    );
    final sceneBgArgb = sceneBgPixels.isNotEmpty
        ? _medianLab(sceneBgPixels).toArgb()
        : bgBorderLab.toArgb();

    return RealtimeVisionAnalysisResult(
      activeFaceBox: active.box,
      primaryHairArgb: pigments.primaryHairArgb,
      secondaryHairArgb: pigments.secondaryHairArgb,
      primaryEyeArgb: pigments.primaryEyeArgb,
      secondaryEyeArgb: pigments.secondaryEyeArgb,
      sceneBgArgb: sceneBgArgb,
      hairConfidence: pigments.hairConfidence,
      eyeConfidence: pigments.eyeConfidence,
      darkHairRatio: pigments.darkHairRatio,
      activeSpeakerConfidence: ranked.isNotEmpty
          ? (active.fromSkinMask
              ? (0.46 + active.totalScore * 0.52).clamp(0.46, 0.98)
              : (0.40 + active.totalScore * 0.34).clamp(0.40, 0.74))
          : 0.36,
      isSceneCut: isSceneCut,
      candidateCount: ranked.length,
      hasHeterochromia: pigments.secondaryEyeArgb != null,
      frameLumaGrid: lumaGrid,
    );
  }

  /// Detects up to 4 head/face candidate boxes anywhere in the frame (handles left/right off-center).
  static List<_RawCandidate> _detectFaceCandidates({
    required RgbaFrame frame,
    required NormalizedRect searchBounds,
    required LabColor bgBorderLab,
  }) {
    final w = frame.width;
    final h = frame.height;
    final rgba = frame.rgbaBytes;

    // Build 32x18 dual-domain skin mask (live-action YCbCr + anime cel-shaded warm peach/ivory)
    final skinGrid = Float32List(gridW * gridH);
    final salGrid = Float32List(gridW * gridH);

    final cellW = w / gridW;
    final cellH = h / gridH;

    for (int gy = 0; gy < gridH; gy++) {
      final ny = (gy + 0.5) / gridH;
      if (ny < searchBounds.top || ny > searchBounds.bottom) continue;
      final y0 = (gy * cellH).floor().clamp(0, h - 1);
      final y1 = ((gy + 1) * cellH).ceil().clamp(y0 + 1, h);

      for (int gx = 0; gx < gridW; gx++) {
        final nx = (gx + 0.5) / gridW;
        if (nx < searchBounds.left || nx > searchBounds.right) continue;
        final x0 = (gx * cellW).floor().clamp(0, w - 1);
        final x1 = ((gx + 1) * cellW).ceil().clamp(x0 + 1, w);

        int total = 0;
        int skinHits = 0;
        double salSum = 0.0;
        double edgeSum = 0.0;

        for (int y = y0; y < y1; y++) {
          final row = y * w * 4;
          for (int x = x0; x < x1; x++) {
            final i = row + x * 4;
            final r = rgba[i];
            final g = rgba[i + 1];
            final b = rgba[i + 2];
            total++;
            if (_isSkinPixel(r, g, b)) {
              skinHits++;
            }
            final lab = LabColor.fromRGB(r, g, b);
            final dist = lab.distanceTo(bgBorderLab);
            if (dist > 14.0) {
              salSum += (dist / 60.0).clamp(0.0, 1.0);
            }
            if (x > x0) {
              final prev = row + (x - 1) * 4;
              final dl = ((r - rgba[prev]).abs() +
                      (g - rgba[prev + 1]).abs() +
                      (b - rgba[prev + 2]).abs()) /
                  765.0;
              edgeSum += dl;
            }
          }
        }
        if (total > 0) {
          final idx = gy * gridW + gx;
          skinGrid[idx] = skinHits / total;
          salGrid[idx] = (0.7 * (salSum / total) + 0.3 * (edgeSum / total) * 3.0).clamp(0.0, 1.0);
        }
      }
    }

    final skinBoxes = _extractConnectedComponents(skinGrid, threshold: 0.30, fromSkin: true);
    if (skinBoxes.isNotEmpty) {
      return skinBoxes;
    }

    // Non-human / dark-lit / heavily stylized fallback using foreground saliency
    return _extractConnectedComponents(salGrid, threshold: 0.34, fromSkin: false);
  }

  static bool _isSkinPixel(int r, int g, int b) {
    // 1. Live-action YCbCr skin detector (covers broad light-to-deep human skin tones)
    final y = 0.299 * r + 0.587 * g + 0.114 * b;
    final cb = 128.0 - 0.168736 * r - 0.331264 * g + 0.5 * b;
    final cr = 128.0 + 0.5 * r - 0.418688 * g - 0.081312 * b;
    final isYCbCrSkin = y > 38.0 &&
        y < 245.0 &&
        cb >= 75.0 &&
        cb <= 132.0 &&
        cr >= 130.0 &&
        cr <= 178.0;
    if (isYCbCrSkin) return true;

    // 2. Anime cel-shaded warm ivory/peach skin detector
    final isAnimeSkin = r > 158 &&
        r >= g &&
        g >= b - 10 &&
        (r - b) >= 12 &&
        (r - b) <= 95 &&
        (r - g) >= 4 &&
        (r - g) <= 58 &&
        (g - b) <= 68;
    return isAnimeSkin;
  }

  static List<_RawCandidate> _extractConnectedComponents(
    Float32List grid, {
    required double threshold,
    required bool fromSkin,
  }) {
    final visited = List<bool>.filled(gridW * gridH, false);
    final candidates = <_RawCandidate>[];

    for (int gy = 0; gy < gridH; gy++) {
      for (int gx = 0; gx < gridW; gx++) {
        final start = gy * gridW + gx;
        if (visited[start] || grid[start] < threshold) continue;

        final queue = <int>[start];
        visited[start] = true;
        int minX = gx, maxX = gx, minY = gy, maxY = gy;
        int cells = 0;
        double sumWeight = 0.0;

        while (queue.isNotEmpty) {
          final cur = queue.removeLast();
          final cx = cur % gridW;
          final cy = cur ~/ gridW;
          cells++;
          sumWeight += grid[cur];
          if (cx < minX) minX = cx;
          if (cx > maxX) maxX = cx;
          if (cy < minY) minY = cy;
          if (cy > maxY) maxY = cy;

          for (int dy = -1; dy <= 1; dy++) {
            for (int dx = -1; dx <= 1; dx++) {
              if (dx == 0 && dy == 0) continue;
              final nx = cx + dx;
              final ny = cy + dy;
              if (nx < 0 || nx >= gridW || ny < 0 || ny >= gridH) continue;
              final nIdx = ny * gridW + nx;
              if (!visited[nIdx] && grid[nIdx] >= threshold) {
                visited[nIdx] = true;
                queue.add(nIdx);
              }
            }
          }
        }

        final bw = maxX - minX + 1;
        final bh = maxY - minY + 1;
        final boxArea = bw * bh;
        final minCells = fromSkin ? 4 : 6;
        if (cells < minCells || boxArea <= 0) continue;

        final aspect = (bw / gridW) / (bh / gridH); // Normalized W/H
        final solidity = cells / boxArea;
        if (aspect < 0.35 || aspect > 2.2 || solidity < 0.25) continue;

        final rect = NormalizedRect(
          left: (minX / gridW).clamp(0.0, 1.0),
          top: (minY / gridH).clamp(0.0, 1.0),
          right: ((maxX + 1) / gridW).clamp(0.0, 1.0),
          bottom: ((maxY + 1) / gridH).clamp(0.0, 1.0),
        );
        candidates.add(_RawCandidate(
          box: rect,
          strength: (sumWeight / cells) * math.sqrt(cells.toDouble()),
          areaFraction: boxArea / (gridW * gridH),
          fromSkinMask: fromSkin,
        ));
      }
    }

    candidates.sort((a, b) => b.strength.compareTo(a.strength));
    return candidates.take(4).toList();
  }

  static List<SpeakerCandidate> _rankCandidates({
    required List<_RawCandidate> candidates,
    required RgbaFrame frame,
    RgbaFrame? previousFrame,
    NormalizedRect? previousSpeakerBox,
  }) {
    if (candidates.isEmpty) return const [];

    final maxArea = candidates.map((c) => c.areaFraction).reduce(math.max);
    final rawMotions = candidates.map((c) {
      if (previousFrame == null ||
          !previousFrame.isValid ||
          previousFrame.width != frame.width ||
          previousFrame.height != frame.height) {
        return 0.0;
      }
      return _computeMouthMotionEnergy(frame, previousFrame, c.box);
    }).toList();
    final maxMotion = rawMotions.isEmpty ? 0.0 : rawMotions.reduce(math.max);

    final out = <SpeakerCandidate>[];
    for (int i = 0; i < candidates.length; i++) {
      final c = candidates[i];
      final areaScore = maxArea > 0 ? (c.areaFraction / maxArea).clamp(0.0, 1.0) : 0.5;
      final cx = (c.box.left + c.box.right) * 0.5;
      final cy = (c.box.top + c.box.bottom) * 0.5;
      // Rule-of-thirds / upper-center speaker preference
      final dx = (cx - 0.5).abs();
      final dy = (cy - 0.40).abs();
      final centrality = (1.0 - (dx * 1.1 + dy * 1.0)).clamp(0.0, 1.0);
      final motionScore = maxMotion > 0.015
          ? (rawMotions[i] / maxMotion).clamp(0.0, 1.0)
          : 0.0;

      double continuity = 0.0;
      if (previousSpeakerBox != null) {
        final px = (previousSpeakerBox.left + previousSpeakerBox.right) * 0.5;
        final py = (previousSpeakerBox.top + previousSpeakerBox.bottom) * 0.5;
        final dxPrev = cx - px;
        final dyPrev = cy - py;
        final d = math.sqrt(dxPrev * dxPrev + dyPrev * dyPrev);
        continuity = (1.0 - d * 2.2).clamp(0.0, 1.0);
      }

      // If mouth motion is clearly present, give it primary speaking-character weight!
      final total = maxMotion > 0.015
          ? (0.45 * motionScore + 0.30 * areaScore + 0.15 * centrality + 0.10 * continuity)
          : (0.48 * areaScore + 0.32 * centrality + 0.20 * continuity);

      out.add(SpeakerCandidate(
        box: c.box,
        areaScore: areaScore,
        centralityScore: centrality,
        mouthMotionScore: motionScore,
        continuityScore: continuity,
        totalScore: total,
        fromSkinMask: c.fromSkinMask,
      ));
    }

    out.sort((a, b) => b.totalScore.compareTo(a.totalScore));
    return out;
  }

  static double _computeMouthMotionEnergy(
    RgbaFrame curr,
    RgbaFrame prev,
    NormalizedRect faceBox,
  ) {
    final fw = faceBox.right - faceBox.left;
    final fh = faceBox.bottom - faceBox.top;

    // Lower jaw / mouth region
    final mouthBox = NormalizedRect(
      left: faceBox.left + fw * 0.20,
      top: faceBox.top + fh * 0.55,
      right: faceBox.left + fw * 0.80,
      bottom: faceBox.top + fh * 0.88,
    );
    // Upper forehead / stable head reference region to cancel global camera shake
    final upperBox = NormalizedRect(
      left: faceBox.left + fw * 0.20,
      top: faceBox.top + fh * 0.08,
      right: faceBox.left + fw * 0.80,
      bottom: faceBox.top + fh * 0.35,
    );

    final mouthDiff = _meanLumaDiffInRect(curr, prev, mouthBox);
    final upperDiff = _meanLumaDiffInRect(curr, prev, upperBox);
    return math.max(0.0, mouthDiff - upperDiff * 0.35);
  }

  static double _meanLumaDiffInRect(RgbaFrame curr, RgbaFrame prev, NormalizedRect r) {
    final w = curr.width;
    final h = curr.height;
    final x0 = (r.left.clamp(0.0, 1.0) * w).floor();
    final x1 = (r.right.clamp(0.0, 1.0) * w).ceil().clamp(x0 + 1, w);
    final y0 = (r.top.clamp(0.0, 1.0) * h).floor();
    final y1 = (r.bottom.clamp(0.0, 1.0) * h).ceil().clamp(y0 + 1, h);

    double diffSum = 0.0;
    int count = 0;
    for (int y = y0; y < y1; y++) {
      final row = y * w * 4;
      for (int x = x0; x < x1; x++) {
        final i = row + x * 4;
        final lc = 0.299 * curr.rgbaBytes[i] +
            0.587 * curr.rgbaBytes[i + 1] +
            0.114 * curr.rgbaBytes[i + 2];
        final lp = 0.299 * prev.rgbaBytes[i] +
            0.587 * prev.rgbaBytes[i + 1] +
            0.114 * prev.rgbaBytes[i + 2];
        diffSum += (lc - lp).abs() / 255.0;
        count++;
      }
    }
    return count > 0 ? diffSum / count : 0.0;
  }

  static _ExtractedSpeakerPigments _extractSpeakerPigments({
    required Uint8List rgba,
    required int w,
    required int h,
    required NormalizedRect faceBox,
    required NormalizedRect content,
    required LabColor bgBorderLab,
  }) {
    final fw = faceBox.right - faceBox.left;
    final fh = faceBox.bottom - faceBox.top;

    // Median skin color of central cheeks/nose so we strictly strip skin from hair & iris ROIs
    final skinPixels = _sampleRgbaRect(
      rgba,
      w,
      h,
      NormalizedRect(
        left: faceBox.left + fw * 0.25,
        top: faceBox.top + fh * 0.48,
        right: faceBox.left + fw * 0.75,
        bottom: faceBox.top + fh * 0.78,
      ),
      maxSamples: 180,
    ).where((px) => _isSkinPixel((px >> 16) & 0xFF, (px >> 8) & 0xFF, px & 0xFF)).toList();

    final faceSkinLab = skinPixels.isNotEmpty
        ? _medianLab(skinPixels)
        : const LabColor(68.0, 14.0, 20.0);

    // 1. Hair Crown + Forehead Bangs + Side-Locks ROI
    final crownBox = NormalizedRect(
      left: (faceBox.left - fw * 0.22).clamp(content.left, content.right),
      top: (faceBox.top - fh * 0.58).clamp(content.top, content.bottom),
      right: (faceBox.right + fw * 0.22).clamp(content.left, content.right),
      bottom: (faceBox.top + fh * 0.16).clamp(content.top, content.bottom),
    );
    final bangsBox = NormalizedRect(
      left: (faceBox.left + fw * 0.08).clamp(content.left, content.right),
      top: (faceBox.top - fh * 0.18).clamp(content.top, content.bottom),
      right: (faceBox.right - fw * 0.08).clamp(content.left, content.right),
      bottom: (faceBox.top + fh * 0.14).clamp(content.top, content.bottom),
    );
    final leftLockBox = NormalizedRect(
      left: (faceBox.left - fw * 0.28).clamp(content.left, content.right),
      top: (faceBox.top + fh * 0.05).clamp(content.top, content.bottom),
      right: (faceBox.left + fw * 0.06).clamp(content.left, content.right),
      bottom: (faceBox.top + fh * 0.65).clamp(content.top, content.bottom),
    );
    final rightLockBox = NormalizedRect(
      left: (faceBox.right - fw * 0.06).clamp(content.left, content.right),
      top: (faceBox.top + fh * 0.05).clamp(content.top, content.bottom),
      right: (faceBox.right + fw * 0.28).clamp(content.left, content.right),
      bottom: (faceBox.top + fh * 0.65).clamp(content.top, content.bottom),
    );

    final rawHairPixels = <int>[
      ..._sampleRgbaRect(rgba, w, h, crownBox, maxSamples: 320),
      ..._sampleRgbaRect(rgba, w, h, bangsBox, maxSamples: 180),
      ..._sampleRgbaRect(rgba, w, h, leftLockBox, maxSamples: 140),
      ..._sampleRgbaRect(rgba, w, h, rightLockBox, maxSamples: 140),
    ];

    final filteredHair = <int>[];
    int darkHairCount = 0;
    for (final px in rawHairPixels) {
      final lab = LabColor.fromArgb(px);
      final isSkin = skinPixels.isNotEmpty && lab.distanceTo(faceSkinLab) < 15.0;
      if (isSkin) continue;
      final isBg = lab.distanceTo(bgBorderLab) < 15.0 && bgBorderLab.distanceTo(const LabColor(0, 0, 0)) > 16.0;
      if (isBg) continue;
      // Record dark hair legitimately (L* < 20 and low chroma)
      final chroma = math.sqrt(lab.a * lab.a + lab.b * lab.b);
      if (lab.l < 20.0 && chroma < 14.0) {
        darkHairCount++;
      }
      filteredHair.add(px);
    }

    final darkHairRatio =
        filteredHair.isNotEmpty ? (darkHairCount / filteredHair.length).clamp(0.0, 1.0) : 0.0;

    int primaryHair;
    int? secondaryHair;
    if (filteredHair.isEmpty) {
      primaryHair = rawHairPixels.isNotEmpty ? _medianLab(rawHairPixels).toArgb() : 0xFFE2E8F0;
    } else if (darkHairRatio >= 0.55) {
      // Preserve true jet-black / midnight-dark hair pigment instead of discarding it!
      final darkOnly = filteredHair.where((px) => LabColor.fromArgb(px).l < 24.0).toList();
      primaryHair = darkOnly.isNotEmpty ? _medianLab(darkOnly).toArgb() : 0xFF18181B;
    } else {
      final rankedHair = CharacterColorExtractor.extractRankedPigments(
        filteredHair,
        k: 3,
        preferSaturated: false,
      );
      primaryHair = rankedHair.first;
      if (rankedHair.length > 1) {
        final d = LabColor.fromArgb(primaryHair).distanceTo(LabColor.fromArgb(rankedHair[1]));
        if (d > 22.0) secondaryHair = rankedHair[1];
      }
    }

    // 2. Left & Right Iris ROIs (inside upper half of face box)
    final eyeTop = (faceBox.top + fh * 0.20).clamp(content.top, content.bottom);
    final eyeBot = (faceBox.top + fh * 0.54).clamp(eyeTop + 0.02, content.bottom);
    final midX = (faceBox.left + faceBox.right) * 0.5;
    final leftIrisRaw = _sampleRgbaRect(
      rgba,
      w,
      h,
      NormalizedRect(
        left: (faceBox.left + fw * 0.14).clamp(content.left, content.right),
        top: eyeTop,
        right: (midX - fw * 0.03).clamp(content.left, content.right),
        bottom: eyeBot,
      ),
      maxSamples: 180,
    );
    final rightIrisRaw = _sampleRgbaRect(
      rgba,
      w,
      h,
      NormalizedRect(
        left: (midX + fw * 0.03).clamp(content.left, content.right),
        top: eyeTop,
        right: (faceBox.right - fw * 0.14).clamp(content.left, content.right),
        bottom: eyeBot,
      ),
      maxSamples: 180,
    );

    List<int> filterIris(List<int> pxList) {
      final res = <int>[];
      for (final px in pxList) {
        final lab = LabColor.fromArgb(px);
        final chroma = math.sqrt(lab.a * lab.a + lab.b * lab.b);
        // Strip bright white sclera, dark lashes/pupil, and facial skin
        if (lab.l > 82.0 && chroma < 13.0) continue;
        if (lab.l < 9.0) continue;
        if (skinPixels.isNotEmpty && lab.distanceTo(faceSkinLab) < 14.0) continue;
        res.add(px);
      }
      return res;
    }

    final leftIris = filterIris(leftIrisRaw);
    final rightIris = filterIris(rightIrisRaw);

    int primaryEye;
    int? secondaryEye;
    if (leftIris.isEmpty && rightIris.isEmpty) {
      primaryEye = primaryHair;
    } else if (leftIris.isEmpty) {
      primaryEye = CharacterColorExtractor.extractRankedPigments(
        rightIris, k: 3, preferSaturated: true,
      ).first;
    } else {
      final lRanked = CharacterColorExtractor.extractRankedPigments(
        leftIris, k: 3, preferSaturated: true,
      );
      primaryEye = lRanked.first;
      if (rightIris.isNotEmpty) {
        final rRanked = CharacterColorExtractor.extractRankedPigments(
          rightIris, k: 3, preferSaturated: true,
        );
        final delta = LabColor.fromArgb(primaryEye).distanceTo(LabColor.fromArgb(rRanked.first));
        if (delta > 24.0) {
          secondaryEye = rRanked.first;
        }
      }
    }

    final hairConf = (filteredHair.length / 180.0).clamp(0.35, 0.98);
    final eyeConf = ((leftIris.length + rightIris.length) / 80.0).clamp(0.28, 0.96);

    return _ExtractedSpeakerPigments(
      primaryHairArgb: primaryHair,
      secondaryHairArgb: secondaryHair,
      primaryEyeArgb: primaryEye,
      secondaryEyeArgb: secondaryEye,
      hairConfidence: hairConf,
      eyeConfidence: eyeConf,
      darkHairRatio: darkHairRatio,
    );
  }

  static NormalizedRect _detectContentBounds(Uint8List rgba, int w, int h) {
    double rowMeanLuma(int y) {
      final row = y * w * 4;
      double sum = 0.0;
      for (int x = 0; x < w; x += 2) {
        final i = row + x * 4;
        sum += 0.299 * rgba[i] + 0.587 * rgba[i + 1] + 0.114 * rgba[i + 2];
      }
      return sum / ((w + 1) ~/ 2);
    }

    double colMeanLuma(int x) {
      double sum = 0.0;
      for (int y = 0; y < h; y += 2) {
        final i = (y * w + x) * 4;
        sum += 0.299 * rgba[i] + 0.587 * rgba[i + 1] + 0.114 * rgba[i + 2];
      }
      return sum / ((h + 1) ~/ 2);
    }

    int top = 0;
    while (top < (h * 0.22).floor() && rowMeanLuma(top) < 12.0) {
      top++;
    }
    int bottom = h - 1;
    while (bottom > (h * 0.78).floor() && rowMeanLuma(bottom) < 12.0) {
      bottom--;
    }
    int left = 0;
    while (left < (w * 0.22).floor() && colMeanLuma(left) < 12.0) {
      left++;
    }
    int right = w - 1;
    while (right > (w * 0.78).floor() && colMeanLuma(right) < 12.0) {
      right--;
    }

    return NormalizedRect(
      left: left / w,
      top: top / h,
      right: (right + 1) / w,
      bottom: (bottom + 1) / h,
    );
  }

  static Float32List _computeLumaGrid(Uint8List rgba, int w, int h) {
    final grid = Float32List(gridW * gridH);
    final cellW = w / gridW;
    final cellH = h / gridH;
    for (int gy = 0; gy < gridH; gy++) {
      final y0 = (gy * cellH).floor().clamp(0, h - 1);
      final y1 = ((gy + 1) * cellH).ceil().clamp(y0 + 1, h);
      for (int gx = 0; gx < gridW; gx++) {
        final x0 = (gx * cellW).floor().clamp(0, w - 1);
        final x1 = ((gx + 1) * cellW).ceil().clamp(x0 + 1, w);
        double sum = 0.0;
        int n = 0;
        for (int y = y0; y < y1; y++) {
          final row = y * w * 4;
          for (int x = x0; x < x1; x++) {
            final i = row + x * 4;
            sum += (0.299 * rgba[i] + 0.587 * rgba[i + 1] + 0.114 * rgba[i + 2]) / 255.0;
            n++;
          }
        }
        grid[gy * gridW + gx] = n > 0 ? sum / n : 0.0;
      }
    }
    return grid;
  }

  static List<int> _sampleRgbaRect(
    Uint8List rgba,
    int w,
    int h,
    NormalizedRect rect, {
    int maxSamples = 250,
  }) {
    final x0 = (rect.left.clamp(0.0, 1.0) * w).floor().clamp(0, w - 1);
    final x1 = (rect.right.clamp(0.0, 1.0) * w).ceil().clamp(x0 + 1, w);
    final y0 = (rect.top.clamp(0.0, 1.0) * h).floor().clamp(0, h - 1);
    final y1 = (rect.bottom.clamp(0.0, 1.0) * h).ceil().clamp(y0 + 1, h);

    final area = (x1 - x0) * (y1 - y0);
    final step = math.max(1, math.sqrt(area / maxSamples).floor());
    final out = <int>[];
    for (int y = y0; y < y1; y += step) {
      final row = y * w * 4;
      for (int x = x0; x < x1; x += step) {
        final i = row + x * 4;
        out.add(0xFF000000 | (rgba[i] << 16) | (rgba[i + 1] << 8) | rgba[i + 2]);
      }
    }
    return out;
  }

  static LabColor _medianLab(List<int> argbPixels) {
    final ls = <double>[];
    final as = <double>[];
    final bs = <double>[];
    for (final px in argbPixels) {
      final lab = LabColor.fromArgb(px);
      ls.add(lab.l);
      as.add(lab.a);
      bs.add(lab.b);
    }
    ls.sort();
    as.sort();
    bs.sort();
    final mid = ls.length ~/ 2;
    return LabColor(ls[mid], as[mid], bs[mid]);
  }
}

class _RawCandidate {
  final NormalizedRect box;
  final double strength;
  final double areaFraction;
  final bool fromSkinMask;

  const _RawCandidate({
    required this.box,
    required this.strength,
    required this.areaFraction,
    required this.fromSkinMask,
  });
}

class _ExtractedSpeakerPigments {
  final int primaryHairArgb;
  final int? secondaryHairArgb;
  final int primaryEyeArgb;
  final int? secondaryEyeArgb;
  final double hairConfidence;
  final double eyeConfidence;
  final double darkHairRatio;

  const _ExtractedSpeakerPigments({
    required this.primaryHairArgb,
    this.secondaryHairArgb,
    required this.primaryEyeArgb,
    this.secondaryEyeArgb,
    required this.hairConfidence,
    required this.eyeConfidence,
    required this.darkHairRatio,
  });
}
