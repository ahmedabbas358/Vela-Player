import 'dart:typed_data';

import '../ml/vela_color_net.dart';
import '../models/character_palette.dart';
import 'character_color_extractor.dart';
import 'realtime_speaker_vision_analyzer.dart';

/// User-configurable mode for zero-wait real-time speaking-character coloring.
enum RealtimeColorMode {
  autoMl('تلقائي ذكي (AI)', 'يختار النموذج تلقائياً بين الشعر والعين مع تنسيق فانسب', 0.55),
  exactHair('لون الشعر بالضبط', 'يطابق لون شعر الشخصية المتحدثة بدقة عالية', 1.0),
  exactEye('لون العين بالضبط', 'يطابق لون عين الشخصية المتحدثة (مع تغاير العينين)', 0.0),
  fansubDual('أسلوب الفانسب المزدوج', 'تعبئة بلون الشعر وإطار متباين بلون العين', 0.75),
  hairEyeBlend('مزيج الشعر والعين', 'توازن قابل للضبط بين لون الشعر والعين', 0.50);

  final String labelAr;
  final String descriptionAr;
  final double defaultHairWeight;
  const RealtimeColorMode(this.labelAr, this.descriptionAr, this.defaultHairWeight);
}

/// Complete persisted configuration for automatic real-time speaking-character coloring.
class RealtimeColoringConfig {
  final bool enabled;
  final RealtimeColorMode mode;
  final double hairEyeBlend;       // 0.0 = eye .. 1.0 = hair (used in hairEyeBlend mode)
  final double colorFidelity;      // 0.0 .. 1.0 (default 0.88 for exact hair/eye match)
  final double vibrancy;           // 0.0 .. 1.0
  final bool coloredOutlineEnabled;
  final double smoothingStrength;  // 0.0 (instant) .. 0.85 (ultra-smooth)
  final int sampleIntervalMs;      // 250 = ultra, 450 = balanced, 900 = battery saver
  final double minConfidence;      // 0.25 .. 0.90
  final bool autoRememberCharacters;

  const RealtimeColoringConfig({
    this.enabled = true,
    this.mode = RealtimeColorMode.autoMl,
    this.hairEyeBlend = 0.55,
    this.colorFidelity = 0.88,
    this.vibrancy = 0.72,
    this.coloredOutlineEnabled = true,
    this.smoothingStrength = 0.35,
    this.sampleIntervalMs = 450,
    this.minConfidence = 0.35,
    this.autoRememberCharacters = true,
  });

  static const RealtimeColoringConfig animeExactHair = RealtimeColoringConfig(
    enabled: true,
    mode: RealtimeColorMode.exactHair,
    colorFidelity: 0.94,
    vibrancy: 0.78,
    smoothingStrength: 0.28,
    sampleIntervalMs: 250,
  );

  static const RealtimeColoringConfig animeExactEye = RealtimeColoringConfig(
    enabled: true,
    mode: RealtimeColorMode.exactEye,
    colorFidelity: 0.94,
    vibrancy: 0.80,
    smoothingStrength: 0.28,
    sampleIntervalMs: 250,
  );

  static const RealtimeColoringConfig fansubCinema = RealtimeColoringConfig(
    enabled: true,
    mode: RealtimeColorMode.fansubDual,
    colorFidelity: 0.88,
    vibrancy: 0.74,
    coloredOutlineEnabled: true,
    smoothingStrength: 0.35,
    sampleIntervalMs: 450,
  );

  static const RealtimeColoringConfig batterySaver = RealtimeColoringConfig(
    enabled: true,
    mode: RealtimeColorMode.autoMl,
    colorFidelity: 0.82,
    vibrancy: 0.68,
    smoothingStrength: 0.52,
    sampleIntervalMs: 900,
  );

  double get effectiveHairWeight =>
      mode == RealtimeColorMode.hairEyeBlend ? hairEyeBlend : mode.defaultHairWeight;

