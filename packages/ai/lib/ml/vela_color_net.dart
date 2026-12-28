import 'dart:convert';
import 'dart:math' as math;

import '../styling/character_color_extractor.dart';
import '../styling/readability_guard.dart';
import 'vela_color_net_weights.dart';

/// Strategy classes predicted by VelaColorNet's multi-task strategy head.
enum VelaColorNetStrategy {
  hairPrimary('شعر أساسي'),
  eyePrimary('عين أساسي'),
  hairFillEyeOutline('شعر + إطار عين'),
  eyeFillHairOutline('عين + إطار شعر');

  final String labelAr;
  const VelaColorNetStrategy(this.labelAr);
}

/// 24-feature input specification for VelaColorNet inference.
class VelaColorNetInput {
  final int hairArgb;
  final int eyeArgb;
  final int? secondaryEyeArgb;
  final int sceneBgArgb;
  final double modeHairWeight; // 0.0 = exact eye, 0.55 = auto, 1.0 = exact hair
  final double vibrancy;       // 0.0 .. 1.0
  final double fidelity;       // 0.0 .. 1.0 (1.0 = strictest pigment hue match)
  final double hairConfidence; // 0.0 .. 1.0
  final double eyeConfidence;  // 0.0 .. 1.0
  final double darkHairRatio;  // 0.0 .. 1.0

  const VelaColorNetInput({
    required this.hairArgb,
    required this.eyeArgb,
    this.secondaryEyeArgb,
    this.sceneBgArgb = 0xFF0A0D16,
    this.modeHairWeight = 0.55,
    this.vibrancy = 0.72,
    this.fidelity = 0.85,
    this.hairConfidence = 0.85,
    this.eyeConfidence = 0.80,
    this.darkHairRatio = 0.0,
  });

  List<double> toFeatureVector() {
    final hair = LabColor.fromArgb(hairArgb);
    final eye = LabColor.fromArgb(eyeArgb);
    final bg = LabColor.fromArgb(sceneBgArgb);

    final hairC = math.sqrt(hair.a * hair.a + hair.b * hair.b);
    final hairH = math.atan2(hair.b, hair.a);
    final eyeC = math.sqrt(eye.a * eye.a + eye.b * eye.b);
    final eyeH = math.atan2(eye.b, eye.a);
    final bgC = math.sqrt(bg.a * bg.a + bg.b * bg.b);
    final deltaE = hair.distanceTo(eye) / 100.0;
    final hasHetero = secondaryEyeArgb != null && secondaryEyeArgb != eyeArgb ? 1.0 : 0.0;

    return [
      hair.l / 100.0,
      hair.a / 128.0,
      hair.b / 128.0,
      hairC / 128.0,
      math.sin(hairH),
      math.cos(hairH),
      eye.l / 100.0,
      eye.a / 128.0,
      eye.b / 128.0,
      eyeC / 128.0,
      math.sin(eyeH),
      math.cos(eyeH),
      deltaE,
      hasHetero,
      bg.l / 100.0,
      bg.a / 128.0,
      bg.b / 128.0,
      bgC / 128.0,
      modeHairWeight.clamp(0.0, 1.0),
      vibrancy.clamp(0.0, 1.0),
      fidelity.clamp(0.0, 1.0),
      hairConfidence.clamp(0.0, 1.0),
      eyeConfidence.clamp(0.0, 1.0),
      darkHairRatio.clamp(0.0, 1.0),
    ];
  }
}

/// Output of VelaColorNet multi-task neural inference.
class VelaColorNetPrediction {
  final int primaryArgb;
  final int outlineArgb;
  final int glowArgb;
  final double outlineWidth;
  final int? secondaryGradientArgb;
  final VelaColorNetStrategy recommendedStrategy;
  final List<double> strategyProbabilities;
  final double contrastRatio;
  final String modelVersion;

  const VelaColorNetPrediction({
    required this.primaryArgb,
    required this.outlineArgb,
    required this.glowArgb,
    required this.outlineWidth,
    this.secondaryGradientArgb,
    required this.recommendedStrategy,
    required this.strategyProbabilities,
    required this.contrastRatio,
    required this.modelVersion,
  });
}

/// Raw numeric forward-pass outputs (used for Python-vs-Dart parity verification).
class VelaColorNetRawOutput {
  final List<double> colorOutput;
  final List<double> strategyLogits;

