import 'package:ai/ai.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:subtitle_core/subtitle_core.dart';

import '../preferences/app_preferences.dart';
import 'subtitle_file_io.dart';
import 'subtitle_online_repository.dart';

/// Complete unified subtitle workspace state backed by `UnifiedSubtitleDocument`.
class SubtitleWorkspaceState {
  final UnifiedSubtitleDocument? document;
  final List<UnifiedSubtitleCue> secondaryCues;
  final String? secondaryFileName;
  final UnifiedSubtitleCue? activeCue;
  final UnifiedSubtitleCue? activeSecondaryCue;
  final SubtitleStyleConfig style;
  final List<SubtitleStyleConfig> customPresets;
  final Duration offset;
  final bool isVisible;
  final String? fileName;
  final String? filePath;
  final String? encodingName;
  final SubtitleHealthReport healthReport;
  final bool isTranslating;
  final TranslationProgress? translationProgress;
  final TranslationQualityReport? lastTranslationReport;
  final String? lastTranslationEngines;
  final String? lastError;
  final bool usingEmbeddedLiveTrack;
  final String? embeddedTrackLabel;

  const SubtitleWorkspaceState({
    this.document,
    this.secondaryCues = const [],
    this.secondaryFileName,
    this.activeCue,
    this.activeSecondaryCue,
    this.style = SubtitleStyleConfig.classicCinema,
    this.customPresets = const [],
    this.offset = Duration.zero,
    this.isVisible = true,
    this.fileName,
    this.filePath,
    this.encodingName,
    this.healthReport = const SubtitleHealthReport(
      overallScore: 100,
      totalCues: 0,
      overlappingCuesCount: 0,
      negativeDurationCount: 0,
      shortFlashCount: 0,
      excessiveSpeedCount: 0,
      brokenEncodingCount: 0,
      issuesSummary: [],
    ),
    this.isTranslating = false,
    this.translationProgress,
    this.lastTranslationReport,
    this.lastTranslationEngines,
    this.lastError,
    this.usingEmbeddedLiveTrack = false,
    this.embeddedTrackLabel,
  });

  List<UnifiedSubtitleCue> get cues => document?.cues ?? const [];

  bool get hasCues => cues.isNotEmpty;

  bool get hasDualSubtitles =>
      secondaryCues.isNotEmpty ||
      activeSecondaryCue != null ||
      cues.any((c) => c.originalText != null && c.originalText!.isNotEmpty);

  bool get canUndo =>
      document != null && document!.currentVersion > 1;

  bool get canRedo =>
      document != null &&
      document!.currentVersion < document!.versionHistory.length;

  /// All distinct speaker names detected in the loaded subtitle track.
  List<String> get detectedSpeakers {
    final set = <String>{};
    for (final c in cues) {
      final sp = c.speakerName?.trim();
      if (sp != null && sp.isNotEmpty) set.add(sp);
    }
    return set.toList();
  }

