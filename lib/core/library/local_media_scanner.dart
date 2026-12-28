import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../features/library/domain/models/media_item.dart';
import '../player/native_system_controls.dart';
import '../preferences/app_preferences.dart';
import '../preferences/settings_provider.dart';
import 'library_repository.dart';

/// Represents a local video entry enriched with real file metadata & companion sub detection.
class ScannedVideoEntry {
  final MediaItem item;
  final int sizeBytes;
  final DateTime modifiedAt;
  final bool hasCompanionSubtitle;
  final String folderPath;
  final bool isAudioOnly;

  const ScannedVideoEntry({
    required this.item,
    required this.sizeBytes,
    required this.modifiedAt,
    required this.hasCompanionSubtitle,
    required this.folderPath,
    this.isAudioOnly = false,
  });

  String get formattedSize => formatBytes(sizeBytes);

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '—';
    const kb = 1024.0;
    const mb = kb * 1024.0;
    const gb = mb * 1024.0;
    if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(1)} GB';
    if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
    return '${(bytes / kb).toStringAsFixed(0)} KB';
  }
}

/// MX Player-style grouped video folder.
class MediaFolder {
  final String path;
  final String name;
  final List<ScannedVideoEntry> videos;
  final bool isVirtual;

  const MediaFolder({
    required this.path,
    required this.name,
    required this.videos,
    this.isVirtual = false,
  });

  int get totalSizeBytes =>
      videos.fold<int>(0, (sum, v) => sum + v.sizeBytes);

  int get unwatchedCount =>
      videos.where((v) => !v.item.hasStartedWatching).length;

  DateTime get lastModified {
    if (videos.isEmpty) return DateTime.fromMillisecondsSinceEpoch(0);
    return videos
        .map((v) => v.modifiedAt)
        .reduce((a, b) => a.isAfter(b) ? a : b);
  }

  String get formattedSize => ScannedVideoEntry.formatBytes(totalSizeBytes);
}

class LocalMediaScanState {
  final bool isScanning;
  final bool permissionDenied;
  final List<MediaFolder> folders;
  final DateTime? lastScannedAt;

  const LocalMediaScanState({
    this.isScanning = false,
    this.permissionDenied = false,
    this.folders = const [],
    this.lastScannedAt,
  });

  List<ScannedVideoEntry> get allVideos =>
      folders.expand((f) => f.videos).toList();
}

/// Real device storage scanner supporting Android media directories, desktop home folders,
/// custom user folders, companion subtitle detection, and persisted progress merging.
class LocalMediaScannerNotifier extends StateNotifier<LocalMediaScanState> {
  final Ref _ref;

  static const Set<String> videoExtensions = {
    'mp4', 'mkv', 'avi', 'mov', 'webm', 'flv', 'ts', 'm2ts', 'mts', 'm4v',
    'wmv', 'asf', '3gp', '3g2', 'mpg', 'mpeg', 'm2v', 'vob', 'ogv', 'rm',
    'rmvb', 'divx', 'xvid', 'f4v', 'mxf', 'dv', 'mod', 'tod', 'dat', 'h264',
  };

  static const Set<String> audioExtensions = {
    'mp3', 'flac', 'aac', 'm4a', 'ogg', 'opus', 'wav', 'wma', 'aiff', 'aif',
    'alac', 'ape', 'wv', 'tta', 'dsf', 'dff', 'ac3', 'eac3', 'dts', 'amr',
    'awb', 'mid', 'midi', 'mka', 'ra', 'mp2',
  };

  static const Set<String> subtitleExtensions = {
    'srt', 'ass', 'ssa', 'vtt', 'webvtt', 'sub', 'sbv', 'ttml', 'dfxp', 'xml',
    'smi', 'sami', 'lrc', 'mpl',
  };

  static bool isAudioPath(String path) {
    final clean = path.split('?').first;
    final dot = clean.lastIndexOf('.');
    if (dot == -1 || dot == clean.length - 1) return false;
    return audioExtensions.contains(clean.substring(dot + 1).toLowerCase());
  }