  RealtimeColoringConfig copyWith({
    bool? enabled,
    RealtimeColorMode? mode,
    double? hairEyeBlend,
    double? colorFidelity,
    double? vibrancy,
    bool? coloredOutlineEnabled,
    double? smoothingStrength,
    int? sampleIntervalMs,
    double? minConfidence,
    bool? autoRememberCharacters,
  }) {
    return RealtimeColoringConfig(
      enabled: enabled ?? this.enabled,
      mode: mode ?? this.mode,
      hairEyeBlend: hairEyeBlend ?? this.hairEyeBlend,
      colorFidelity: colorFidelity ?? this.colorFidelity,
      vibrancy: vibrancy ?? this.vibrancy,
      coloredOutlineEnabled: coloredOutlineEnabled ?? this.coloredOutlineEnabled,
      smoothingStrength: smoothingStrength ?? this.smoothingStrength,
      sampleIntervalMs: sampleIntervalMs ?? this.sampleIntervalMs,
      minConfidence: minConfidence ?? this.minConfidence,
      autoRememberCharacters: autoRememberCharacters ?? this.autoRememberCharacters,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'mode': mode.name,
        'hairEyeBlend': hairEyeBlend,
        'colorFidelity': colorFidelity,
        'vibrancy': vibrancy,
        'coloredOutlineEnabled': coloredOutlineEnabled,
        'smoothingStrength': smoothingStrength,
        'sampleIntervalMs': sampleIntervalMs,
        'minConfidence': minConfidence,
        'autoRememberCharacters': autoRememberCharacters,
      };

  factory RealtimeColoringConfig.fromJson(Map<String, dynamic> json) {
    return RealtimeColoringConfig(
      enabled: json['enabled'] as bool? ?? true,
      mode: RealtimeColorMode.values.firstWhere(
        (m) => m.name == json['mode'],
        orElse: () => RealtimeColorMode.autoMl,
      ),
      hairEyeBlend: (json['hairEyeBlend'] as num?)?.toDouble() ?? 0.55,
      colorFidelity: (json['colorFidelity'] as num?)?.toDouble() ?? 0.88,
      vibrancy: (json['vibrancy'] as num?)?.toDouble() ?? 0.72,
      coloredOutlineEnabled: json['coloredOutlineEnabled'] as bool? ?? true,
      smoothingStrength: (json['smoothingStrength'] as num?)?.toDouble() ?? 0.35,
      sampleIntervalMs: (json['sampleIntervalMs'] as num?)?.toInt() ?? 450,
      minConfidence: (json['minConfidence'] as num?)?.toDouble() ?? 0.35,
      autoRememberCharacters: json['autoRememberCharacters'] as bool? ?? true,
    );
  }
}

/// Complete real-time coloring output emitted after each analyzed video frame.
class RealtimeColoringResult {
  final int primaryArgb;
  final int outlineArgb;
  final int glowArgb;
  final double outlineWidth;
  final int? secondaryGradientArgb;
  final int hairArgb;
  final int? secondaryHairArgb;
  final int eyeArgb;
  final int? secondaryEyeArgb;
  final int sceneBgArgb;
  final double darkHairRatio;
  final double confidence;
  final double contrastRatio;
  final bool isSceneCut;
  final int candidateCount;
  final String? matchedCharacterId;
  final String? matchedCharacterName;
  final VelaColorNetStrategy predictedStrategy;
  final String modelVersion;
  final CharacterProfile? discoveredProfile;
  final bool isNewDiscovery;

  const RealtimeColoringResult({
    required this.primaryArgb,
    required this.outlineArgb,
    required this.glowArgb,
    required this.outlineWidth,
    this.secondaryGradientArgb,
    required this.hairArgb,
    this.secondaryHairArgb,
    required this.eyeArgb,
    this.secondaryEyeArgb,
    required this.sceneBgArgb,
    required this.darkHairRatio,
    required this.confidence,
    required this.contrastRatio,
    required this.isSceneCut,
    required this.candidateCount,
    this.matchedCharacterId,
    this.matchedCharacterName,
    required this.predictedStrategy,
    required this.modelVersion,
    this.discoveredProfile,
    this.isNewDiscovery = false,
  });
}

class _SessionSpeakerCluster {
  final String id;
  final String name;
  LabColor hairLab;
  LabColor eyeLab;
  int? secondaryEyeArgb;
  int seenCount = 1;