  SubtitleWorkspaceState copyWith({
    UnifiedSubtitleDocument? document,
    bool clearDocument = false,
    List<UnifiedSubtitleCue>? secondaryCues,
    String? secondaryFileName,
    bool clearSecondary = false,
    UnifiedSubtitleCue? activeCue,
    bool clearActiveCue = false,
    UnifiedSubtitleCue? activeSecondaryCue,
    bool clearActiveSecondaryCue = false,
    SubtitleStyleConfig? style,
    List<SubtitleStyleConfig>? customPresets,
    Duration? offset,
    bool? isVisible,
    String? fileName,
    bool clearFileName = false,
    String? filePath,
    bool clearFilePath = false,
    String? encodingName,
    SubtitleHealthReport? healthReport,
    bool? isTranslating,
    TranslationProgress? translationProgress,
    bool clearTranslationProgress = false,
    TranslationQualityReport? lastTranslationReport,
    String? lastTranslationEngines,
    String? lastError,
    bool clearError = false,
    bool? usingEmbeddedLiveTrack,
    String? embeddedTrackLabel,
    bool clearEmbeddedLabel = false,
  }) {
    return SubtitleWorkspaceState(
      document: clearDocument ? null : (document ?? this.document),
      secondaryCues:
          clearSecondary ? const [] : (secondaryCues ?? this.secondaryCues),
      secondaryFileName: clearSecondary
          ? null
          : (secondaryFileName ?? this.secondaryFileName),
      activeCue: clearActiveCue ? null : (activeCue ?? this.activeCue),
      activeSecondaryCue: clearActiveSecondaryCue
          ? null
          : (activeSecondaryCue ?? this.activeSecondaryCue),
      style: style ?? this.style,
      customPresets: customPresets ?? this.customPresets,
      offset: offset ?? this.offset,
      isVisible: isVisible ?? this.isVisible,
      fileName: clearFileName ? null : (fileName ?? this.fileName),
      filePath: clearFilePath ? null : (filePath ?? this.filePath),
      encodingName: encodingName ?? this.encodingName,
      healthReport: healthReport ?? this.healthReport,
      isTranslating: isTranslating ?? this.isTranslating,
      translationProgress: clearTranslationProgress
          ? null
          : (translationProgress ?? this.translationProgress),
      lastTranslationReport:
          lastTranslationReport ?? this.lastTranslationReport,
      lastTranslationEngines:
          lastTranslationEngines ?? this.lastTranslationEngines,
      lastError: clearError ? null : (lastError ?? this.lastError),
      usingEmbeddedLiveTrack:
          usingEmbeddedLiveTrack ?? this.usingEmbeddedLiveTrack,
      embeddedTrackLabel: clearEmbeddedLabel
          ? null
          : (embeddedTrackLabel ?? this.embeddedTrackLabel),
    );
  }
}

/// Canonical Riverpod controller for subtitle parsing, styling, coloring, smart adaptation,
/// repair, sync, editing, undo/redo, online search loading, and multi-engine translation.
class SubtitleWorkspaceNotifier extends StateNotifier<SubtitleWorkspaceState> {
  final AppPreferences? _prefs;
  final SubtitleTranslatorService _translator;
  bool _cancelTranslationFlag = false;
  int _lastPositionMs = 0;

  SubtitleWorkspaceNotifier({
    AppPreferences? prefs,
    SubtitleTranslatorService? translator,
  })  : _prefs = prefs,
        _translator = translator ?? SubtitleTranslatorService(),
        super(
          SubtitleWorkspaceState(
            style: prefs?.loadSubtitleStyle() ??
                SubtitleStyleConfig.classicCinema,
            customPresets: prefs?.loadCustomPresets() ?? const [],
          ),
        );

  /// Load raw subtitle string (SRT, VTT, ASS/SSA, MicroDVD SUB).
  void loadContent(
    String content, {
    String? fileName,
    String? filePath,
    String? encodingName,
    bool autoAssignSpeakerColors = true,
  }) {
    final ext = _extensionOf(fileName ?? filePath);
    final parsed = SubtitleParserFactory.parse(
      content: content,
      fileExtension: ext,
    );

    final format = _sourceFormatFromExt(ext);
    final doc = UnifiedSubtitleDocument(
      documentId: 'doc_${DateTime.now().millisecondsSinceEpoch}',
      title: fileName ?? 'subtitle',
      format: format,
      sourceFingerprint: '${fileName ?? 'mem'}_${content.length}',
      cues: parsed,
    );

    final savedOffsetMs = (filePath != null && _prefs != null)
        ? _prefs.getCachedSubOffset(filePath)
        : 0;

    var updatedStyle = state.style;
    if (autoAssignSpeakerColors && updatedStyle.enableSpeakerAutoColor) {
      updatedStyle = _assignColorsToSpeakers(parsed, updatedStyle);
    }

    final report = SubtitleHealthEvaluator.evaluate(parsed);
    state = state.copyWith(
      document: doc,
      fileName: fileName,
      filePath: filePath,
      encodingName: encodingName ?? 'UTF-8',
      offset: Duration(milliseconds: savedOffsetMs),
      healthReport: report,
      style: updatedStyle,
      clearActiveCue: true,
      clearError: true,
      usingEmbeddedLiveTrack: false,
      clearEmbeddedLabel: true,
    );

    updatePosition(Duration(milliseconds: _lastPositionMs));
  }

