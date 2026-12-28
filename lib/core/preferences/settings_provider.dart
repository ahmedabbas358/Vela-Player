import 'package:flutter_riverpod/legacy.dart';

import 'app_preferences.dart';

class AppSettingsState {
  final String preferredEngine;
  final bool hardwareDecoding;
  final bool autoResume;
  final bool autoLoadCompanionSub;
  final String defaultSubtitleLang;
  final bool autoHealthScan;
  final bool showDiagnosticHud;
  final bool softKneeLimiter;
  final bool nightModeDrc;
  final bool wifiOnlyDownloads;
  final String localeCode;
  final bool darkMode;
  final bool onboardingSeen;
  final String aiPerformanceProfile; // batterySaver | balanced | highAccuracy | manual
  final double aiConfidenceThreshold;
  final bool gestureSeekEnabled;
  final bool gestureVolumeEnabled;
  final bool gestureBrightnessEnabled;
  final Set<String> disabledProviders;
  final String customStremioAddonUrl;
  final String mxViewMode; // folders | allFiles
  final String mxLayoutMode; // list | grid
  final String mxSortField; // name | date | size | duration
  final bool mxSortAscending;
  final bool autoPlayNextEpisode;
  final bool backgroundPlayEnabled;
  final int doubleTapSeekSeconds;
  final bool pinchZoomEnabled;
  final bool subtitleGesturesEnabled;
  final bool rememberBrightness;
  final String themeVariant; // dark | amoled | light
  final List<String> customScanFolders;

  const AppSettingsState({
    this.preferredEngine = 'libmpv',
    this.hardwareDecoding = true,
    this.autoResume = true,
    this.autoLoadCompanionSub = true,
    this.defaultSubtitleLang = 'ar',
    this.autoHealthScan = true,
    this.showDiagnosticHud = false,
    this.softKneeLimiter = true,
    this.nightModeDrc = false,
    this.wifiOnlyDownloads = false,
    this.localeCode = 'ar',
    this.darkMode = true,
    this.onboardingSeen = false,
    this.aiPerformanceProfile = 'balanced',
    this.aiConfidenceThreshold = 0.65,
    this.gestureSeekEnabled = true,
    this.gestureVolumeEnabled = true,
    this.gestureBrightnessEnabled = true,
    this.disabledProviders = const {},
    this.customStremioAddonUrl = '',
    this.mxViewMode = 'folders',
    this.mxLayoutMode = 'list',
    this.mxSortField = 'name',
    this.mxSortAscending = true,
    this.autoPlayNextEpisode = true,
    this.backgroundPlayEnabled = false,
    this.doubleTapSeekSeconds = 10,
    this.pinchZoomEnabled = true,
    this.subtitleGesturesEnabled = true,
    this.rememberBrightness = true,
    this.themeVariant = 'dark',
    this.customScanFolders = const [],
  });

  bool get isRtl => localeCode == 'ar';

