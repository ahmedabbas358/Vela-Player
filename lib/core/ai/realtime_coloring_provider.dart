import 'dart:async';
import 'dart:ui' as ui;

import 'package:ai/ai.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../characters/character_repository.dart';
import '../preferences/app_preferences.dart';

/// Immutable UI snapshot of the real-time ML speaking-character coloring system.
class RealtimeColoringState {
  final RealtimeColoringConfig config;
  final bool hasLivePrediction;
  final bool isAnalyzing;
  final bool modelLoadedFromAsset;
  final String modelVersion;
  final int corpusCount;
  final int trainingSampleCount;
  final double heldOutDeltaE;
  final double heldOutWcagAaPct;

  final int livePrimaryArgb;
  final int liveOutlineArgb;
  final int liveGlowArgb;
  final double liveOutlineWidth;
  final int? liveSecondaryGradientArgb;
  final int liveHairArgb;
  final int? liveSecondaryHairArgb;
  final int liveEyeArgb;
  final int? liveSecondaryEyeArgb;
  final int liveSceneBgArgb;
  final double darkHairRatio;
  final double confidence;
  final double contrastRatio;
  final bool isSceneCut;
  final int candidateCount;
  final String? matchedCharacterId;
  final String? matchedCharacterName;
  final VelaColorNetStrategy predictedStrategy;
  final int framesAnalyzed;
  final double lastLatencyMs;
  final List<CharacterProfile> sessionDiscovered;

  const RealtimeColoringState({
    this.config = const RealtimeColoringConfig(),
    this.hasLivePrediction = false,
    this.isAnalyzing = false,
    this.modelLoadedFromAsset = false,
    this.modelVersion = '1.0.0',
    this.corpusCount = 0,
    this.trainingSampleCount = 0,
    this.heldOutDeltaE = 0.0,
    this.heldOutWcagAaPct = 0.0,
    this.livePrimaryArgb = 0xFFFFFFFF,
    this.liveOutlineArgb = 0xFF000000,
    this.liveGlowArgb = 0xFF000000,
    this.liveOutlineWidth = 2.8,
    this.liveSecondaryGradientArgb,
    this.liveHairArgb = 0xFFE2E8F0,
    this.liveSecondaryHairArgb,
    this.liveEyeArgb = 0xFF38BDF8,
    this.liveSecondaryEyeArgb,
    this.liveSceneBgArgb = 0xFF0A0D16,
    this.darkHairRatio = 0.0,
    this.confidence = 0.0,
    this.contrastRatio = 21.0,
    this.isSceneCut = false,
    this.candidateCount = 0,
    this.matchedCharacterId,
    this.matchedCharacterName,
    this.predictedStrategy = VelaColorNetStrategy.hairFillEyeOutline,
    this.framesAnalyzed = 0,
    this.lastLatencyMs = 0.0,
    this.sessionDiscovered = const [],
  });

  bool get hasHeterochromia =>
      liveSecondaryEyeArgb != null && liveSecondaryEyeArgb != liveEyeArgb;