  /// Switches workspace into live embedded MKV/MP4 subtitle mode so internal
  /// text subtitles route straight into SubtitleOverlay & VelaColorNet.
  void activateEmbeddedSubtitleMode({String? trackLabel}) {
    state = state.copyWith(
      clearDocument: true,
      clearFileName: true,
      clearFilePath: true,
      clearActiveCue: true,
      clearActiveSecondaryCue: true,
      encodingName: 'Embedded',
      usingEmbeddedLiveTrack: true,
      embeddedTrackLabel: trackLabel ?? 'ترجمة مدمجة',
    );
  }

  /// Clears active document/embedded cues (used when disabling subs or switching to bitmap tracks).
  void clearActiveTrack() {
    state = state.copyWith(
      clearDocument: true,
      clearFileName: true,
      clearFilePath: true,
      clearActiveCue: true,
      clearActiveSecondaryCue: true,
      usingEmbeddedLiveTrack: false,
      clearEmbeddedLabel: true,
    );
  }

  /// Updates the live embedded subtitle text emitted by libmpv `stream.subtitle`.
  /// Returns true if the active dialogue line changed (used to trigger immediate AI frame capture!).
  bool updateEmbeddedLiveSubtitle(
    String primary,
    String secondary, {
    String? trackLabel,
  }) {
    // External loaded subtitle files take precedence unless user explicitly picked an internal track.
    if (state.hasCues && !state.usingEmbeddedLiveTrack) return false;

    final rawP = primary.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    final rawS = secondary.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();

    if (rawP.isEmpty && rawS.isEmpty) {
      if (state.activeCue != null || state.activeSecondaryCue != null) {
        state = state.copyWith(
          clearActiveCue: true,
          clearActiveSecondaryCue: true,
          usingEmbeddedLiveTrack: true,
          embeddedTrackLabel: trackLabel ?? state.embeddedTrackLabel,
        );
      }
      return false;
    }

    // Strip ASS override blocks {\...} for display text while keeping rawFormatting intact.
    final strippedP = rawP
        .replaceAll(RegExp(r'\{[^}]*\}'), '')
        .replaceAll(r'\N', '\n')
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\h', ' ')
        .trim();
    final strippedS = rawS
        .replaceAll(RegExp(r'\{[^}]*\}'), '')
        .replaceAll(r'\N', '\n')
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\h', ' ')
        .trim();

    if (strippedP.isEmpty && strippedS.isEmpty) return false;

    String? speaker;
    String displayText = strippedP;
    final spMatch = RegExp(r'^([^:\n]{1,24}):\s+(.+)$', dotAll: true).firstMatch(strippedP);
    if (spMatch != null && !spMatch.group(1)!.contains('  ')) {
      speaker = spMatch.group(1)!.trim();
      displayText = spMatch.group(2)!.trim();
    }

    final nextId = 'emb_${displayText.hashCode}';
    if (state.usingEmbeddedLiveTrack &&
        state.activeCue?.id == nextId &&
        (state.activeSecondaryCue?.text ?? '') == strippedS) {
      return false;
    }

    final cue = UnifiedSubtitleCue(
      id: nextId,
      index: 0,
      startMs: _lastPositionMs,
      endMs: _lastPositionMs + 5000,
      text: displayText,
      speakerName: speaker,
      rawFormatting: rawP != displayText ? rawP : null,
      isSfxOrMusic: displayText.startsWith('[') && displayText.endsWith(']'),
    );
    final secCue = strippedS.isNotEmpty
        ? UnifiedSubtitleCue(
            id: 'emb_sec_${strippedS.hashCode}',
            index: 0,
            startMs: _lastPositionMs,
            endMs: _lastPositionMs + 5000,
            text: strippedS,
          )
        : null;

    state = state.copyWith(
      activeCue: cue,
      activeSecondaryCue: secCue,
      clearActiveSecondaryCue: secCue == null,
      usingEmbeddedLiveTrack: true,
      embeddedTrackLabel: trackLabel ?? state.embeddedTrackLabel ?? 'ترجمة مدمجة',
      encodingName: 'Embedded',
    );
    return true;
  }