  AppSettingsState copyWith({
    String? preferredEngine,
    bool? hardwareDecoding,
    bool? autoResume,
    bool? autoLoadCompanionSub,
    String? defaultSubtitleLang,
    bool? autoHealthScan,
    bool? showDiagnosticHud,
    bool? softKneeLimiter,
    bool? nightModeDrc,
    bool? wifiOnlyDownloads,
    String? localeCode,
    bool? darkMode,
    bool? onboardingSeen,
    String? aiPerformanceProfile,
    double? aiConfidenceThreshold,
    bool? gestureSeekEnabled,
    bool? gestureVolumeEnabled,
    bool? gestureBrightnessEnabled,
    Set<String>? disabledProviders,
    String? customStremioAddonUrl,
    String? mxViewMode,
    String? mxLayoutMode,
    String? mxSortField,
    bool? mxSortAscending,
    bool? autoPlayNextEpisode,
    bool? backgroundPlayEnabled,
    int? doubleTapSeekSeconds,
    bool? pinchZoomEnabled,
    bool? subtitleGesturesEnabled,
    bool? rememberBrightness,
    String? themeVariant,
    List<String>? customScanFolders,
  }) {
    return AppSettingsState(
      preferredEngine: preferredEngine ?? this.preferredEngine,
      hardwareDecoding: hardwareDecoding ?? this.hardwareDecoding,
      autoResume: autoResume ?? this.autoResume,
      autoLoadCompanionSub:
          autoLoadCompanionSub ?? this.autoLoadCompanionSub,
      defaultSubtitleLang: defaultSubtitleLang ?? this.defaultSubtitleLang,
      autoHealthScan: autoHealthScan ?? this.autoHealthScan,
      showDiagnosticHud: showDiagnosticHud ?? this.showDiagnosticHud,
      softKneeLimiter: softKneeLimiter ?? this.softKneeLimiter,
      nightModeDrc: nightModeDrc ?? this.nightModeDrc,
      wifiOnlyDownloads: wifiOnlyDownloads ?? this.wifiOnlyDownloads,
      localeCode: localeCode ?? this.localeCode,
      darkMode: darkMode ?? this.darkMode,
      onboardingSeen: onboardingSeen ?? this.onboardingSeen,
      aiPerformanceProfile: aiPerformanceProfile ?? this.aiPerformanceProfile,
      aiConfidenceThreshold:
          aiConfidenceThreshold ?? this.aiConfidenceThreshold,
      gestureSeekEnabled: gestureSeekEnabled ?? this.gestureSeekEnabled,
      gestureVolumeEnabled: gestureVolumeEnabled ?? this.gestureVolumeEnabled,
      gestureBrightnessEnabled:
          gestureBrightnessEnabled ?? this.gestureBrightnessEnabled,
      disabledProviders: disabledProviders ?? this.disabledProviders,
      customStremioAddonUrl:
          customStremioAddonUrl ?? this.customStremioAddonUrl,
      mxViewMode: mxViewMode ?? this.mxViewMode,
      mxLayoutMode: mxLayoutMode ?? this.mxLayoutMode,
      mxSortField: mxSortField ?? this.mxSortField,
      mxSortAscending: mxSortAscending ?? this.mxSortAscending,
      autoPlayNextEpisode: autoPlayNextEpisode ?? this.autoPlayNextEpisode,
      backgroundPlayEnabled:
          backgroundPlayEnabled ?? this.backgroundPlayEnabled,
      doubleTapSeekSeconds: doubleTapSeekSeconds ?? this.doubleTapSeekSeconds,
      pinchZoomEnabled: pinchZoomEnabled ?? this.pinchZoomEnabled,
      subtitleGesturesEnabled:
          subtitleGesturesEnabled ?? this.subtitleGesturesEnabled,
      rememberBrightness: rememberBrightness ?? this.rememberBrightness,
      themeVariant: themeVariant ?? this.themeVariant,
      customScanFolders: customScanFolders ?? this.customScanFolders,
    );
  }
}

class AppSettingsNotifier extends StateNotifier<AppSettingsState> {
  final AppPreferences? _prefs;

