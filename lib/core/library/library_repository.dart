import 'package:flutter_riverpod/legacy.dart';

import '../../features/library/domain/models/media_category.dart';
import '../../features/library/domain/models/media_item.dart';
import '../preferences/app_preferences.dart';

/// Persisted local media library repository (recent videos, streams, favorites, resume progress).
class LibraryNotifier extends StateNotifier<List<MediaItem>> {
  final AppPreferences? _prefs;

  LibraryNotifier(this._prefs) : super(_loadInitial(_prefs));

  static List<MediaItem> _loadInitial(AppPreferences? prefs) {
    final saved = prefs?.loadLibraryJson() ?? const [];
    if (saved.isNotEmpty) {
      return saved.map(_fromJson).toList();
    }
    return SampleMediaLibrary.items;
  }

  void addOrPlay({
    required String pathOrUrl,
    required String title,
    MediaType? type,
    int durationMs = 0,
  }) {
    final existingIdx =
        state.indexWhere((m) => m.filePathOrUrl == pathOrUrl);
    final detectedType = type ?? _inferType(title);
    final MediaItem updated;
    if (existingIdx != -1) {
      updated = state[existingIdx].copyWith(lastWatchedAt: DateTime.now());
    } else {
      updated = MediaItem(
        id: 'lib_${DateTime.now().millisecondsSinceEpoch}',
        title: title,
        filePathOrUrl: pathOrUrl,
        type: detectedType,
        durationMs: durationMs,
        addedAt: DateTime.now(),
        lastWatchedAt: DateTime.now(),
        resolution: pathOrUrl.startsWith('http') ? 'Stream' : 'Local',
        videoCodec: pathOrUrl.split('.').last.toUpperCase(),
      );
    }

    final next = [
      updated,
      ...state.where((m) => m.filePathOrUrl != pathOrUrl),
    ];
    state = next;
    _save();
  }

  void updateProgress(String pathOrUrl, int positionMs, int durationMs) {
    if (positionMs <= 0) return;
    final idx = state.indexWhere((m) => m.filePathOrUrl == pathOrUrl);
    if (idx == -1) return;
    final updated = state[idx].copyWith(
      lastPositionMs: positionMs,
      durationMs: durationMs > 0 ? durationMs : state[idx].durationMs,
      lastWatchedAt: DateTime.now(),
    );
    final next = List<MediaItem>.from(state);
    next[idx] = updated;
    state = next;
    _save();
  }

  void toggleFavorite(String id) {
    state = [
      for (final item in state)
        if (item.id == id)
          item.copyWith(isFavorite: !item.isFavorite)
        else
          item,
    ];
    _save();
  }

  void toggleFavoriteItem(MediaItem item) {
    final idx = state.indexWhere(
      (m) => m.filePathOrUrl == item.filePathOrUrl || m.id == item.id,
    );
    if (idx != -1) {
      final next = List<MediaItem>.from(state);
      next[idx] = next[idx].copyWith(isFavorite: !next[idx].isFavorite);
      state = next;
    } else {
      state = [item.copyWith(isFavorite: true), ...state];
    }
    _save();
  }

  void replaceAllFromJson(List<Map<String, dynamic>> rawItems) {
    if (rawItems.isEmpty) return;
    state = rawItems.map(_fromJson).toList();
    _save();
  }

  void removeItem(String id) {
    state = state.where((item) => item.id != id).toList();
    _save();
  }

  void clearAll() {
    state = const [];
    _save();
  }

  void restoreDemoItems() {
    state = SampleMediaLibrary.items;
    _save();
  }

  void _save() {
    _prefs?.saveLibraryJson(state.map(_toJson).toList());
  }

  static MediaType _inferType(String title) {
    final lower = title.toLowerCase();
    if (lower.contains('anime') ||
        lower.contains('subsplease') ||
        lower.contains('hi10p')) {
      return MediaType.anime;
    }
    if (RegExp(r's\d{1,2}e\d{1,3}').hasMatch(lower)) return MediaType.tvShow;
    if (lower.endsWith('.mp3') ||
        lower.endsWith('.flac') ||
        lower.endsWith('.wav') ||
        lower.endsWith('.m4a')) {
      return MediaType.music;
    }
    return MediaType.movie;
  }

  static Map<String, dynamic> _toJson(MediaItem m) => {
        'id': m.id,
        'title': m.title,
        'filePathOrUrl': m.filePathOrUrl,
        'type': m.type.name,
        'durationMs': m.durationMs,
        'lastPositionMs': m.lastPositionMs,
        'posterPath': m.posterPath,
        'backdropPath': m.backdropPath,
        'seriesName': m.seriesName,
        'seasonNumber': m.seasonNumber,
        'episodeNumber': m.episodeNumber,
        'videoCodec': m.videoCodec,
        'resolution': m.resolution,
        'fps': m.fps,
        'isHdr': m.isHdr,
        'is10Bit': m.is10Bit,
        'isFavorite': m.isFavorite,
        'addedAt': m.addedAt.toIso8601String(),
        'lastWatchedAt': m.lastWatchedAt?.toIso8601String(),
      };

  static MediaItem _fromJson(Map<String, dynamic> j) => MediaItem(
        id: j['id'] as String? ?? 'item',
        title: j['title'] as String? ?? 'فيديو',
        filePathOrUrl: j['filePathOrUrl'] as String? ?? '',
        type: MediaType.values.firstWhere(
          (e) => e.name == j['type'],
          orElse: () => MediaType.movie,
        ),
        durationMs: (j['durationMs'] as num?)?.toInt() ?? 0,
        lastPositionMs: (j['lastPositionMs'] as num?)?.toInt() ?? 0,
        posterPath: j['posterPath'] as String?,
        backdropPath: j['backdropPath'] as String?,
        seriesName: j['seriesName'] as String?,
        seasonNumber: (j['seasonNumber'] as num?)?.toInt(),
        episodeNumber: (j['episodeNumber'] as num?)?.toInt(),
        videoCodec: j['videoCodec'] as String? ?? 'Video',
        resolution: j['resolution'] as String? ?? 'HD',
        fps: (j['fps'] as num?)?.toDouble() ?? 24.0,
        isHdr: j['isHdr'] as bool? ?? false,
        is10Bit: j['is10Bit'] as bool? ?? false,
        isFavorite: j['isFavorite'] as bool? ?? false,
        addedAt: DateTime.tryParse(j['addedAt'] as String? ?? '') ??
            DateTime.now(),
        lastWatchedAt: DateTime.tryParse(j['lastWatchedAt'] as String? ?? ''),
      );
}

final libraryProvider =
    StateNotifierProvider<LibraryNotifier, List<MediaItem>>((ref) {
  AppPreferences? prefs;
  try {
    prefs = ref.watch(appPreferencesProvider);
  } catch (_) {}
  return LibraryNotifier(prefs);
});
