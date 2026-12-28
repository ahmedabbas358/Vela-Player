import 'dart:convert';
import 'dart:io';

import 'package:ai/ai.dart';
import 'package:path_provider/path_provider.dart';
import 'package:subtitle_core/subtitle_core.dart';

import '../library/playlist_repository.dart';
import '../preferences/app_preferences.dart';

/// Parsed backup payload produced by [VelaBackupService.parseBackupJson].
class VelaBackupData {
  final int schemaVersion;
  final SubtitleStyleConfig? activeStyle;
  final List<SubtitleStyleConfig> customPresets;
  final List<CharacterProfile> characters;
  final List<MediaPlaylist> playlists;
  final RealtimeColoringConfig? realtimeColoring;
  final List<Map<String, dynamic>> library;
  final Map<String, dynamic> settings;

  const VelaBackupData({
    required this.schemaVersion,
    this.activeStyle,
    this.customPresets = const [],
    this.characters = const [],
    this.playlists = const [],
    this.realtimeColoring,
    this.library = const [],
    this.settings = const {},
  });
}

/// Complete portable local backup/restore for Vela Player user data.
/// Excludes secret API keys by default for safety.
class VelaBackupService {
  static const int schemaVersion = 2;
  static const String appVersion = '2026.3.1';

  static String createBackupJson({
    required SubtitleStyleConfig activeStyle,
    required List<SubtitleStyleConfig> customPresets,
    required List<CharacterProfile> characters,
    required List<MediaPlaylist> playlists,
    required AppPreferences prefs,
  }) {
    final payload = {
      'app': 'Vela Player',
      'schemaVersion': schemaVersion,
      'appVersion': appVersion,
      'createdAt': DateTime.now().toIso8601String(),
      'activeStyle': activeStyle.toJson(),
      'customPresets': customPresets.map((p) => p.toJson()).toList(),
      'characters': characters.map((c) => c.toJson()).toList(),
      'playlists': playlists.map((p) => p.toJson()).toList(),
      'realtimeColoring': prefs.loadRealtimeColoringConfig().toJson(),
      'library': prefs.loadLibraryJson(),
      'settings': {
        'hardwareDecoding': prefs.hardwareDecoding,
        'autoResume': prefs.autoResume,
        'autoLoadCompanionSub': prefs.autoLoadCompanionSub,
        'defaultSubtitleLang': prefs.defaultSubtitleLang,
        'autoHealthScan': prefs.autoHealthScan,
        'softKneeLimiter': prefs.softKneeLimiter,
        'nightModeDrc': prefs.nightModeDrc,
        'localeCode': prefs.localeCode,
        'darkMode': prefs.darkMode,
        'aiPerformanceProfile': prefs.aiPerformanceProfile,
        'doubleTapSeekSeconds': prefs.doubleTapSeekSeconds,
        'pinchZoomEnabled': prefs.pinchZoomEnabled,
        'subtitleGesturesEnabled': prefs.subtitleGesturesEnabled,
        'backgroundPlayEnabled': prefs.backgroundPlayEnabled,
        'autoPlayNextEpisode': prefs.autoPlayNextEpisode,
        'rememberBrightness': prefs.rememberBrightness,
        'themeVariant': prefs.themeVariant,
        'mxViewMode': prefs.mxViewMode,
        'mxLayoutMode': prefs.mxLayoutMode,
        'mxSortField': prefs.mxSortField,
        'mxSortAscending': prefs.mxSortAscending,
      },
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Parses a Vela Player JSON backup (supports schemaVersion 1 and 2 safely).
  static VelaBackupData parseBackupJson(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('ملف النسخة الاحتياطية غير صالح');
    }
    final ver = (decoded['schemaVersion'] as num?)?.toInt() ?? 1;

    SubtitleStyleConfig? activeStyle;
    if (decoded['activeStyle'] is Map<String, dynamic>) {
      activeStyle = SubtitleStyleConfig.fromJson(
        decoded['activeStyle'] as Map<String, dynamic>,
      );
    }

    final customPresets = <SubtitleStyleConfig>[];
    if (decoded['customPresets'] is List) {
      for (final item in decoded['customPresets'] as List) {
        if (item is Map<String, dynamic>) {
          customPresets.add(SubtitleStyleConfig.fromJson(item));
        }
      }
    }

    final characters = <CharacterProfile>[];
    if (decoded['characters'] is List) {
      for (final item in decoded['characters'] as List) {
        if (item is Map<String, dynamic>) {
          characters.add(CharacterProfile.fromJson(item));
        }
      }
    }

    final playlists = <MediaPlaylist>[];
    if (decoded['playlists'] is List) {
      for (final item in decoded['playlists'] as List) {
        if (item is Map<String, dynamic>) {
          playlists.add(MediaPlaylist.fromJson(item));
        }
      }
    }

    RealtimeColoringConfig? realtimeColoring;
    if (decoded['realtimeColoring'] is Map<String, dynamic>) {
      realtimeColoring = RealtimeColoringConfig.fromJson(
        decoded['realtimeColoring'] as Map<String, dynamic>,
      );
    }

    final library = <Map<String, dynamic>>[];
    if (decoded['library'] is List) {
      for (final item in decoded['library'] as List) {
        if (item is Map<String, dynamic>) {
          library.add(item);
        }
      }
    }

    final settings = decoded['settings'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(decoded['settings'] as Map<String, dynamic>)
        : <String, dynamic>{};

    return VelaBackupData(
      schemaVersion: ver,
      activeStyle: activeStyle,
      customPresets: customPresets,
      characters: characters,
      playlists: playlists,
      realtimeColoring: realtimeColoring,
      library: library,
      settings: settings,
    );
  }

  static Future<File> saveBackupToFile(String jsonContent) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}VelaBackups');
    if (!await dir.exists()) await dir.create(recursive: true);
    final stamp =
        DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    final file =
        File('${dir.path}${Platform.pathSeparator}vela_backup_$stamp.json');
    await file.writeAsString(jsonContent, encoding: utf8, flush: true);
    return file;
  }
}
