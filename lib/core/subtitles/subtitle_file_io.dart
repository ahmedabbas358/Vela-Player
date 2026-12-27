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
  static const List<String> supportedExtensions = [
    'srt',
    'vtt',
    'ass',
    'ssa',
    'sub',
    'zip',
    'gz',
  ];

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

  /// Automatically searches the video's parent folder for matching subtitle files.
  static Future<List<File>> findCompanionSubtitles(String videoPath) async {
    if (videoPath.startsWith('http://') || videoPath.startsWith('https://')) {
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

      final matches = <File>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        final dot = name.lastIndexOf('.');
        if (dot == -1) continue;
        final ext = name.substring(dot + 1).toLowerCase();
        if (!const {'srt', 'ass', 'ssa', 'vtt', 'sub'}.contains(ext)) continue;

        final stem = name.substring(0, dot).toLowerCase();
        if (stem == baseName ||
            stem.startsWith('$baseName.') ||
            stem.startsWith('$baseName ') ||
            stem.startsWith('$baseName-')) {
          matches.add(entity);
        }
      }

      // Prefer Arabic companion subtitles first, then SRT/ASS.
      matches.sort((a, b) {
        final an = a.path.toLowerCase();
        final bn = b.path.toLowerCase();
        final aAr = an.contains('.ar.') || an.contains('arabic') ? 0 : 1;
        final bAr = bn.contains('.ar.') || bn.contains('arabic') ? 0 : 1;
        if (aAr != bAr) return aAr.compareTo(bAr);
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
