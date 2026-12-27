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
    state = state.copyWith(darkMode: value);
    _prefs?.setDarkMode(value);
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
    state = const AppSettingsState(onboardingSeen: true);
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
