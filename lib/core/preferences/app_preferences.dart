import 'dart:convert';

import 'package:ai/ai.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subtitle_core/subtitle_core.dart';

/// Complete persistent preferences repository backed by SharedPreferences.
class AppPreferences {
  final SharedPreferences _prefs;

  AppPreferences(this._prefs);

  // ─── Keys ───
  static const _keyStyleConfig = 'vela_sub_style_v2';
  static const _keyCustomPresets = 'vela_sub_custom_presets_v2';
  static const _keyLibraryItems = 'vela_library_items_v2';
  static const _keySavedStreams = 'vela_saved_streams_v2';
  static const _keyLastPlaybackRate = 'vela_last_playback_rate';
  static const _keyLastVolume = 'vela_last_volume';
  static const _keyLocaleCode = 'vela_locale_code';
  static const _keyDarkMode = 'vela_dark_mode';
  static const _keyOnboardingSeen = 'vela_onboarding_seen_v1';
  static const _keyPreferredEngine = 'vela_preferred_engine';
  static const _keyHardwareDecoding = 'vela_hw_decoding';
  static const _keyAutoResume = 'vela_auto_resume';
  static const _keyAutoLoadCompanionSub = 'vela_auto_load_companion_sub';
  static const _keyDefaultSubLang = 'vela_default_sub_lang';
  static const _keyAutoHealthScan = 'vela_auto_health_scan';
  static const _keyShowDiagnosticHud = 'vela_show_diag_hud';
  static const _keySoftKneeLimiter = 'vela_soft_knee_limiter';
  static const _keyNightModeDrc = 'vela_night_mode_drc';
  static const _keyWifiOnlyDownloads = 'vela_wifi_only_downloads';
  static const _keyAiPerfProfile = 'vela_ai_perf_profile';
  static const _keyAiConfidenceThreshold = 'vela_ai_confidence_threshold';
  static const _keyDisabledProviders = 'vela_disabled_providers';
  static const _keyGestureSeek = 'vela_gesture_seek';
  static const _keyGestureVolume = 'vela_gesture_volume';
  static const _keyGestureBrightness = 'vela_gesture_brightness';
  static const _keyProviderKeys = 'vela_sub_provider_keys_v2';
  static const _keyCustomAddonUrl = 'vela_custom_stremio_addon_url';
  static const _keyTranslationEngine = 'vela_translation_engine';
  static const _keyTranslationApiKey = 'vela_translation_api_key';
  static const _keyTranslationEndpoint = 'vela_translation_endpoint';
  static const _keyTranslationModel = 'vela_translation_model';
  static const _keyTranslationEmail = 'vela_translation_email';
  static const _keyTranslationGlossary = 'vela_translation_glossary';
  static const _keyTranslationTargetLang = 'vela_translation_target_lang';
  static const _keyRealtimeColoring = 'vela_realtime_coloring_v1';
  static const _keyMxViewMode = 'vela_mx_view_mode';
  static const _keyMxLayoutMode = 'vela_mx_layout_mode';
  static const _keyMxSortField = 'vela_mx_sort_field';
  static const _keyMxSortAscending = 'vela_mx_sort_ascending';
  static const _keyAutoPlayNext = 'vela_auto_play_next_episode';
  static const _keyBackgroundPlay = 'vela_background_play_enabled';
  static const _keyDoubleTapSeekSec = 'vela_double_tap_seek_sec';
  static const _keyPinchZoomEnabled = 'vela_pinch_zoom_enabled';
  static const _keySubtitleGestures = 'vela_subtitle_gestures_enabled';
  static const _keyRememberBrightness = 'vela_remember_brightness';
  static const _keyLastBrightness = 'vela_last_brightness';
  static const _keyThemeVariant = 'vela_theme_variant';
  static const _keyCustomScanFolders = 'vela_custom_scan_folders';

  // ─── Subtitle Style & Custom Presets ───