  LocalMediaScannerNotifier(this._ref) : super(const LocalMediaScanState()) {
    scan();
  }

  Future<void> scan({bool requestPermission = false}) async {
    state = LocalMediaScanState(
      isScanning: true,
      permissionDenied: false,
      folders: state.folders,
      lastScannedAt: state.lastScannedAt,
    );

    if (requestPermission && Platform.isAndroid) {
      final granted = await NativeSystemControls.requestStoragePermissions();
      if (!granted) {
        final fallback = _buildVirtualFolder();
        state = LocalMediaScanState(
          isScanning: false,
          permissionDenied: true,
          folders: fallback.videos.isNotEmpty ? [fallback] : const [],
          lastScannedAt: DateTime.now(),
        );
        return;
      }
    }

    final roots = _candidateRoots();
    final discoveredFolders = <String, List<ScannedVideoEntry>>{};
    final seenPaths = <String>{};

    AppPreferences? prefs;
    try {
      prefs = _ref.read(appPreferencesProvider);
    } catch (_) {}
    final libItems = _ref.read(libraryProvider);
    final libMap = {for (final m in libItems) m.filePathOrUrl: m};

    for (final rootPath in roots) {
      final dir = Directory(rootPath);
      try {
        if (!await dir.exists()) continue;
        await _walkDir(
          dir,
          depth: 0,
          maxDepth: 2,
          discovered: discoveredFolders,
          seenPaths: seenPaths,
          prefs: prefs,
          libMap: libMap,
        );
      } catch (_) {
        // Ignore inaccessible system dirs gracefully
      }
    }

    final folderList = <MediaFolder>[];
    discoveredFolders.forEach((folderPath, entries) {
      entries.sort((a, b) => a.item.title.toLowerCase().compareTo(b.item.title.toLowerCase()));
      final name = folderPath.split(Platform.pathSeparator).where((s) => s.isNotEmpty).lastOrNull ?? folderPath;
      folderList.add(MediaFolder(path: folderPath, name: name, videos: entries));
    });
    folderList.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    // Always include Demo & Recently Opened folder if user has library items
    final virtual = _buildVirtualFolder();
    if (virtual.videos.isNotEmpty) {
      folderList.add(virtual);
    }

    state = LocalMediaScanState(
      isScanning: false,
      permissionDenied: false,
      folders: folderList,
      lastScannedAt: DateTime.now(),
    );
  }