  /// Load secondary subtitle track for simultaneous dual-subtitle display.
  void loadSecondaryContent(String content, {String? fileName}) {
    final ext = _extensionOf(fileName);
    final parsed = SubtitleParserFactory.parse(
      content: content,
      fileExtension: ext,
    );
    state = state.copyWith(
      secondaryCues: parsed,
      secondaryFileName: fileName ?? 'secondary',
      style: state.style.copyWith(showDualSubtitles: true),
      clearActiveSecondaryCue: true,
    );
    _persistStyle();
    updatePosition(Duration(milliseconds: _lastPositionMs));
  }

  void clearSecondarySubtitles() {
    state = state.copyWith(clearSecondary: true, clearActiveSecondaryCue: true);
  }

  /// Loads a subtitle file from disk with smart UTF-8/UTF-16/Windows-1256/ISO-8859-6 decoding & ZIP unpacking.
  Future<bool> loadFromFilePath(String path) async {
    try {
      final loaded = await SubtitleFileIo.readSubtitleFile(path);
      if (loaded == null) {
        state = state.copyWith(lastError: 'تعذّر قراءة ملف الترجمة');
        return false;
      }
      loadContent(
        loaded.content,
        fileName: loaded.fileName,
        filePath: loaded.filePath,
        encodingName: loaded.encodingName,
      );
      return true;
    } catch (e) {
      state = state.copyWith(lastError: 'خطأ في قراءة الملف: $e');
      return false;
    }
  }

  /// Fast binary search active cue lookup for both primary & secondary tracks.
  void updatePosition(Duration position) {
    _lastPositionMs = position.inMilliseconds;
    // Do NOT clear live embedded MKV/MP4 subtitles on position ticks!
    if (state.usingEmbeddedLiveTrack && !state.hasCues) {
      return;
    }
    if (!state.isVisible || state.cues.isEmpty) {
      if (state.activeCue != null || state.activeSecondaryCue != null) {
        state = state.copyWith(
          clearActiveCue: true,
          clearActiveSecondaryCue: true,
        );
      }
      return;
    }

    final adjustedMs = position.inMilliseconds - state.offset.inMilliseconds;
    final cue = _findCueAt(state.cues, adjustedMs);
    final secondaryCue = state.secondaryCues.isNotEmpty
        ? _findCueAt(state.secondaryCues, adjustedMs)
        : null;

    if (cue != state.activeCue || secondaryCue != state.activeSecondaryCue) {
      state = state.copyWith(
        activeCue: cue,
        clearActiveCue: cue == null,
        activeSecondaryCue: secondaryCue,
        clearActiveSecondaryCue: secondaryCue == null,
      );
    }
  }

  UnifiedSubtitleCue? _findCueAt(List<UnifiedSubtitleCue> cues, int ms) {
    if (cues.isEmpty) return null;
    int low = 0;
    int high = cues.length - 1;

    while (low <= high) {
      final mid = (low + high) ~/ 2;
      final c = cues[mid];
      if (c.isActiveAt(ms)) return c;
      if (ms < c.startMs) {
        high = mid - 1;
      } else {
        low = mid + 1;
      }
    }

    // Fallback for overlapping cues
    for (final c in cues) {
      if (c.isActiveAt(ms)) return c;
    }
    return null;
  }

  // ─── Styling, Coloring, Fonts & Smart Adaptation ───

  void updateStyle(SubtitleStyleConfig newStyle) {
    state = state.copyWith(style: newStyle);
    _persistStyle();
  }

  void applyPreset(SubtitleStyleConfig preset) {
    // Preserve user's speaker colors and dual toggle; for built-in presets also keep badge prefs.
    final merged = preset.isCustomPreset
        ? preset.copyWith(
            speakerColors: state.style.speakerColors,
            showDualSubtitles: state.style.showDualSubtitles,
          )
        : preset.copyWith(
            speakerColors: state.style.speakerColors,
            showDualSubtitles: state.style.showDualSubtitles,
            showSpeakerBadge: state.style.showSpeakerBadge,
            speakerBadgeIconStyle: state.style.speakerBadgeIconStyle,
            speakerBadgePlacement: state.style.speakerBadgePlacement,
            speakerBadgeScale: state.style.speakerBadgeScale,
            speakerBadgeOpacity: state.style.speakerBadgeOpacity,
          );
    updateStyle(merged);
  }