  RealtimeColoringState copyWith({
    RealtimeColoringConfig? config,
    bool? hasLivePrediction,
    bool? isAnalyzing,
    bool? modelLoadedFromAsset,
    String? modelVersion,
    int? corpusCount,
    int? trainingSampleCount,
    double? heldOutDeltaE,
    double? heldOutWcagAaPct,
    int? livePrimaryArgb,
    int? liveOutlineArgb,
    int? liveGlowArgb,
    double? liveOutlineWidth,
    int? liveSecondaryGradientArgb,
    bool clearSecondaryGradient = false,
    int? liveHairArgb,
    int? liveSecondaryHairArgb,
    bool clearSecondaryHair = false,
    int? liveEyeArgb,
    int? liveSecondaryEyeArgb,
    bool clearSecondaryEye = false,
    int? liveSceneBgArgb,
    double? darkHairRatio,
    double? confidence,
    double? contrastRatio,
    bool? isSceneCut,
    int? candidateCount,
    String? matchedCharacterId,
    String? matchedCharacterName,
    VelaColorNetStrategy? predictedStrategy,
    int? framesAnalyzed,
    double? lastLatencyMs,
    List<CharacterProfile>? sessionDiscovered,
  }) {
    return RealtimeColoringState(
      config: config ?? this.config,
      hasLivePrediction: hasLivePrediction ?? this.hasLivePrediction,
      isAnalyzing: isAnalyzing ?? this.isAnalyzing,
      modelLoadedFromAsset: modelLoadedFromAsset ?? this.modelLoadedFromAsset,
      modelVersion: modelVersion ?? this.modelVersion,
      corpusCount: corpusCount ?? this.corpusCount,
      trainingSampleCount: trainingSampleCount ?? this.trainingSampleCount,
      heldOutDeltaE: heldOutDeltaE ?? this.heldOutDeltaE,
      heldOutWcagAaPct: heldOutWcagAaPct ?? this.heldOutWcagAaPct,
      livePrimaryArgb: livePrimaryArgb ?? this.livePrimaryArgb,
      liveOutlineArgb: liveOutlineArgb ?? this.liveOutlineArgb,
      liveGlowArgb: liveGlowArgb ?? this.liveGlowArgb,
      liveOutlineWidth: liveOutlineWidth ?? this.liveOutlineWidth,
      liveSecondaryGradientArgb: clearSecondaryGradient
          ? null
          : (liveSecondaryGradientArgb ?? this.liveSecondaryGradientArgb),
      liveHairArgb: liveHairArgb ?? this.liveHairArgb,
      liveSecondaryHairArgb: clearSecondaryHair
          ? null
          : (liveSecondaryHairArgb ?? this.liveSecondaryHairArgb),
      liveEyeArgb: liveEyeArgb ?? this.liveEyeArgb,
      liveSecondaryEyeArgb: clearSecondaryEye
          ? null
          : (liveSecondaryEyeArgb ?? this.liveSecondaryEyeArgb),
      liveSceneBgArgb: liveSceneBgArgb ?? this.liveSceneBgArgb,
      darkHairRatio: darkHairRatio ?? this.darkHairRatio,
      confidence: confidence ?? this.confidence,
      contrastRatio: contrastRatio ?? this.contrastRatio,
      isSceneCut: isSceneCut ?? this.isSceneCut,
      candidateCount: candidateCount ?? this.candidateCount,
      matchedCharacterId: matchedCharacterId ?? this.matchedCharacterId,
      matchedCharacterName: matchedCharacterName ?? this.matchedCharacterName,
      predictedStrategy: predictedStrategy ?? this.predictedStrategy,
      framesAnalyzed: framesAnalyzed ?? this.framesAnalyzed,
      lastLatencyMs: lastLatencyMs ?? this.lastLatencyMs,
      sessionDiscovered: sessionDiscovered ?? this.sessionDiscovered,
    );
  }
}

class _BgraJob {
  final Uint8List bgraBytes;
  final int width;
  final int height;

  const _BgraJob(this.bgraBytes, this.width, this.height);
}

RgbaFrame _subsampleBgraIsolate(_BgraJob job) {
  return RealtimeSpeakerVisionAnalyzer.subsampleBgra(
    bgraBytes: job.bgraBytes,
    srcWidth: job.width,
    srcHeight: job.height,
    targetWidth: 160,
    targetHeight: 90,
  );
}

/// Riverpod controller orchestrating zero-wait real-time speaking-character coloring
/// using the trained VelaColorNet neural model & fast isolate-friendly pixel subsampling.
class RealtimeColoringNotifier extends StateNotifier<RealtimeColoringState> {
  final AppPreferences? _prefs;
  final CharacterRepositoryNotifier? _charRepo;
  final RealtimeCharacterColorEngine _engine = RealtimeCharacterColorEngine();
  bool _inFlight = false;

  RealtimeColoringNotifier(this._prefs, this._charRepo)
      : super(
          RealtimeColoringState(
            config: _prefs?.loadRealtimeColoringConfig() ??
                const RealtimeColoringConfig(),
            modelVersion: VelaColorNet.trainedDefault().version,
            corpusCount: VelaColorNet.trainedDefault().coloredCorpusCount,
            trainingSampleCount:
                VelaColorNet.trainedDefault().trainingSampleCount,
            heldOutDeltaE: VelaColorNet.trainedDefault().heldOutPrimaryDeltaE,
            heldOutWcagAaPct: VelaColorNet.trainedDefault().heldOutWcagAaPct,
          ),
        ) {
    _loadModelAsset();
  }