  _SessionSpeakerCluster({
    required this.id,
    required this.name,
    required this.hairLab,
    required this.eyeLab,
    this.secondaryEyeArgb,
  });
}

/// Stateful per-playback controller combining:
///  1. Active-speaker vision extraction (hair/eye/scene bg/mouth motion)
///  2. VelaColorNet real-time ML inference
///  3. Automatic visual character Re-ID across an episode
///  4. Scene-cut-aware CIE-L*a*b* temporal anti-flicker smoothing
class RealtimeCharacterColorEngine {
  VelaColorNet _model;

  RgbaFrame? _prevFrame;
  Float32List? _prevLumaGrid;
  NormalizedRect? _prevSpeakerBox;
  String? _lastClusterId;

  LabColor? _smoothedPrimaryLab;
  LabColor? _smoothedOutlineLab;
  LabColor? _smoothedGlowLab;

  final List<_SessionSpeakerCluster> _clusters = [];

  RealtimeCharacterColorEngine({VelaColorNet? model})
      : _model = model ?? VelaColorNet.trainedDefault();

  void updateModel(VelaColorNet model) {
    _model = model;
  }

  VelaColorNet get model => _model;

  void resetSession() {
    _prevFrame = null;
    _prevLumaGrid = null;
    _prevSpeakerBox = null;
    _lastClusterId = null;
    _smoothedPrimaryLab = null;
    _smoothedOutlineLab = null;
    _smoothedGlowLab = null;
    _clusters.clear();
  }