  void saveCurrentAsCustomPreset(String presetName) {
    final trimmed = presetName.trim();
    if (trimmed.isEmpty) return;
    final preset = state.style.copyWith(
      id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
      name: trimmed,
      isCustomPreset: true,
    );
    final next = [preset, ...state.customPresets];
    state = state.copyWith(customPresets: next, style: preset);
    _prefs?.saveCustomPresets(next);
    _persistStyle();
  }

  void deleteCustomPreset(String id) {
    final next = state.customPresets.where((p) => p.id != id).toList();
    state = state.copyWith(customPresets: next);
    _prefs?.saveCustomPresets(next);
  }

  void setSpeakerColor(String speakerName, int argb) {
    final nextMap = Map<String, int>.from(state.style.speakerColors);
    nextMap[speakerName] = argb;
    updateStyle(state.style.copyWith(speakerColors: nextMap));
  }

  void autoColorAllSpeakers() {
    final updated = _assignColorsToSpeakers(state.cues, state.style, forceReset: true);
    updateStyle(updated);
  }

  SubtitleStyleConfig _assignColorsToSpeakers(
    List<UnifiedSubtitleCue> cues,
    SubtitleStyleConfig style, {
    bool forceReset = false,
  }) {
    final map = forceReset
        ? <String, int>{}
        : Map<String, int>.from(style.speakerColors);
    const palette = SubtitleStyleConfig.harmoniousSpeakerPalette;
    int idx = map.length;
    for (final cue in cues) {
      final sp = cue.speakerName?.trim();
      if (sp != null && sp.isNotEmpty && !map.containsKey(sp)) {
        map[sp] = palette[idx % palette.length];
        idx++;
      }
    }
    return style.copyWith(speakerColors: map);
  }

  void resetDragPosition() {
    updateStyle(state.style.copyWith(clearCustomDrag: true));
  }

  void toggleVisibility() {
    state = state.copyWith(isVisible: !state.isVisible);
  }

  void _persistStyle() {
    _prefs?.saveSubtitleStyle(state.style);
  }

  // ─── Sync & Drift ───

  void adjustOffset(Duration delta) {
    final next = state.offset + delta;
    state = state.copyWith(offset: next);
    if (state.filePath != null) {
      _prefs?.setCachedSubOffset(state.filePath!, next.inMilliseconds);
    }
    updatePosition(Duration(milliseconds: _lastPositionMs));
  }

  void setOffsetMs(int offsetMs) {
    final next = Duration(milliseconds: offsetMs);
    state = state.copyWith(offset: next);
    if (state.filePath != null) {
      _prefs?.setCachedSubOffset(state.filePath!, offsetMs);
    }
    updatePosition(Duration(milliseconds: _lastPositionMs));
  }

  void resetOffset() => setOffsetMs(0);

  void commitGlobalOffsetToCues() {
    if (!state.hasCues || state.offset == Duration.zero) return;
    final shifted = SubtitleDriftCorrector.applyGlobalOffset(
      state.cues,
      state.offset.inMilliseconds,
    );
    _commitNewVersion(
      label: 'تثبيت الإزاحة',
      description: 'تم دمج إزاحة ${state.offset.inMilliseconds}ms في التوقيتات.',
      cues: shifted,
    );
    setOffsetMs(0);
  }

  void applyFpsDriftConversion({
    required VideoFpsStandard sourceFps,
    required VideoFpsStandard targetFps,
  }) {
    if (!state.hasCues || sourceFps == targetFps) return;
    final converted = SubtitleSyncStudio.convertFramerateDrift(
      state.cues,
      sourceFps: sourceFps,
      targetFps: targetFps,
    );
    _commitNewVersion(
      label: 'تحويل FPS',
      description: 'تحويل من ${sourceFps.rate} إلى ${targetFps.rate} إطار/ثانية.',
      cues: converted,
    );
  }