  Future<void> _loadModelAsset() async {
    try {
      final raw =
          await rootBundle.loadString('assets/ml/vela_character_color_model.json');
      final model = VelaColorNet.fromJsonString(raw);
      _engine.updateModel(model);
      if (mounted) {
        state = state.copyWith(
          modelLoadedFromAsset: true,
          modelVersion: model.version,
          corpusCount: model.coloredCorpusCount,
          trainingSampleCount: model.trainingSampleCount,
          heldOutDeltaE: model.heldOutPrimaryDeltaE,
          heldOutWcagAaPct: model.heldOutWcagAaPct,
        );
      }
    } catch (_) {
      // Embedded VelaColorNet.trainedDefault() is already active and identical.
    }
  }

  void updateConfig(RealtimeColoringConfig next) {
    state = state.copyWith(config: next);
    _prefs?.saveRealtimeColoringConfig(next);
  }

  void toggleEnabled() {
    updateConfig(state.config.copyWith(enabled: !state.config.enabled));
  }

  void setMode(RealtimeColorMode mode) {
    updateConfig(state.config.copyWith(mode: mode));
  }

  void cycleQuickMode() {
    final next = switch (state.config.enabled ? state.config.mode : null) {
      null => RealtimeColorMode.autoMl,
      RealtimeColorMode.autoMl => RealtimeColorMode.exactHair,
      RealtimeColorMode.exactHair => RealtimeColorMode.exactEye,
      RealtimeColorMode.exactEye => RealtimeColorMode.fansubDual,
      RealtimeColorMode.fansubDual ||
      RealtimeColorMode.hairEyeBlend =>
        null,
    };
    if (next == null) {
      updateConfig(state.config.copyWith(enabled: false));
    } else {
      updateConfig(state.config.copyWith(enabled: true, mode: next));
    }
  }

  void resetSession() {
    _engine.resetSession();
    state = state.copyWith(
      hasLivePrediction: false,
      framesAnalyzed: 0,
      lastLatencyMs: 0.0,
      sessionDiscovered: const [],
      clearSecondaryEye: true,
      clearSecondaryHair: true,
      clearSecondaryGradient: true,
    );
  }

  /// Processes a raw libmpv BGRA frame (zero JPEG encoding!) off the main thread.
  Future<RealtimeColoringResult?> processRawBgraFrame({
    required Uint8List bgraBytes,
    required int width,
    required int height,
    String? cueSpeakerName,
    String? mediaKey,
  }) async {
    if (!state.config.enabled || _inFlight) return null;
    if (width <= 0 || height <= 0 || bgraBytes.length < width * height * 4) {
      return null;
    }

    _inFlight = true;
    final sw = Stopwatch()..start();
    try {
      final compact = bgraBytes.length > 220 * 120 * 4
          ? await compute(_subsampleBgraIsolate, _BgraJob(bgraBytes, width, height))
          : RealtimeSpeakerVisionAnalyzer.subsampleBgra(
              bgraBytes: bgraBytes,
              srcWidth: width,
              srcHeight: height,
            );
      if (!compact.isValid || !mounted) return null;
      return _applyRgbaFrame(
        compact,
        sw,
        cueSpeakerName: cueSpeakerName,
        mediaKey: mediaKey,
      );
    } catch (_) {
      return null;
    } finally {
      _inFlight = false;
    }
  }

  /// Fallback path for encoded PNG/JPEG frames (e.g., from image preview tests).
  Future<RealtimeColoringResult?> processEncodedImageBytes(
    Uint8List imageBytes, {
    String? cueSpeakerName,
    String? mediaKey,
  }) async {
    if (!state.config.enabled || _inFlight) return null;
    _inFlight = true;
    final sw = Stopwatch()..start();
    try {
      final codec = await ui.instantiateImageCodec(
        imageBytes,
        targetWidth: 160,
      );
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = image.width;
      final h = image.height;
      image.dispose();
      codec.dispose();
      if (byteData == null || !mounted) return null;
      final rgba = RgbaFrame(
        rgbaBytes: byteData.buffer.asUint8List(),
        width: w,
        height: h,
      );
      return _applyRgbaFrame(
        rgba,
        sw,
        cueSpeakerName: cueSpeakerName,
        mediaKey: mediaKey,
      );
    } catch (_) {
      return null;
    } finally {
      _inFlight = false;
    }
  }