  Future<void> _walkDir(
    Directory dir, {
    required int depth,
    required int maxDepth,
    required Map<String, List<ScannedVideoEntry>> discovered,
    required Set<String> seenPaths,
    required AppPreferences? prefs,
    required Map<String, MediaItem> libMap,
  }) async {
    if (depth > maxDepth) return;
    final subStems = <String>{};
    final filesHere = <File>[];

    List<FileSystemEntity> entities;
    try {
      entities = dir.listSync(followLinks: false);
    } catch (_) {
      return;
    }

    for (final e in entities) {
      final name = e.path.split(Platform.pathSeparator).last;
      if (name.startsWith('.')) continue;
      if (e is File) {
        final dot = name.lastIndexOf('.');
        if (dot > 0) {
          final ext = name.substring(dot + 1).toLowerCase();
          if (subtitleExtensions.contains(ext)) {
            subStems.add(name.substring(0, dot).toLowerCase());
          } else if (videoExtensions.contains(ext) ||
              audioExtensions.contains(ext)) {
            filesHere.add(e);
          }
        }
      } else if (e is Directory && depth < maxDepth) {
        await _walkDir(
          e,
          depth: depth + 1,
          maxDepth: maxDepth,
          discovered: discovered,
          seenPaths: seenPaths,
          prefs: prefs,
          libMap: libMap,
        );
      }
    }

    if (filesHere.isEmpty) return;
    for (final file in filesHere) {
      final path = file.path;
      if (!seenPaths.add(path)) continue;
      FileStat stat;
      try {
        stat = file.statSync();
      } catch (_) {
        continue;
      }
      final fileName = path.split(Platform.pathSeparator).last;
      final dot = fileName.lastIndexOf('.');
      final stem = (dot > 0 ? fileName.substring(0, dot) : fileName).toLowerCase();
      final extLower = (dot > 0 ? fileName.substring(dot + 1) : '').toLowerCase();
      final isAudio = audioExtensions.contains(extLower);
      final ext = extLower.isNotEmpty
          ? extLower.toUpperCase()
          : (isAudio ? 'AUDIO' : 'VIDEO');
      final resumePos = prefs?.getResumePosition(path);
      final existing = libMap[path];
      final hasSub = subStems.contains(stem) ||
          subStems.any((s) => s.startsWith('$stem.'));

      final mediaItem = (existing ??
              MediaItem(
                id: 'local_${path.hashCode.abs()}',
                title: fileName,
                filePathOrUrl: path,
                type: _inferType(fileName),
                durationMs: 0,
                lastPositionMs: resumePos?.inMilliseconds ?? 0,
                videoCodec: ext,
                resolution: isAudio ? 'Audio' : 'Local',
                addedAt: stat.modified,
              ))
          .copyWith(
        lastPositionMs: resumePos != null && resumePos.inMilliseconds > 0
            ? resumePos.inMilliseconds
            : (existing?.lastPositionMs ?? 0),
      );

      discovered.putIfAbsent(dir.path, () => []).add(
            ScannedVideoEntry(
              item: mediaItem,
              sizeBytes: stat.size,
              modifiedAt: stat.modified,
              hasCompanionSubtitle: hasSub,
              folderPath: dir.path,
              isAudioOnly: isAudio,
            ),
          );
    }
  }

  MediaFolder _buildVirtualFolder() {
    final items = _ref.read(libraryProvider);
    final entries = items
        .map(
          (m) => ScannedVideoEntry(
            item: m,
            sizeBytes: 0,
            modifiedAt: m.lastWatchedAt ?? m.addedAt,
            hasCompanionSubtitle: m.filePathOrUrl.contains('BigBuckBunny'),
            folderPath: 'vela://library',
            isAudioOnly: isAudioPath(m.filePathOrUrl),
          ),
        )
        .toList();
    return MediaFolder(
      path: 'vela://library',
      name: 'الوسائط التجريبية والمضافة',
      videos: entries,
      isVirtual: true,
    );
  }

  List<String> _candidateRoots() {
    final custom = _ref.read(appSettingsProvider).customScanFolders;
    if (Platform.isAndroid) {
      return [
        '/storage/emulated/0/Movies',
        '/storage/emulated/0/Download',
        '/storage/emulated/0/DCIM/Camera',
        '/storage/emulated/0/Videos',
        '/storage/emulated/0/Anime',
        '/storage/emulated/0/Music',
        '/storage/emulated/0/Audiobooks',
        '/storage/emulated/0/Podcasts',
        '/storage/emulated/0/Telegram/Telegram Video',
        '/storage/emulated/0/WhatsApp/Media/WhatsApp Video',
        ...custom,
      ];
    }
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '';
    return [
      if (home.isNotEmpty) ...[
        '$home${Platform.pathSeparator}Videos',
        '$home${Platform.pathSeparator}Downloads',
        '$home${Platform.pathSeparator}Movies',
        '$home${Platform.pathSeparator}Music',
      ],
      ...custom,
    ];
  }

  static MediaType _inferType(String title) {
    final lower = title.toLowerCase();
    if (lower.contains('anime') ||
        lower.contains('subsplease') ||
        lower.contains('hi10p')) {
      return MediaType.anime;
    }
    if (RegExp(r's\d{1,2}e\d{1,3}').hasMatch(lower)) return MediaType.tvShow;
    return MediaType.movie;
  }
}

final localMediaFoldersProvider =
    StateNotifierProvider<LocalMediaScannerNotifier, LocalMediaScanState>(
  (ref) => LocalMediaScannerNotifier(ref),
);