  void applyTwoPointAnchorSync({
    required int subA1Ms,
    required int vidA1Ms,
    required int subA2Ms,
    required int vidA2Ms,
  }) {
    if (!state.hasCues) return;
    final aligned = SubtitleDriftCorrector.applyAnchorSync(
      cues: state.cues,
      subA1Ms: subA1Ms,
      vidA1Ms: vidA1Ms,
      subA2Ms: subA2Ms,
      vidA2Ms: vidA2Ms,
    );
    _commitNewVersion(
      label: 'مزامنة نقطتين',
      description: 'مواءمة خطية بين نقطتي ارتكاز زمنيتين.',
      cues: aligned,
    );
    setOffsetMs(0);
  }

  // ─── Health Repair & Cleanup ───

  void runAutoRepair() {
    if (!state.hasCues) return;
    final repaired = SubtitleHealthEvaluator.autoRepair(state.cues);
    _commitNewVersion(
      label: 'إصلاح صحة الترجمة',
      description: 'تصحيح التداخلات، الأوقات السالبة، والومضات القصيرة تلقائياً.',
      cues: repaired,
    );
  }

  SubtitleCleanupResult? runCleanup({
    bool removeMusicSymbols = true,
    bool removeSoundEffects = true,
    bool removeEmptyCues = true,
  }) {
    if (!state.hasCues) return null;
    final result = SubtitleCleanupEngine.cleanCues(
      state.cues,
      removeMusicSymbols: removeMusicSymbols,
      removeSoundEffects: removeSoundEffects,
      removeEmptyCuesAfterClean: removeEmptyCues,
    );
    _commitNewVersion(
      label: 'تنظيف المؤثرات SDH',
      description:
          'إزالة ${result.removedMusicCuesCount} رمز موسيقى و${result.cleanedSdhTagsCount} وصف مؤثر.',
      cues: result.cleanedCues,
    );
    return result;
  }

  // ─── Cue Editor CRUD ───

  void updateCue(UnifiedSubtitleCue updatedCue) {
    if (!state.hasCues) return;
    final list = [
      for (final c in state.cues) c.id == updatedCue.id ? updatedCue : c,
    ]..sort((a, b) => a.startMs.compareTo(b.startMs));
    final reindexed = _reindex(list);
    _commitNewVersion(
      label: 'تعديل سطر #${updatedCue.index}',
      description: 'تحديث النص أو التوقيت أو المتحدث يدوياً.',
      cues: reindexed,
    );
  }

  void deleteCue(String id) {
    if (!state.hasCues) return;
    final filtered = state.cues.where((c) => c.id != id).toList();
    _commitNewVersion(
      label: 'حذف سطر',
      description: 'تم حذف سطر ترجمة.',
      cues: _reindex(filtered),
    );
  }

  void splitCue(String id) {
    final idx = state.cues.indexWhere((c) => c.id == id);
    if (idx == -1) return;
    final cue = state.cues[idx];
    final words = cue.text.split(RegExp(r'\s+'));
    if (words.length < 2) return;
    final midWord = words.length ~/ 2;
    final midMs = cue.startMs + (cue.durationMs ~/ 2);
    final part1 = cue.copyWith(
      endMs: midMs - 20,
      text: words.sublist(0, midWord).join(' '),
    );
    final part2 = cue.copyWith(
      id: '${cue.id}_b_${DateTime.now().millisecondsSinceEpoch}',
      startMs: midMs + 20,
      text: words.sublist(midWord).join(' '),
    );
    final next = List<UnifiedSubtitleCue>.from(state.cues)
      ..removeAt(idx)
      ..insertAll(idx, [part1, part2]);
    _commitNewVersion(
      label: 'تقسيم سطر',
      description: 'تم تقسيم السطر إلى سطرين متوازنين.',
      cues: _reindex(next),
    );
  }

  void mergeCueWithNext(String id) {
    final idx = state.cues.indexWhere((c) => c.id == id);
    if (idx == -1 || idx + 1 >= state.cues.length) return;
    final a = state.cues[idx];
    final b = state.cues[idx + 1];
    final merged = a.copyWith(
      endMs: b.endMs > a.endMs ? b.endMs : a.endMs,
      text: '${a.text}\n${b.text}',
    );
    final next = List<UnifiedSubtitleCue>.from(state.cues)
      ..removeAt(idx + 1)
      ..[idx] = merged;
    _commitNewVersion(
      label: 'دمج سطرين',
      description: 'تم دمج سطرين متتاليين.',
      cues: _reindex(next),
    );
  }