  AppSettingsNotifier(this._prefs)
      : super(
          _prefs == null
              ? const AppSettingsState()
              : AppSettingsState(
                  preferredEngine: _prefs.preferredEngine,
                  hardwareDecoding: _prefs.hardwareDecoding,
                  autoResume: _prefs.autoResume,
                  autoLoadCompanionSub: _prefs.autoLoadCompanionSub,
                  defaultSubtitleLang: _prefs.defaultSubtitleLang,
                  autoHealthScan: _prefs.autoHealthScan,
                  showDiagnosticHud: _prefs.showDiagnosticHud,
                  softKneeLimiter: _prefs.softKneeLimiter,
                  nightModeDrc: _prefs.nightModeDrc,
                  wifiOnlyDownloads: _prefs.wifiOnlyDownloads,
                  localeCode: _prefs.localeCode,
                  darkMode: _prefs.darkMode,
                  onboardingSeen: _prefs.onboardingSeen,
                  aiPerformanceProfile: _prefs.aiPerformanceProfile,
                  aiConfidenceThreshold: _prefs.aiConfidenceThreshold,
                  gestureSeekEnabled: _prefs.gestureSeekEnabled,
                  gestureVolumeEnabled: _prefs.gestureVolumeEnabled,
                  gestureBrightnessEnabled: _prefs.gestureBrightnessEnabled,
                  disabledProviders: _prefs.disabledProviders,
                  customStremioAddonUrl: _prefs.customStremioAddonUrl,
                  mxViewMode: _prefs.mxViewMode,
                  mxLayoutMode: _prefs.mxLayoutMode,
                  mxSortField: _prefs.mxSortField,
                  mxSortAscending: _prefs.mxSortAscending,
                  autoPlayNextEpisode: _prefs.autoPlayNextEpisode,
                  backgroundPlayEnabled: _prefs.backgroundPlayEnabled,
                  doubleTapSeekSeconds: _prefs.doubleTapSeekSeconds,
                  pinchZoomEnabled: _prefs.pinchZoomEnabled,
                  subtitleGesturesEnabled: _prefs.subtitleGesturesEnabled,
                  rememberBrightness: _prefs.rememberBrightness,
                  themeVariant: _prefs.themeVariant,
                  customScanFolders: _prefs.customScanFolders,
                ),
        );

  void setPreferredEngine(String value) {
    state = state.copyWith(preferredEngine: value);
    _prefs?.setPreferredEngine(value);
  }

  void setHardwareDecoding(bool value) {
    state = state.copyWith(hardwareDecoding: value);
    _prefs?.setHardwareDecoding(value);
  }

  void setAutoResume(bool value) {
    state = state.copyWith(autoResume: value);
    _prefs?.setAutoResume(value);
  }

  void setAutoLoadCompanionSub(bool value) {
    state = state.copyWith(autoLoadCompanionSub: value);
    _prefs?.setAutoLoadCompanionSub(value);
  }

  void setDefaultSubtitleLang(String value) {
    state = state.copyWith(defaultSubtitleLang: value);
    _prefs?.setDefaultSubtitleLang(value);
  }

  void setAutoHealthScan(bool value) {
    state = state.copyWith(autoHealthScan: value);
    _prefs?.setAutoHealthScan(value);
  }

  void setShowDiagnosticHud(bool value) {
    state = state.copyWith(showDiagnosticHud: value);
    _prefs?.setShowDiagnosticHud(value);
  }

  void setSoftKneeLimiter(bool value) {
    state = state.copyWith(softKneeLimiter: value);
    _prefs?.setSoftKneeLimiter(value);
  }

  void setNightModeDrc(bool value) {
    state = state.copyWith(nightModeDrc: value);
    _prefs?.setNightModeDrc(value);
  }

  void setWifiOnlyDownloads(bool value) {
    state = state.copyWith(wifiOnlyDownloads: value);
    _prefs?.setWifiOnlyDownloads(value);
  }

  void setLocaleCode(String value) {
    state = state.copyWith(localeCode: value);
    _prefs?.setLocaleCode(value);
  }

  void setDarkMode(bool value) {
    state = state.copyWith(
      darkMode: value,
      themeVariant: value ? 'dark' : 'light',
    );
    _prefs?.setDarkMode(value);
    _prefs?.setThemeVariant(value ? 'dark' : 'light');
  }

  void setThemeVariant(String value) {
    final isDark = value != 'light';
    state = state.copyWith(themeVariant: value, darkMode: isDark);
    _prefs?.setThemeVariant(value);
    _prefs?.setDarkMode(isDark);
  }

  void markOnboardingSeen() {
    state = state.copyWith(onboardingSeen: true);
    _prefs?.setOnboardingSeen(true);
  }

  void setAiPerformanceProfile(String value) {
    state = state.copyWith(aiPerformanceProfile: value);
    _prefs?.setAiPerformanceProfile(value);
  }