  /// Analyzes a compact RGBA frame and predicts stabilized real-time subtitle colors.
  RealtimeColoringResult processRgbaFrame({
    required RgbaFrame frame,
    required RealtimeColoringConfig config,
    String? cueSpeakerName,
    String? mediaKey,
  }) {
    final vision = RealtimeSpeakerVisionAnalyzer.analyzeFrame(
      frame: frame,
      previousFrame: _prevFrame,
      previousLumaGrid: _prevLumaGrid,
      previousSpeakerBox: _prevSpeakerBox,
    );

    _prevFrame = frame;
    _prevLumaGrid = vision.frameLumaGrid;
    _prevSpeakerBox = vision.activeFaceBox;

    // Visual Re-ID cluster matching
    String? matchedId;
    String? matchedName;
    CharacterProfile? discoveredProfile;
    bool isNew = false;

    final hLab = LabColor.fromArgb(vision.primaryHairArgb);
    final eLab = LabColor.fromArgb(vision.primaryEyeArgb);

    if (config.autoRememberCharacters &&
        vision.activeSpeakerConfidence >= config.minConfidence) {
      _SessionSpeakerCluster? match;
      double bestDist = double.infinity;

      if (cueSpeakerName != null && cueSpeakerName.trim().isNotEmpty) {
        final norm = cueSpeakerName.trim().toLowerCase();
        for (final cl in _clusters) {
          if (cl.name.toLowerCase() == norm) {
            match = cl;
            break;
          }
        }
      }

      if (match == null) {
        for (final cl in _clusters) {
          final d = 0.60 * hLab.distanceTo(cl.hairLab) + 0.40 * eLab.distanceTo(cl.eyeLab);
          if (d < 20.0 && d < bestDist) {
            bestDist = d;
            match = cl;
          }
        }
      }

      if (match != null) {
        match.seenCount++;
        const alpha = 0.22;
        match.hairLab = LabColor(
          match.hairLab.l + (hLab.l - match.hairLab.l) * alpha,
          match.hairLab.a + (hLab.a - match.hairLab.a) * alpha,
          match.hairLab.b + (hLab.b - match.hairLab.b) * alpha,
        );
        match.eyeLab = LabColor(
          match.eyeLab.l + (eLab.l - match.eyeLab.l) * alpha,
          match.eyeLab.a + (eLab.a - match.eyeLab.a) * alpha,
          match.eyeLab.b + (eLab.b - match.eyeLab.b) * alpha,
        );
        match.secondaryEyeArgb ??= vision.secondaryEyeArgb;
        matchedId = match.id;
        matchedName = match.name;
      } else if (_clusters.length < 24) {
        final nextIdx = _clusters.length + 1;
        final label = (cueSpeakerName != null && cueSpeakerName.trim().isNotEmpty)
            ? cueSpeakerName.trim()
            : 'الشخصية $nextIdx';
        final scope = (mediaKey != null && mediaKey.trim().isNotEmpty)
            ? '${mediaKey.trim().toLowerCase().hashCode.abs().toRadixString(36)}_'
            : '';
        final id = 'auto_spk_$scope$nextIdx';
        match = _SessionSpeakerCluster(
          id: id,
          name: label,
          hairLab: hLab,
          eyeLab: eLab,
          secondaryEyeArgb: vision.secondaryEyeArgb,
        );
        _clusters.add(match);
        matchedId = match.id;
        matchedName = match.name;
        isNew = true;
      }
    }

    // Use stabilized cluster pigments if available for rock-solid episode consistency
    final hairForNet = (config.autoRememberCharacters && _clusters.isNotEmpty && matchedId != null)
        ? _clusters.firstWhere((c) => c.id == matchedId).hairLab.toArgb()
        : vision.primaryHairArgb;
    final eyeForNet = (config.autoRememberCharacters && _clusters.isNotEmpty && matchedId != null)
        ? _clusters.firstWhere((c) => c.id == matchedId).eyeLab.toArgb()
        : vision.primaryEyeArgb;

    // Predict stylized fansub-trained subtitle colors via VelaColorNet
    final strictExact = config.mode == RealtimeColorMode.exactHair ||
        config.mode == RealtimeColorMode.exactEye;
    final prediction = _model.predict(
      VelaColorNetInput(
        hairArgb: hairForNet,
        eyeArgb: eyeForNet,
        secondaryEyeArgb: vision.secondaryEyeArgb,
        sceneBgArgb: vision.sceneBgArgb,
        modeHairWeight: config.effectiveHairWeight,
        vibrancy: config.vibrancy,
        fidelity: config.colorFidelity,
        hairConfidence: vision.hairConfidence,
        eyeConfidence: vision.eyeConfidence,
        darkHairRatio: vision.darkHairRatio,
      ),
      enforceStrictExactSource: strictExact,
    );

    // Scene-cut-aware CIE-L*a*b* temporal smoothing (instant reset on cut or speaker switch!)
    final speakerChanged = matchedId != null && _lastClusterId != null && matchedId != _lastClusterId;
    final resetSmoothing = vision.isSceneCut || speakerChanged || _smoothedPrimaryLab == null;
    _lastClusterId = matchedId;

    final rawP = LabColor.fromArgb(prediction.primaryArgb);
    final rawO = LabColor.fromArgb(prediction.outlineArgb);
    final rawG = LabColor.fromArgb(prediction.glowArgb);

    if (resetSmoothing || config.smoothingStrength <= 0.02) {
      _smoothedPrimaryLab = rawP;
      _smoothedOutlineLab = rawO;
      _smoothedGlowLab = rawG;
    } else {
      final keep = config.smoothingStrength.clamp(0.0, 0.85);
      final take = 1.0 - keep;
      _smoothedPrimaryLab = _lerpLab(_smoothedPrimaryLab!, rawP, take);
      _smoothedOutlineLab = _lerpLab(_smoothedOutlineLab!, rawO, take);
      _smoothedGlowLab = _lerpLab(_smoothedGlowLab!, rawG, take);
    }

    final finalPrimary = _smoothedPrimaryLab!.toArgb();
    final finalOutline = _smoothedOutlineLab!.toArgb();
    final finalGlow = _smoothedGlowLab!.toArgb();

    if (matchedId != null && matchedName != null) {
      final colorStrategy = switch (config.mode) {
        RealtimeColorMode.exactHair => CharacterColorStrategy.hair,
        RealtimeColorMode.exactEye => CharacterColorStrategy.eye,
        RealtimeColorMode.hairEyeBlend => CharacterColorStrategy.eyeHairBlend,
        RealtimeColorMode.fansubDual => CharacterColorStrategy.hair,
        RealtimeColorMode.autoMl =>
          prediction.recommendedStrategy == VelaColorNetStrategy.eyePrimary
              ? CharacterColorStrategy.eye
              : CharacterColorStrategy.eyeHairBlend,
      };
      discoveredProfile = CharacterProfile(
        characterId: matchedId,
        name: matchedName,
        mediaKey: mediaKey,
        hairColorHex: CharacterColorExtractor.toHex(hairForNet),
        secondaryHairColorHex: vision.secondaryHairArgb != null
            ? CharacterColorExtractor.toHex(vision.secondaryHairArgb!)
            : null,
        eyeColorHex: CharacterColorExtractor.toHex(eyeForNet),
        secondaryEyeColorHex: vision.secondaryEyeArgb != null
            ? CharacterColorExtractor.toHex(vision.secondaryEyeArgb!)
            : null,
        colorStrategy: colorStrategy,
        eyeBlendWeight: 1.0 - config.effectiveHairWeight,
        assignedSubtitleColorHex: CharacterColorExtractor.toHex(finalPrimary),
        outlineColorHex: config.coloredOutlineEnabled
            ? CharacterColorExtractor.toHex(finalOutline)
            : null,
        outlineWidth: prediction.outlineWidth,
        confidence: vision.activeSpeakerConfidence,
        updatedAt: DateTime.now(),
      );
    }

    return RealtimeColoringResult(
      primaryArgb: finalPrimary,
      outlineArgb: finalOutline,
      glowArgb: finalGlow,
      outlineWidth: prediction.outlineWidth,
      secondaryGradientArgb: prediction.secondaryGradientArgb,
      hairArgb: hairForNet,
      secondaryHairArgb: vision.secondaryHairArgb,
      eyeArgb: eyeForNet,
      secondaryEyeArgb: vision.secondaryEyeArgb,
      sceneBgArgb: vision.sceneBgArgb,
      darkHairRatio: vision.darkHairRatio,
      confidence: vision.activeSpeakerConfidence,
      contrastRatio: prediction.contrastRatio,
      isSceneCut: vision.isSceneCut,
      candidateCount: vision.candidateCount,
      matchedCharacterId: matchedId,
      matchedCharacterName: matchedName,
      predictedStrategy: prediction.recommendedStrategy,
      modelVersion: prediction.modelVersion,
      discoveredProfile: discoveredProfile,
      isNewDiscovery: isNew,
    );
  }

  /// Convenience helper for direct libmpv BGRA raw screenshots.
  RealtimeColoringResult processRawBgraFrame({
    required Uint8List bgraBytes,
    required int srcWidth,
    required int srcHeight,
    required RealtimeColoringConfig config,
    String? cueSpeakerName,
    String? mediaKey,
  }) {
    final compact = RealtimeSpeakerVisionAnalyzer.subsampleBgra(
      bgraBytes: bgraBytes,
      srcWidth: srcWidth,
      srcHeight: srcHeight,
    );
    return processRgbaFrame(
      frame: compact,
      config: config,
      cueSpeakerName: cueSpeakerName,
      mediaKey: mediaKey,
    );
  }

  static LabColor _lerpLab(LabColor a, LabColor b, double t) {
    return LabColor(
      a.l + (b.l - a.l) * t,
      a.a + (b.a - a.a) * t,
      a.b + (b.b - a.b) * t,
    );
  }
}