  void addCue({
    required int startMs,
    required int endMs,
    required String text,
    String? speakerName,
  }) {
    final newCue = UnifiedSubtitleCue(
      id: 'manual_${DateTime.now().millisecondsSinceEpoch}',
      index: state.cues.length + 1,
      startMs: startMs,
      endMs: endMs > startMs ? endMs : startMs + 2000,
      text: text,
      speakerName: speakerName,
    );
    if (state.document == null) {
      final doc = UnifiedSubtitleDocument(
        documentId: 'doc_manual_${DateTime.now().millisecondsSinceEpoch}',
        title: 'manual_subtitles.srt',
        format: SubtitleSourceFormat.srt,
        sourceFingerprint: 'manual',
        cues: [newCue],
      );
      state = state.copyWith(
        document: doc,
        fileName: 'manual_subtitles.srt',
        encodingName: 'UTF-8',
        healthReport: SubtitleHealthEvaluator.evaluate([newCue]),
        usingEmbeddedLiveTrack: false,
        clearEmbeddedLabel: true,
        clearActiveCue: true,
      );
      updatePosition(Duration(milliseconds: _lastPositionMs));
      return;
    }
    final next = [...state.cues, newCue]
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
    _commitNewVersion(
      label: 'إضافة سطر',
      description: 'تمت إضافة سطر ترجمة جديد.',
      cues: _reindex(next),
    );
  }

  // ─── Undo / Redo / History ───

  void undo() {
    if (!state.canUndo) return;
    revertToVersion(state.document!.currentVersion - 1);
  }

  void redo() {
    if (!state.canRedo) return;
    revertToVersion(state.document!.currentVersion + 1);
  }

  void revertToVersion(int versionNumber) {
    final doc = state.document;
    if (doc == null) return;
    final reverted = doc.revertToVersion(versionNumber);
    state = state.copyWith(
      document: reverted,
      healthReport: SubtitleHealthEvaluator.evaluate(reverted.cues),
      clearActiveCue: true,
    );
    updatePosition(Duration(milliseconds: _lastPositionMs));
  }

  // ─── Multi-Engine Translation ───

  Future<TranslationRunResult?> translateCurrentSubtitle(
    TranslationConfig config,
  ) async {
    if (!state.hasCues || state.isTranslating) return null;

    _cancelTranslationFlag = false;
    state = state.copyWith(
      isTranslating: true,
      translationProgress: TranslationProgress(
        completed: 0,
        total: state.cues.length,
        activeEngineName: config.engine.displayName,
        statusMessage: 'جارٍ تجهيز الأسطر للترجمة...',
      ),
      clearError: true,
    );

    try {
      final result = await _translator.translateCues(
        sourceCues: state.cues,
        config: config,
        isCancelled: () => _cancelTranslationFlag,
        onProgress: (p) {
          if (mounted) {
            state = state.copyWith(translationProgress: p);
          }
        },
      );

      if (result.cues.isNotEmpty && result.qualityReport.translatedCount > 0) {
        final targetLang = SubtitleLanguage.byCode(config.targetLanguage);
        _commitNewVersion(
          label: 'ترجمة إلى ${targetLang.nameAr}',
          description:
              '${result.enginesUsedSummary} • دقة ${result.qualityReport.score}%',
          cues: result.cues,
        );
      }

      if (config.preserveOriginalForDual && !state.style.showDualSubtitles) {
        updateStyle(state.style.copyWith(showDualSubtitles: true));
      }

      state = state.copyWith(
        isTranslating: false,
        lastTranslationReport: result.qualityReport,
        lastTranslationEngines: result.enginesUsedSummary,
        clearTranslationProgress: true,
      );
      return result;
    } catch (e) {
      state = state.copyWith(
        isTranslating: false,
        clearTranslationProgress: true,
        lastError: 'فشلت الترجمة: $e',
      );
      return null;
    }
  }

  void cancelTranslation() {
    _cancelTranslationFlag = true;
  }

  // ─── Export Helpers ───

