import 'dart:convert';

import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../preferences/app_preferences.dart';

class MediaPlaylist {
  final String id;
  final String name;
  final List<String> mediaPaths;
  final DateTime createdAt;

  const MediaPlaylist({
    required this.id,
    required this.name,
    this.mediaPaths = const [],
    required this.createdAt,
  });

  MediaPlaylist copyWith({String? name, List<String>? mediaPaths}) =>
      MediaPlaylist(
        id: id,
        name: name ?? this.name,
        mediaPaths: mediaPaths ?? this.mediaPaths,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'mediaPaths': mediaPaths,
        'createdAt': createdAt.toIso8601String(),
      };

  factory MediaPlaylist.fromJson(Map<String, dynamic> j) => MediaPlaylist(
        id: j['id'] as String? ?? 'pl',
        name: j['name'] as String? ?? 'قائمة تشغيل',
        mediaPaths: (j['mediaPaths'] is List)
            ? (j['mediaPaths'] as List).whereType<String>().toList()
            : const [],
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ??
            DateTime.now(),
      );
}

class PlaylistNotifier extends StateNotifier<List<MediaPlaylist>> {
  static const _storageKey = 'vela_playlists_v1';
  final SharedPreferences? _prefs;

  PlaylistNotifier(this._prefs) : super(_load(_prefs));

  static List<MediaPlaylist> _load(SharedPreferences? prefs) {
    final raw = prefs?.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(MediaPlaylist.fromJson)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<void> _save() async {
    await _prefs?.setString(
      _storageKey,
      jsonEncode(state.map((p) => p.toJson()).toList()),
    );
  }

  void create(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return;
    state = [
      MediaPlaylist(
        id: 'pl_${DateTime.now().millisecondsSinceEpoch}',
        name: clean,
        createdAt: DateTime.now(),
      ),
      ...state,
    ];
    _save();
  }

  void delete(String id) {
    state = state.where((p) => p.id != id).toList();
    _save();
  }

  void addItem(String playlistId, String mediaPath) {
    state = [
      for (final p in state)
        if (p.id == playlistId && !p.mediaPaths.contains(mediaPath))
          p.copyWith(mediaPaths: [...p.mediaPaths, mediaPath])
        else
          p,
    ];
    _save();
  }

  void removeItem(String playlistId, String mediaPath) {
    state = [
      for (final p in state)
        if (p.id == playlistId)
          p.copyWith(
            mediaPaths: p.mediaPaths.where((m) => m != mediaPath).toList(),
          )
        else
          p,
    ];
    _save();
  }

  void replaceAll(List<MediaPlaylist> playlists) {
    state = playlists;
    _save();
  }
}

final playlistsProvider =
    StateNotifierProvider<PlaylistNotifier, List<MediaPlaylist>>((ref) {
  SharedPreferences? prefs;
  try {
    prefs = ref.watch(sharedPreferencesProvider);
  } catch (_) {}
  return PlaylistNotifier(prefs);
});