  SubtitleStyleConfig loadSubtitleStyle() {
    final raw = _prefs.getString(_keyStyleConfig);
    if (raw != null && raw.isNotEmpty) {
      return SubtitleStyleConfig.fromJsonString(raw);
    }
    return SubtitleStyleConfig.classicCinema;
  }

  Future<void> saveSubtitleStyle(SubtitleStyleConfig style) async {
    await _prefs.setString(_keyStyleConfig, style.toJsonString());
  }

  List<SubtitleStyleConfig> loadCustomPresets() {
    final raw = _prefs.getString(_keyCustomPresets);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(SubtitleStyleConfig.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveCustomPresets(List<SubtitleStyleConfig> presets) async {
    final encoded = jsonEncode(presets.map((p) => p.toJson()).toList());
    await _prefs.setString(_keyCustomPresets, encoded);
  }

  // ─── Library & Saved Streams ───

  List<Map<String, dynamic>> loadLibraryJson() {
    final raw = _prefs.getString(_keyLibraryItems);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is List) {
        return list.whereType<Map<String, dynamic>>().toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<void> saveLibraryJson(List<Map<String, dynamic>> items) async {
    await _prefs.setString(_keyLibraryItems, jsonEncode(items));
  }

  List<Map<String, dynamic>> loadSavedStreamsJson() {
    final raw = _prefs.getString(_keySavedStreams);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is List) {
        return list.whereType<Map<String, dynamic>>().toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<void> saveSavedStreamsJson(List<Map<String, dynamic>> items) async {
    await _prefs.setString(_keySavedStreams, jsonEncode(items));
  }

  // ─── Player, AI, Gestures & Appearance ───

  double get lastPlaybackRate => _prefs.getDouble(_keyLastPlaybackRate) ?? 1.0;
  Future<void> setLastPlaybackRate(double rate) =>
      _prefs.setDouble(_keyLastPlaybackRate, rate);

  double get lastVolume => _prefs.getDouble(_keyLastVolume) ?? 100.0;
  Future<void> setLastVolume(double volume) =>
      _prefs.setDouble(_keyLastVolume, volume);

  String get preferredEngine => _prefs.getString(_keyPreferredEngine) ?? 'libmpv';
  Future<void> setPreferredEngine(String engine) =>
      _prefs.setString(_keyPreferredEngine, engine);

  bool get hardwareDecoding => _prefs.getBool(_keyHardwareDecoding) ?? true;
  Future<void> setHardwareDecoding(bool value) =>
      _prefs.setBool(_keyHardwareDecoding, value);

  bool get autoResume => _prefs.getBool(_keyAutoResume) ?? true;
  Future<void> setAutoResume(bool value) =>
      _prefs.setBool(_keyAutoResume, value);

  bool get autoLoadCompanionSub =>
      _prefs.getBool(_keyAutoLoadCompanionSub) ?? true;
  Future<void> setAutoLoadCompanionSub(bool value) =>
      _prefs.setBool(_keyAutoLoadCompanionSub, value);

  String get defaultSubtitleLang => _prefs.getString(_keyDefaultSubLang) ?? 'ar';
  Future<void> setDefaultSubtitleLang(String lang) =>
      _prefs.setString(_keyDefaultSubLang, lang);

  bool get autoHealthScan => _prefs.getBool(_keyAutoHealthScan) ?? true;
  Future<void> setAutoHealthScan(bool value) =>
      _prefs.setBool(_keyAutoHealthScan, value);

  bool get showDiagnosticHud => _prefs.getBool(_keyShowDiagnosticHud) ?? false;
  Future<void> setShowDiagnosticHud(bool value) =>
      _prefs.setBool(_keyShowDiagnosticHud, value);

  bool get softKneeLimiter => _prefs.getBool(_keySoftKneeLimiter) ?? true;
  Future<void> setSoftKneeLimiter(bool value) =>
      _prefs.setBool(_keySoftKneeLimiter, value);

  bool get nightModeDrc => _prefs.getBool(_keyNightModeDrc) ?? false;
  Future<void> setNightModeDrc(bool value) =>
      _prefs.setBool(_keyNightModeDrc, value);

  bool get wifiOnlyDownloads => _prefs.getBool(_keyWifiOnlyDownloads) ?? false;
  Future<void> setWifiOnlyDownloads(bool value) =>
      _prefs.setBool(_keyWifiOnlyDownloads, value);

  String get localeCode => _prefs.getString(_keyLocaleCode) ?? 'ar';
  Future<void> setLocaleCode(String code) =>
      _prefs.setString(_keyLocaleCode, code);

  bool get darkMode => _prefs.getBool(_keyDarkMode) ?? true;
  Future<void> setDarkMode(bool value) => _prefs.setBool(_keyDarkMode, value);

  bool get onboardingSeen => _prefs.getBool(_keyOnboardingSeen) ?? false;
  Future<void> setOnboardingSeen(bool value) =>
      _prefs.setBool(_keyOnboardingSeen, value);

  String get aiPerformanceProfile =>
      _prefs.getString(_keyAiPerfProfile) ?? 'balanced';
  Future<void> setAiPerformanceProfile(String value) =>
      _prefs.setString(_keyAiPerfProfile, value);

  double get aiConfidenceThreshold =>
      _prefs.getDouble(_keyAiConfidenceThreshold) ?? 0.65;
  Future<void> setAiConfidenceThreshold(double value) =>
      _prefs.setDouble(_keyAiConfidenceThreshold, value);

  bool get gestureSeekEnabled => _prefs.getBool(_keyGestureSeek) ?? true;
  Future<void> setGestureSeekEnabled(bool value) =>
      _prefs.setBool(_keyGestureSeek, value);

  bool get gestureVolumeEnabled => _prefs.getBool(_keyGestureVolume) ?? true;
  Future<void> setGestureVolumeEnabled(bool value) =>
      _prefs.setBool(_keyGestureVolume, value);

  bool get gestureBrightnessEnabled =>
      _prefs.getBool(_keyGestureBrightness) ?? true;
  Future<void> setGestureBrightnessEnabled(bool value) =>
      _prefs.setBool(_keyGestureBrightness, value);

  Set<String> get disabledProviders =>
      (_prefs.getStringList(_keyDisabledProviders) ?? const []).toSet();
  Future<void> setDisabledProviders(Set<String> ids) =>
      _prefs.setStringList(_keyDisabledProviders, ids.toList());

  // ─── Per-File Resume & Subtitle Offset ───

  Duration? getResumePosition(String fileKey) {
    final ms = _prefs.getInt('resume_$fileKey');
    return ms != null && ms > 0 ? Duration(milliseconds: ms) : null;
  }

  Future<void> setResumePosition(String fileKey, Duration position) =>
      _prefs.setInt('resume_$fileKey', position.inMilliseconds);

  int getCachedSubOffset(String fileKey) {
    return _prefs.getInt('sub_offset_$fileKey') ?? 0;
  }

  Future<void> setCachedSubOffset(String fileKey, int offsetMs) =>
      _prefs.setInt('sub_offset_$fileKey', offsetMs);

  // ─── Subtitle Provider API Keys & Custom Addon ───

  Map<SubtitleProviderId, String> loadProviderKeys() {
    final raw = _prefs.getString(_keyProviderKeys);
    final result = <SubtitleProviderId, String>{};
    if (raw == null || raw.isEmpty) return result;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        decoded.forEach((k, v) {
          if (k is String && v is String && v.trim().isNotEmpty) {
            for (final id in SubtitleProviderId.values) {
              if (id.name == k) {
                result[id] = v.trim();
                break;
              }
            }
          }
        });
      }
    } catch (_) {}
    return result;
  }

  Future<void> saveProviderKey(SubtitleProviderId provider, String key) async {
    final map = loadProviderKeys();
    if (key.trim().isEmpty) {
      map.remove(provider);
    } else {
      map[provider] = key.trim();
    }
    final serialized = {for (final e in map.entries) e.key.name: e.value};
    await _prefs.setString(_keyProviderKeys, jsonEncode(serialized));
  }

  String get customStremioAddonUrl =>
      _prefs.getString(_keyCustomAddonUrl) ?? '';
  Future<void> setCustomStremioAddonUrl(String url) =>
      _prefs.setString(_keyCustomAddonUrl, url.trim());

  // ─── Translation Config ───

  TranslationConfig loadTranslationConfig() {
    final engineName = _prefs.getString(_keyTranslationEngine);
    final engine = TranslationEngineType.values.firstWhere(
      (e) => e.name == engineName,
      orElse: () => TranslationEngineType.autoBest,
    );
    final rawGlossary = _prefs.getString(_keyTranslationGlossary);
    final glossary = <String, String>{};
    if (rawGlossary != null && rawGlossary.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawGlossary);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (k is String && v is String && k.trim().isNotEmpty) {
              glossary[k.trim()] = v.trim();
            }
          });
        }
      } catch (_) {}
    }

    return TranslationConfig(
      engine: engine,
      targetLanguage: _prefs.getString(_keyTranslationTargetLang) ?? 'ar',
      apiKey: _prefs.getString(_keyTranslationApiKey),
      customEndpointUrl: _prefs.getString(_keyTranslationEndpoint),
      modelName: _prefs.getString(_keyTranslationModel),
      myMemoryEmail: _prefs.getString(_keyTranslationEmail),
      glossary: glossary,
    );
  }

  Future<void> saveTranslationSettings({
    TranslationEngineType? engine,
    String? targetLanguage,
    String? apiKey,
    String? customEndpoint,
    String? modelName,
    String? myMemoryEmail,
    Map<String, String>? glossary,
  }) async {
    if (engine != null) {
      await _prefs.setString(_keyTranslationEngine, engine.name);
    }
    if (targetLanguage != null) {
      await _prefs.setString(_keyTranslationTargetLang, targetLanguage);
    }
    if (apiKey != null) {
      await _prefs.setString(_keyTranslationApiKey, apiKey.trim());
    }
    if (customEndpoint != null) {
      await _prefs.setString(_keyTranslationEndpoint, customEndpoint.trim());
    }
    if (modelName != null) {
      await _prefs.setString(_keyTranslationModel, modelName.trim());
    }
    if (myMemoryEmail != null) {
      await _prefs.setString(_keyTranslationEmail, myMemoryEmail.trim());
    }
    if (glossary != null) {
      await _prefs.setString(_keyTranslationGlossary, jsonEncode(glossary));
    }
  }

  // ─── Real-Time AI Character Coloring Config ───

  RealtimeColoringConfig loadRealtimeColoringConfig() {
    final raw = _prefs.getString(_keyRealtimeColoring);
    if (raw == null || raw.isEmpty) return const RealtimeColoringConfig();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return RealtimeColoringConfig.fromJson(decoded);
      }
    } catch (_) {}
    return const RealtimeColoringConfig();
  }

  Future<void> saveRealtimeColoringConfig(RealtimeColoringConfig config) =>
      _prefs.setString(_keyRealtimeColoring, jsonEncode(config.toJson()));

  // ─── MX Player Browser, Controls & Theme Preferences ───

  String get mxViewMode => _prefs.getString(_keyMxViewMode) ?? 'folders';
  Future<void> setMxViewMode(String value) =>
      _prefs.setString(_keyMxViewMode, value);

  String get mxLayoutMode => _prefs.getString(_keyMxLayoutMode) ?? 'list';
  Future<void> setMxLayoutMode(String value) =>
      _prefs.setString(_keyMxLayoutMode, value);

  String get mxSortField => _prefs.getString(_keyMxSortField) ?? 'name';
  Future<void> setMxSortField(String value) =>
      _prefs.setString(_keyMxSortField, value);

  bool get mxSortAscending => _prefs.getBool(_keyMxSortAscending) ?? true;
  Future<void> setMxSortAscending(bool value) =>
      _prefs.setBool(_keyMxSortAscending, value);

  bool get autoPlayNextEpisode => _prefs.getBool(_keyAutoPlayNext) ?? true;
  Future<void> setAutoPlayNextEpisode(bool value) =>
      _prefs.setBool(_keyAutoPlayNext, value);

  bool get backgroundPlayEnabled => _prefs.getBool(_keyBackgroundPlay) ?? false;
  Future<void> setBackgroundPlayEnabled(bool value) =>
      _prefs.setBool(_keyBackgroundPlay, value);

  int get doubleTapSeekSeconds => _prefs.getInt(_keyDoubleTapSeekSec) ?? 10;
  Future<void> setDoubleTapSeekSeconds(int value) =>
      _prefs.setInt(_keyDoubleTapSeekSec, value.clamp(5, 60));

  bool get pinchZoomEnabled => _prefs.getBool(_keyPinchZoomEnabled) ?? true;
  Future<void> setPinchZoomEnabled(bool value) =>
      _prefs.setBool(_keyPinchZoomEnabled, value);

  bool get subtitleGesturesEnabled =>
      _prefs.getBool(_keySubtitleGestures) ?? true;
  Future<void> setSubtitleGesturesEnabled(bool value) =>
      _prefs.setBool(_keySubtitleGestures, value);

  bool get rememberBrightness => _prefs.getBool(_keyRememberBrightness) ?? true;
  Future<void> setRememberBrightness(bool value) =>
      _prefs.setBool(_keyRememberBrightness, value);

  double get lastBrightness => _prefs.getDouble(_keyLastBrightness) ?? 0.7;
  Future<void> setLastBrightness(double value) =>
      _prefs.setDouble(_keyLastBrightness, value.clamp(0.05, 1.0));

  String get themeVariant =>
      _prefs.getString(_keyThemeVariant) ?? (darkMode ? 'dark' : 'light');
  Future<void> setThemeVariant(String value) =>
      _prefs.setString(_keyThemeVariant, value);

  List<String> get customScanFolders =>
      _prefs.getStringList(_keyCustomScanFolders) ?? const [];
  Future<void> setCustomScanFolders(List<String> folders) =>
      _prefs.setStringList(_keyCustomScanFolders, folders);

  Future<void> resetAllSettings() async {
    final keysToClear = [
      _keyStyleConfig,
      _keyLastPlaybackRate,
      _keyLastVolume,
      _keyPreferredEngine,
      _keyHardwareDecoding,
      _keyAutoResume,
      _keyAutoLoadCompanionSub,
      _keyDefaultSubLang,
      _keyAutoHealthScan,
      _keyShowDiagnosticHud,
      _keySoftKneeLimiter,
      _keyNightModeDrc,
      _keyWifiOnlyDownloads,
      _keyAiPerfProfile,
      _keyAiConfidenceThreshold,
      _keyDisabledProviders,
      _keyGestureSeek,
      _keyGestureVolume,
      _keyGestureBrightness,
      _keyDarkMode,
      _keyRealtimeColoring,
      _keyMxViewMode,
      _keyMxLayoutMode,
      _keyMxSortField,
      _keyMxSortAscending,
      _keyAutoPlayNext,
      _keyBackgroundPlay,
      _keyDoubleTapSeekSec,
      _keyPinchZoomEnabled,
      _keySubtitleGestures,
      _keyRememberBrightness,
      _keyThemeVariant,
    ];
    for (final k in keysToClear) {
      await _prefs.remove(k);
    }
  }
}

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'sharedPreferencesProvider must be overridden in main()',
  );
});

final appPreferencesProvider = Provider<AppPreferences>((ref) {
  return AppPreferences(ref.watch(sharedPreferencesProvider));
});