  void setAiConfidenceThreshold(double value) {
    final clamped = value.clamp(0.3, 0.95);
    state = state.copyWith(aiConfidenceThreshold: clamped);
    _prefs?.setAiConfidenceThreshold(clamped);
  }

  void setGestureSeekEnabled(bool value) {
    state = state.copyWith(gestureSeekEnabled: value);
    _prefs?.setGestureSeekEnabled(value);
  }

  void setGestureVolumeEnabled(bool value) {
    state = state.copyWith(gestureVolumeEnabled: value);
    _prefs?.setGestureVolumeEnabled(value);
  }

  void setGestureBrightnessEnabled(bool value) {
    state = state.copyWith(gestureBrightnessEnabled: value);
    _prefs?.setGestureBrightnessEnabled(value);
  }

  void setMxViewMode(String value) {
    state = state.copyWith(mxViewMode: value);
    _prefs?.setMxViewMode(value);
  }

  void setMxLayoutMode(String value) {
    state = state.copyWith(mxLayoutMode: value);
    _prefs?.setMxLayoutMode(value);
  }

  void setMxSortField(String value) {
    state = state.copyWith(mxSortField: value);
    _prefs?.setMxSortField(value);
  }

  void setMxSortAscending(bool value) {
    state = state.copyWith(mxSortAscending: value);
    _prefs?.setMxSortAscending(value);
  }

  void setAutoPlayNextEpisode(bool value) {
    state = state.copyWith(autoPlayNextEpisode: value);
    _prefs?.setAutoPlayNextEpisode(value);
  }

  void setBackgroundPlayEnabled(bool value) {
    state = state.copyWith(backgroundPlayEnabled: value);
    _prefs?.setBackgroundPlayEnabled(value);
  }

  void setDoubleTapSeekSeconds(int seconds) {
    final clamped = seconds.clamp(5, 60);
    state = state.copyWith(doubleTapSeekSeconds: clamped);
    _prefs?.setDoubleTapSeekSeconds(clamped);
  }

  void setPinchZoomEnabled(bool value) {
    state = state.copyWith(pinchZoomEnabled: value);
    _prefs?.setPinchZoomEnabled(value);
  }

  void setSubtitleGesturesEnabled(bool value) {
    state = state.copyWith(subtitleGesturesEnabled: value);
    _prefs?.setSubtitleGesturesEnabled(value);
  }

  void setRememberBrightness(bool value) {
    state = state.copyWith(rememberBrightness: value);
    _prefs?.setRememberBrightness(value);
  }

  void addCustomScanFolder(String folderPath) {
    final clean = folderPath.trim();
    if (clean.isEmpty || state.customScanFolders.contains(clean)) return;
    final next = [...state.customScanFolders, clean];
    state = state.copyWith(customScanFolders: next);
    _prefs?.setCustomScanFolders(next);
  }

  void removeCustomScanFolder(String folderPath) {
    final next = state.customScanFolders.where((f) => f != folderPath).toList();
    state = state.copyWith(customScanFolders: next);
    _prefs?.setCustomScanFolders(next);
  }

  void toggleProviderEnabled(String providerName, bool enabled) {
    final next = Set<String>.from(state.disabledProviders);
    if (enabled) {
      next.remove(providerName);
    } else {
      next.add(providerName);
    }
    state = state.copyWith(disabledProviders: next);
    _prefs?.setDisabledProviders(next);
  }

  void setCustomStremioAddonUrl(String value) {
    state = state.copyWith(customStremioAddonUrl: value.trim());
    _prefs?.setCustomStremioAddonUrl(value);
  }

  Future<void> resetAll() async {
    await _prefs?.resetAllSettings();
    state = AppSettingsState(
      onboardingSeen: true,
      customScanFolders: state.customScanFolders,
    );
  }
}

final appSettingsProvider =
    StateNotifierProvider<AppSettingsNotifier, AppSettingsState>((ref) {
  AppPreferences? prefs;
  try {
    prefs = ref.watch(appPreferencesProvider);
  } catch (_) {}
  return AppSettingsNotifier(prefs);
});