  RealtimeColoringResult _applyRgbaFrame(
    RgbaFrame compact,
    Stopwatch sw, {
    String? cueSpeakerName,
    String? mediaKey,
  }) {
    final res = _engine.processRgbaFrame(
      frame: compact,
      config: state.config,
      cueSpeakerName: cueSpeakerName,
      mediaKey: mediaKey,
    );
    sw.stop();

    final nextDiscovered = List<CharacterProfile>.from(state.sessionDiscovered);
    final profile = res.discoveredProfile;
    if (profile != null) {
      final idx =
          nextDiscovered.indexWhere((c) => c.characterId == profile.characterId);
      if (idx == -1) {
        nextDiscovered.insert(0, profile);
      } else if (!nextDiscovered[idx].isLocked) {
        nextDiscovered[idx] = profile;
      }

      // Auto-sync into CharacterRepository if user hasn't locked a manual profile
      if (state.config.autoRememberCharacters && _charRepo != null) {
        final existing = _charRepo.state
            .where((c) => c.characterId == profile.characterId)
            .firstOrNull;
        if (existing == null || !existing.isLocked) {
          _charRepo.upsert(profile);
        }
      }
    }

    state = state.copyWith(
      hasLivePrediction: true,
      livePrimaryArgb: res.primaryArgb,
      liveOutlineArgb: res.outlineArgb,
      liveGlowArgb: res.glowArgb,
      liveOutlineWidth: res.outlineWidth,
      liveSecondaryGradientArgb: res.secondaryGradientArgb,
      clearSecondaryGradient: res.secondaryGradientArgb == null,
      liveHairArgb: res.hairArgb,
      liveSecondaryHairArgb: res.secondaryHairArgb,
      clearSecondaryHair: res.secondaryHairArgb == null,
      liveEyeArgb: res.eyeArgb,
      liveSecondaryEyeArgb: res.secondaryEyeArgb,
      clearSecondaryEye: res.secondaryEyeArgb == null,
      liveSceneBgArgb: res.sceneBgArgb,
      darkHairRatio: res.darkHairRatio,
      confidence: res.confidence,
      contrastRatio: res.contrastRatio,
      isSceneCut: res.isSceneCut,
      candidateCount: res.candidateCount,
      matchedCharacterId: res.matchedCharacterId,
      matchedCharacterName: res.matchedCharacterName,
      predictedStrategy: res.predictedStrategy,
      framesAnalyzed: state.framesAnalyzed + 1,
      lastLatencyMs: sw.elapsedMicroseconds / 1000.0,
      sessionDiscovered: nextDiscovered,
    );

    return res;
  }

  /// Convenience test helper to predict directly from explicit hair/eye pigments
  /// (used by unit tests & live preview controls).
  VelaColorNetPrediction previewForPigments({
    required int hairArgb,
    required int eyeArgb,
    int? secondaryEyeArgb,
    int sceneBgArgb = 0xFF0A0D16,
  }) {
    final strict = state.config.mode == RealtimeColorMode.exactHair ||
        state.config.mode == RealtimeColorMode.exactEye;
    return _engine.model.predict(
      VelaColorNetInput(
        hairArgb: hairArgb,
        eyeArgb: eyeArgb,
        secondaryEyeArgb: secondaryEyeArgb,
        sceneBgArgb: sceneBgArgb,
        modeHairWeight: state.config.effectiveHairWeight,
        vibrancy: state.config.vibrancy,
        fidelity: state.config.colorFidelity,
      ),
      enforceStrictExactSource: strict,
    );
  }
}

final realtimeColoringProvider =
    StateNotifierProvider<RealtimeColoringNotifier, RealtimeColoringState>(
  (ref) {
    AppPreferences? prefs;
    CharacterRepositoryNotifier? charRepo;
    try {
      prefs = ref.watch(appPreferencesProvider);
    } catch (_) {}
    try {
      charRepo = ref.read(characterRepositoryProvider.notifier);
    } catch (_) {}
    return RealtimeColoringNotifier(prefs, charRepo);
  },
);