  const VelaColorNetRawOutput({
    required this.colorOutput,
    required this.strategyLogits,
  });
}

/// Pure-Dart neural inference runtime for VelaColorNet (< 0.15ms per frame).
/// Mirrors ml/train_subtitle_color_model.py exactly:
/// StandardScaler(24) -> Dense(64)+SiLU -> ResBlock(64) -> Dense(48)+SiLU -> ColorHead(10) + StrategyHead(4).
class VelaColorNet {
  final String version;
  final int coloredCorpusCount;
  final int trainingSampleCount;
  final double heldOutPrimaryDeltaE;
  final double heldOutWcagAaPct;

  final List<double> _mean;
  final List<double> _std;
  final List<double> _w1, _b1;
  final List<double> _wr1, _br1;
  final List<double> _wr2, _br2;
  final List<double> _w2, _b2;
  final List<double> _wc, _bc;
  final List<double> _ws, _bs;

  const VelaColorNet._({
    required this.version,
    required this.coloredCorpusCount,
    required this.trainingSampleCount,
    required this.heldOutPrimaryDeltaE,
    required this.heldOutWcagAaPct,
    required List<double> mean,
    required List<double> std,
    required List<double> w1,
    required List<double> b1,
    required List<double> wr1,
    required List<double> br1,
    required List<double> wr2,
    required List<double> br2,
    required List<double> w2,
    required List<double> b2,
    required List<double> wc,
    required List<double> bc,
    required List<double> ws,
    required List<double> bs,
  })  : _mean = mean,
        _std = std,
        _w1 = w1,
        _b1 = b1,
        _wr1 = wr1,
        _br1 = br1,
        _wr2 = wr2,
        _br2 = br2,
        _w2 = w2,
        _b2 = b2,
        _wc = wc,
        _bc = bc,
        _ws = ws,
        _bs = bs;

  /// Loads the embedded trained weights compiled directly into the Dart package.
  factory VelaColorNet.trainedDefault() {
    return const VelaColorNet._(
      version: VelaColorNetWeights.modelVersion,
      coloredCorpusCount: VelaColorNetWeights.coloredCorpusCount,
      trainingSampleCount: VelaColorNetWeights.trainingSampleCount,
      heldOutPrimaryDeltaE: VelaColorNetWeights.heldOutPrimaryDeltaE,
      heldOutWcagAaPct: VelaColorNetWeights.heldOutWcagAaPct,
      mean: VelaColorNetWeights.scalerMean,
      std: VelaColorNetWeights.scalerStd,
      w1: VelaColorNetWeights.w1,
      b1: VelaColorNetWeights.b1,
      wr1: VelaColorNetWeights.wr1,
      br1: VelaColorNetWeights.br1,
      wr2: VelaColorNetWeights.wr2,
      br2: VelaColorNetWeights.br2,
      w2: VelaColorNetWeights.w2,
      b2: VelaColorNetWeights.b2,
      wc: VelaColorNetWeights.wc,
      bc: VelaColorNetWeights.bc,
      ws: VelaColorNetWeights.ws,
      bs: VelaColorNetWeights.bs,
    );
  }

  /// Loads a trained model directly from `assets/ml/vela_character_color_model.json`.
  factory VelaColorNet.fromJsonString(String rawJson) {
    final map = jsonDecode(rawJson) as Map<String, dynamic>;
    final weights = map['weights'] as Map<String, dynamic>;
    final corpus = map['corpus_stats'] as Map<String, dynamic>? ?? const {};
    final benchmarks = (map['benchmarks'] as List<dynamic>? ?? const []);

    double de = VelaColorNetWeights.heldOutPrimaryDeltaE;
    double aa = VelaColorNetWeights.heldOutWcagAaPct;
    for (final b in benchmarks) {
      if (b is Map<String, dynamic> && b['model'] == 'VelaColorNet') {
        de = (b['primary_delta_e'] as num?)?.toDouble() ?? de;
        aa = (b['wcag_aa_pct'] as num?)?.toDouble() ?? aa;
      }
    }

    List<double> flatten(dynamic node) {
      final out = <double>[];
      void visit(dynamic v) {
        if (v is num) {
          out.add(v.toDouble());
        } else if (v is List) {
          for (final item in v) {
            visit(item);
          }
        }
      }
      visit(node);
      return out;
    }

    return VelaColorNet._(
      version: map['version'] as String? ?? '1.0.0',
      coloredCorpusCount: (corpus['unique_styles'] as num?)?.toInt() ?? 0,
      trainingSampleCount: (corpus['total_paired_samples'] as num?)?.toInt() ?? 0,
      heldOutPrimaryDeltaE: de,
      heldOutWcagAaPct: aa,
      mean: flatten(map['scaler_mean']),
      std: flatten(map['scaler_std']),
      w1: flatten(weights['w1']),
      b1: flatten(weights['b1']),
      wr1: flatten(weights['wr1']),
      br1: flatten(weights['br1']),
      wr2: flatten(weights['wr2']),
      br2: flatten(weights['br2']),
      w2: flatten(weights['w2']),
      b2: flatten(weights['b2']),
      wc: flatten(weights['wc']),
      bc: flatten(weights['bc']),
      ws: flatten(weights['ws']),
      bs: flatten(weights['bs']),
    );
  }

