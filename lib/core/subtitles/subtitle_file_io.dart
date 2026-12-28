import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:subtitle_core/subtitle_core.dart';

class LoadedSubtitleFile {
  final String fileName;
  final String filePath;
  final String extension;
  final String content;
  final String encodingName;

  const LoadedSubtitleFile({
    required this.fileName,
    required this.filePath,
    required this.extension,
    required this.content,
    required this.encodingName,
  });
}

/// Safe subtitle file I/O with proper UTF-8 / UTF-16 / Windows-1256 (Arabic) decoding,
/// ZIP/GZIP archive unpacking, companion subtitle auto-discovery, and exporting.
class SubtitleFileIo {
  static const List<String> textExtensions = [
    'srt',
    'vtt',
    'webvtt',
    'ass',
    'ssa',
    'sub',
    'sbv',
    'ttml',
    'dfxp',
    'xml',
    'smi',
    'sami',
    'lrc',
    'mpl',
  ];

  static const List<String> bitmapExtensions = ['sup', 'idx'];

  static const List<String> supportedExtensions = [
    ...textExtensions,
    ...bitmapExtensions,
    'zip',
    'gz',
  ];

  static bool isBitmapSubtitleExtension(String extOrPath) {
    final normalized = extOrPath.toLowerCase().contains('.')
        ? extOrPath.toLowerCase().split('.').last
        : extOrPath.toLowerCase();
    return bitmapExtensions.contains(normalized);
  }

  /// Reads a local subtitle file (or archive) using smart encoding detection.
  static Future<LoadedSubtitleFile?> readSubtitleFile(String path) async {
    final file = File(path);
    if (!await file.exists()) return null;

    final bytes = await file.readAsBytes();
    final fileName = path.split(RegExp(r'[/\\]')).last;
    final extracted = SubtitleArchiveExtractor.extractSubtitles(
      bytes,
      fallbackFileName: fileName,
    );
    if (extracted.isEmpty) return null;

    final best = extracted.first;
    return LoadedSubtitleFile(
      fileName: best.fileName,
      filePath: path,
      extension: best.extension,
      content: best.content,
      encodingName: best.encodingName,
    );
  }

  /// Automatically searches the video's parent folder AND Subs/Subtitles subfolders
  /// for matching subtitle files (prioritizing Arabic companions first).
  static Future<List<File>> findCompanionSubtitles(String videoPath) async {
    final lower = videoPath.toLowerCase();
    if (lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('rtsp://') ||
        lower.startsWith('rtmp://') ||
        lower.startsWith('udp://') ||
        lower.startsWith('mms://')) {
      return const [];
    }
    try {
      final videoFile = File(videoPath);
      if (!await videoFile.exists()) return const [];
      final dir = videoFile.parent;
      if (!await dir.exists()) return const [];

      final baseName = videoFile.uri.pathSegments.last
          .replaceAll(RegExp(r'\.[^.]+$'), '')
          .toLowerCase();
      final textSet = textExtensions.toSet();

      final searchDirs = <Directory>[dir];
      for (final subName in const ['Subs', 'Subtitles', 'subs', 'subtitles']) {
        final subDir = Directory('${dir.path}${Platform.pathSeparator}$subName');
        if (await subDir.exists()) searchDirs.add(subDir);
      }

      final matches = <File>[];
      final seen = <String>{};
      for (final sDir in searchDirs) {
        final isSubFolder = sDir.path != dir.path;
        await for (final entity in sDir.list(followLinks: false)) {
          if (entity is! File) continue;
          final name = entity.uri.pathSegments.last;
          final dot = name.lastIndexOf('.');
          if (dot == -1) continue;
          final ext = name.substring(dot + 1).toLowerCase();
          if (!textSet.contains(ext)) continue;

          final stem = name.substring(0, dot).toLowerCase();
          final matchesName = stem == baseName ||
              stem.startsWith('$baseName.') ||
              stem.startsWith('$baseName ') ||
              stem.startsWith('$baseName-') ||
              (isSubFolder &&
                  (stem.contains(baseName) ||
                      stem.contains('ar') ||
                      stem.contains('arabic') ||
                      stem == 'english' ||
                      stem == 'eng'));
          if (matchesName && seen.add(entity.path)) {
            matches.add(entity);
          }
        }
      }

      // Prefer Arabic companion subtitles first, then ASS/SRT/VTT.
      matches.sort((a, b) {
        final an = a.path.toLowerCase();
        final bn = b.path.toLowerCase();
        final aAr = (an.contains('.ar.') ||
                an.contains('.ara.') ||
                an.contains('_ar') ||
                an.contains('arabic'))
            ? 0
            : 1;
        final bAr = (bn.contains('.ar.') ||
                bn.contains('.ara.') ||
                bn.contains('_ar') ||
                bn.contains('arabic'))
            ? 0
            : 1;
        if (aAr != bAr) return aAr.compareTo(bAr);
        final aAss = (an.endsWith('.ass') || an.endsWith('.srt')) ? 0 : 1;
        final bAss = (bn.endsWith('.ass') || bn.endsWith('.srt')) ? 0 : 1;
        if (aAss != bAss) return aAss.compareTo(bAss);
        return an.compareTo(bn);
      });
      return matches;
    } catch (_) {
      return const [];
    }
  }

  /// Saves exported subtitle content in UTF-8 with BOM (optional for Windows compatibility).
  static Future<File> saveExportedSubtitle({
    required String content,
    required String suggestedName,
    String extension = 'srt',
    bool includeUtf8Bom = true,
  }) async {
    final baseDir = await _resolveExportDirectory();
    final safeStem = suggestedName
        .replaceAll(RegExp(r'\.[^.]+$'), '')
        .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
        .trim();
    final finalName =
        '${safeStem.isEmpty ? 'vela_subtitle' : safeStem}.$extension';
    final file = File('${baseDir.path}${Platform.pathSeparator}$finalName');

    final prefix = includeUtf8Bom ? '\uFEFF' : '';
    await file.writeAsString('$prefix$content', encoding: utf8, flush: true);
    return file;
  }

  static Future<Directory> _resolveExportDirectory() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}${Platform.pathSeparator}VelaSubtitles');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (_) {
      final fallback = Directory.systemTemp;
      return fallback;
    }
  }
}
