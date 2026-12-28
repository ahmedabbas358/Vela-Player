import 'dart:convert';
import 'dart:io';

import 'package:ai/ai.dart';
import 'package:path_provider/path_provider.dart';
import 'package:subtitle_core/subtitle_core.dart';

import '../library/playlist_repository.dart';
import '../preferences/app_preferences.dart';

/// Complete portable local backup/restore for Vela Player user data.
/// Excludes secret API keys by default for safety.
class VelaBackupService {
  static const int schemaVersion = 1;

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
      'appVersion': '2026.3.0',
      'createdAt': DateTime.now().toIso8601String(),
      'activeStyle': activeStyle.toJson(),
      'customPresets': customPresets.map((p) => p.toJson()).toList(),
      'characters': characters.map((c) => c.toJson()).toList(),
      'playlists': playlists.map((p) => p.toJson()).toList(),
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
      },
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static Future<File> saveBackupToFile(String jsonContent) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}VelaBackups');
    if (!await dir.exists()) await dir.create(recursive: true);
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    final file = File('${dir.path}${Platform.pathSeparator}vela_backup_$stamp.json');
    await file.writeAsString(jsonContent, encoding: utf8, flush: true);
    return file;
  }
}