  /// Exact raw forward pass for numerical parity tests against Python trainer.
  VelaColorNetRawOutput forwardRaw(List<double> features) {
    final x = List<double>.filled(24, 0.0);
    for (int i = 0; i < 24; i++) {
      final s = _std[i].abs() < 1e-6 ? 1.0 : _std[i];
      x[i] = (features[i] - _mean[i]) / s;
    }

    final h1 = _dense(x, _w1, _b1, 24, 64, applySilu: true);
    final hr1 = _dense(h1, _wr1, _br1, 64, 64, applySilu: true);
    final hr2 = _dense(hr1, _wr2, _br2, 64, 64, applySilu: true);

    final hRes = List<double>.filled(64, 0.0);
    for (int i = 0; i < 64; i++) {
      hRes[i] = h1[i] + hr2[i];
    }

    final h2 = _dense(hRes, _w2, _b2, 64, 48, applySilu: true);
    final outC = _dense(h2, _wc, _bc, 48, 10, applySilu: false);
    final outS = _dense(h2, _ws, _bs, 48, 4, applySilu: false);

    return VelaColorNetRawOutput(colorOutput: outC, strategyLogits: outS);
  }

  /// Predicts finalized, hue-faithful, WCAG-readable subtitle styling for a speaking character.
  VelaColorNetPrediction predict(
    VelaColorNetInput input, {
    bool enforceStrictExactSource = false,
  }) {
    final raw = forwardRaw(input.toFeatureVector());
    final c = raw.colorOutput;

    // Decode CIE-L*a*b* outputs
    var predPrimaryLab = LabColor(
      (c[0] * 100.0).clamp(12.0, 96.0),
      (c[1] * 128.0).clamp(-118.0, 118.0),
      (c[2] * 128.0).clamp(-118.0, 118.0),
    );
    var predOutlineLab = LabColor(
      (c[3] * 100.0).clamp(2.0, 94.0),
      (c[4] * 128.0).clamp(-90.0, 90.0),
      (c[5] * 128.0).clamp(-90.0, 90.0),
    );
    final predGlowLab = LabColor(
      (c[6] * 100.0).clamp(12.0, 95.0),
      (c[7] * 128.0).clamp(-105.0, 105.0),
      (c[8] * 128.0).clamp(-105.0, 105.0),
    );
    final outlineWidth = (c[9] * 3.5 + 1.5).clamp(1.8, 4.8);

    // Strategy probabilities (softmax)
    final probs = _softmax(raw.strategyLogits);
    int bestStratIdx = 0;
    for (int i = 1; i < probs.length; i++) {
      if (probs[i] > probs[bestStratIdx]) bestStratIdx = i;
    }

    // Hue-preserving fidelity refinement anchored to the chosen hair or eye pigment.
    // Strict exact modes use full fidelity; auto/fansub modes blend gently (0.55x)
    // so subtitles unmistakably honor the speaking character's true hair/eye hue
    // while retaining the fansub-trained luminous fill and contrasting outline.
    final useHairAnchor = enforceStrictExactSource
        ? input.modeHairWeight >= 0.5
        : (input.modeHairWeight >= 0.52 ||
            bestStratIdx == VelaColorNetStrategy.hairPrimary.index ||
            bestStratIdx == VelaColorNetStrategy.hairFillEyeOutline.index);
    final srcArgb = useHairAnchor ? input.hairArgb : input.eyeArgb;
    final srcLab = LabColor.fromArgb(srcArgb);
    final srcC = math.sqrt(srcLab.a * srcLab.a + srcLab.b * srcLab.b);
    final srcH = math.atan2(srcLab.b, srcLab.a);
    final bgLab = LabColor.fromArgb(input.sceneBgArgb);
    final baseFidelity = input.fidelity.clamp(0.0, 1.0);
    final f = enforceStrictExactSource ? baseFidelity : (baseFidelity * 0.55);

    if (srcC >= 8.0) {
      final targetL = srcLab.l < 48.0 && bgLab.l < 42.0
          ? (62.0 + input.vibrancy * 14.0)
          : srcLab.l.clamp(22.0, 94.0);
      final targetC = (srcC * (0.85 + 0.30 * input.vibrancy)).clamp(srcC * 0.78, 105.0);
      final exactHueLab = LabColor(
        targetL,
        targetC * math.cos(srcH),
        targetC * math.sin(srcH),
      );
      predPrimaryLab = LabColor(
        predPrimaryLab.l + (exactHueLab.l - predPrimaryLab.l) * f,
        predPrimaryLab.a + (exactHueLab.a - predPrimaryLab.a) * f,
        predPrimaryLab.b + (exactHueLab.b - predPrimaryLab.b) * f,
      );
    } else {
      // Neutral white/silver/black hair -> blend delicately toward crisp readable tone
      final safeL = srcLab.l < 35.0 && bgLab.l < 35.0 ? 84.0 : srcLab.l.clamp(16.0, 95.0);
      predPrimaryLab = LabColor(
        predPrimaryLab.l + (safeL - predPrimaryLab.l) * f,
        predPrimaryLab.a * (1.0 - f * 0.6),
        predPrimaryLab.b * (1.0 - f * 0.6),
      );
    }

    var primaryArgb = predPrimaryLab.toArgb();
    var outlineArgb = predOutlineLab.toArgb();

    // Readability Guard safety net against both outline AND real live scene background
    final bgContrast = ReadabilityGuard.calculateContrastRatio(primaryArgb, input.sceneBgArgb);
    final outlineContrast = ReadabilityGuard.calculateContrastRatio(primaryArgb, outlineArgb);
    if (outlineContrast < 4.5) {
      final pLum = ReadabilityGuard.calculateRelativeLuminance(primaryArgb);
      outlineArgb = pLum >= 0.30 ? 0xFF0A0D14 : 0xFFF8FAFC;
    }
    if (bgContrast < 3.0 && outlineContrast < 5.5) {
      final spec = ReadabilityGuard.enforceReadability(
        candidateColorArgb: primaryArgb,
        estimatedBackgroundArgb: input.sceneBgArgb,
        targetRatio: 5.5,
      );
      outlineArgb = spec.outlineColorArgb;
    }

    final finalContrast = ReadabilityGuard.calculateContrastRatio(primaryArgb, outlineArgb);
    final heteroEnd = input.secondaryEyeArgb != null && input.modeHairWeight <= 0.45
        ? input.secondaryEyeArgb
        : null;

    return VelaColorNetPrediction(
      primaryArgb: primaryArgb,
      outlineArgb: outlineArgb,
      glowArgb: predGlowLab.toArgb(),
      outlineWidth: outlineWidth,
      secondaryGradientArgb: heteroEnd,
      recommendedStrategy: VelaColorNetStrategy.values[bestStratIdx],
      strategyProbabilities: probs,
      contrastRatio: finalContrast,
      modelVersion: version,
    );
  }

  static List<double> _dense(
    List<double> input,
    List<double> w,
    List<double> b,
    int inDim,
    int outDim, {
    required bool applySilu,
  }) {
    final out = List<double>.filled(outDim, 0.0);
    for (int j = 0; j < outDim; j++) {
      double acc = b[j];
      for (int i = 0; i < inDim; i++) {
        acc += input[i] * w[i * outDim + j];
      }
      if (applySilu) {
        final clamped = acc.clamp(-30.0, 30.0);
        acc = acc / (1.0 + math.exp(-clamped));
      }
      out[j] = acc;
    }
    return out;
  }

  static List<double> _softmax(List<double> logits) {
    final maxVal = logits.reduce(math.max);
    final exps = logits.map((v) => math.exp((v - maxVal).clamp(-30.0, 30.0))).toList();
    final sum = exps.reduce((a, b) => a + b);
    return exps.map((v) => v / sum).toList();
  }
}