  String exportAs(String format) {
    final cues = state.cues;
    switch (format.toLowerCase()) {
      case 'vtt':
        return SubtitleExporter.toVtt(cues);
      case 'ass':
        return SubtitleExporter.toAss(
          cues,
          style: state.style,
          title: state.fileName ?? 'Vela Export',
        );
      case 'txt':
        return SubtitleExporter.toPlainText(cues, includeTimestamps: true);
      case 'srt':
      default:
        return SubtitleExporter.toSrt(cues);
    }
  }

  void _commitNewVersion({
    required String label,
    required String description,
    required List<UnifiedSubtitleCue> cues,
  }) {
    final doc = state.document;
    if (doc == null) return;
    final trimmedHistory = doc.versionHistory
        .where((v) => v.versionNumber <= doc.currentVersion)
        .toList();
    final baseDoc = UnifiedSubtitleDocument(
      documentId: doc.documentId,
      title: doc.title,
      format: doc.format,
      languageCode: doc.languageCode,
      sourceFingerprint: doc.sourceFingerprint,
      cues: doc.cues,
      rawHeaders: doc.rawHeaders,
      currentVersion: doc.currentVersion,
      versionHistory: trimmedHistory,
    );
    final nextDoc = baseDoc.deriveNewVersion(
      label: label,
      description: description,
      newCues: cues,
    );
    state = state.copyWith(
      document: nextDoc,
      healthReport: SubtitleHealthEvaluator.evaluate(cues),
      clearActiveCue: true,
    );
    updatePosition(Duration(milliseconds: _lastPositionMs));
  }

  List<UnifiedSubtitleCue> _reindex(List<UnifiedSubtitleCue> cues) {
    return List.generate(
      cues.length,
      (i) => cues[i].copyWith(index: i + 1),
    );
  }

  String? _extensionOf(String? name) {
    if (name == null || !name.contains('.')) return null;
    return name.split('.').last.toLowerCase();
  }

  SubtitleSourceFormat _sourceFormatFromExt(String? ext) {
    switch (ext) {
      case 'ass':
        return SubtitleSourceFormat.ass;
      case 'ssa':
        return SubtitleSourceFormat.ssa;
      case 'vtt':
      case 'webvtt':
        return SubtitleSourceFormat.vtt;
      case 'ttml':
      case 'dfxp':
      case 'xml':
        return SubtitleSourceFormat.ttml;
      case 'sbv':
        return SubtitleSourceFormat.sbv;
      case 'smi':
      case 'sami':
        return SubtitleSourceFormat.sami;
      case 'lrc':
        return SubtitleSourceFormat.lrc;
      case 'sub':
        return SubtitleSourceFormat.microDvd;
      case 'mpl':
      case 'mpl2':
        return SubtitleSourceFormat.mpl2;
      default:
        return SubtitleSourceFormat.srt;
    }
  }
}

final subtitleWorkspaceProvider =
    StateNotifierProvider<SubtitleWorkspaceNotifier, SubtitleWorkspaceState>(
  (ref) {
    AppPreferences? prefs;
    try {
      prefs = ref.watch(appPreferencesProvider);
    } catch (_) {
      prefs = null;
    }
    return SubtitleWorkspaceNotifier(prefs: prefs);
  },
);

final subtitleOnlineRepositoryProvider = Provider<SubtitleOnlineRepository>(
  (ref) => SubtitleOnlineRepository(),
);

/// Reactive subtitle provider API keys stored locally.
class SubtitleProviderKeysNotifier
    extends StateNotifier<Map<SubtitleProviderId, String>> {
  final AppPreferences? _prefs;
  SubtitleProviderKeysNotifier(this._prefs)
      : super(_prefs?.loadProviderKeys() ?? const {});

  Future<void> setKey(SubtitleProviderId id, String key) async {
    final next = Map<SubtitleProviderId, String>.from(state);
    if (key.trim().isEmpty) {
      next.remove(id);
    } else {
      next[id] = key.trim();
    }
    state = next;
    await _prefs?.saveProviderKey(id, key);
  }
}

final subtitleProviderKeysProvider = StateNotifierProvider<
    SubtitleProviderKeysNotifier, Map<SubtitleProviderId, String>>((ref) {
  AppPreferences? prefs;
  try {
    prefs = ref.watch(appPreferencesProvider);
  } catch (_) {}
  return SubtitleProviderKeysNotifier(prefs);
});
