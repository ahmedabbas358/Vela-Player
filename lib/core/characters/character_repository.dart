import 'dart:convert';

import 'package:ai/ai.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../preferences/app_preferences.dart';

/// Persistent repository for AI Character Visual Identities & Custom Style Profiles.
/// Supports anime & live-action characters, cross-episode reuse, aliases, merge, split,
/// lock/unlock, and JSON pack import/export.
class CharacterRepositoryNotifier extends StateNotifier<List<CharacterProfile>> {
  static const _storageKey = 'vela_character_profiles_v1';
  final SharedPreferences? _prefs;

  CharacterRepositoryNotifier(this._prefs) : super(_load(_prefs));

  static List<CharacterProfile> _load(SharedPreferences? prefs) {
    final raw = prefs?.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(CharacterProfile.fromJson)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<void> _save() async {
    final prefs = _prefs;
    if (prefs == null) return;
    final encoded = jsonEncode(state.map((c) => c.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
  }

  /// Find character profile matching [speakerName] (primary name or any alias).
  CharacterProfile? findBySpeaker(String? speakerName, {String? mediaKey}) {
    if (speakerName == null || speakerName.trim().isEmpty) return null;
    // Prefer exact media-scoped match first
    if (mediaKey != null && mediaKey.isNotEmpty) {
      for (final c in state) {
        if (c.mediaKey == mediaKey && c.matchesSpeaker(speakerName)) {
          return c;
        }
      }
    }
    for (final c in state) {
      if (c.matchesSpeaker(speakerName)) return c;
    }
    return null;
  }

  void upsert(CharacterProfile profile) {
    final stamped = profile.copyWith(updatedAt: DateTime.now());
    final idx = state.indexWhere((c) => c.characterId == stamped.characterId);
    if (idx == -1) {
      state = [stamped, ...state];
    } else {
      final next = List<CharacterProfile>.from(state);
      next[idx] = stamped;
      state = next;
    }
    _save();
  }

  void delete(String characterId) {
    state = state.where((c) => c.characterId != characterId).toList();
    _save();
  }

  void toggleLock(String characterId) {
    state = [
      for (final c in state)
        if (c.characterId == characterId)
          c.copyWith(isLocked: !c.isLocked, updatedAt: DateTime.now())
        else
          c,
    ];
    _save();
  }

  /// Recalculates `assignedSubtitleColorHex` using current color strategy & ReadabilityGuard.
  void updateColorStrategy({
    required String characterId,
    required CharacterColorStrategy strategy,
    double? eyeBlendWeight,
    String? customColorHex,
  }) {
    state = [
      for (final c in state)
        if (c.characterId == characterId)
          _recomputeColor(
            c.copyWith(
              colorStrategy: strategy,
              eyeBlendWeight: eyeBlendWeight ?? c.eyeBlendWeight,
              assignedSubtitleColorHex:
                  customColorHex ?? c.assignedSubtitleColorHex,
              updatedAt: DateTime.now(),
            ),
            customColorHex: customColorHex,
          )
        else
          c,
    ];
    _save();
  }

  CharacterProfile _recomputeColor(
    CharacterProfile profile, {
    String? customColorHex,
  }) {
    final rawArgb = CharacterColorExtractor.resolveStrategyColor(
      strategy: profile.colorStrategy,
      hairColorHex: profile.hairColorHex,
      eyeColorHex: profile.eyeColorHex,
      clothingColorHex: profile.clothingColorHex,
      customColorHex: customColorHex ?? profile.assignedSubtitleColorHex,
      eyeBlendWeight: profile.eyeBlendWeight,
    );
    final guarded = ReadabilityGuard.enforceReadability(
      candidateColorArgb: rawArgb,
    );
    return profile.copyWith(assignedSubtitleColorHex: guarded.primaryColorHex);
  }

  /// Merge [sourceId] into [targetId], preserving unique aliases and keeping target's visual identity.
  void mergeProfiles({required String targetId, required String sourceId}) {
    if (targetId == sourceId) return;
    final targetIdx = state.indexWhere((c) => c.characterId == targetId);
    final sourceIdx = state.indexWhere((c) => c.characterId == sourceId);
    if (targetIdx == -1 || sourceIdx == -1) return;

    final target = state[targetIdx];
    final source = state[sourceIdx];
    final mergedAliases = <String>{
      ...target.aliases,
      source.name,
      ...source.aliases,
    }..removeWhere((a) => a.trim().toLowerCase() == target.name.trim().toLowerCase());

    final merged = target.copyWith(
      aliases: mergedAliases.toList(),
      hairColorHex: target.hairColorHex ?? source.hairColorHex,
      eyeColorHex: target.eyeColorHex ?? source.eyeColorHex,
      secondaryEyeColorHex:
          target.secondaryEyeColorHex ?? source.secondaryEyeColorHex,
      clothingColorHex: target.clothingColorHex ?? source.clothingColorHex,
      referenceAvatarBase64:
          target.referenceAvatarBase64 ?? source.referenceAvatarBase64,
      updatedAt: DateTime.now(),
    );

    state = [
      for (final c in state)
        if (c.characterId == targetId)
          merged
        else if (c.characterId != sourceId)
          c,
    ];
    _save();
  }

  /// Split an alias out of an existing character into its own independent CharacterProfile.
  void splitAlias({required String characterId, required String alias}) {
    final idx = state.indexWhere((c) => c.characterId == characterId);
    if (idx == -1) return;
    final original = state[idx];
    final remaining = original.aliases
        .where((a) => a.trim().toLowerCase() != alias.trim().toLowerCase())
        .toList();
    final updatedOriginal = original.copyWith(
      aliases: remaining,
      updatedAt: DateTime.now(),
    );
    final splitChild = CharacterProfile(
      characterId: 'char_${DateTime.now().millisecondsSinceEpoch}',
      name: alias.trim(),
      mediaKey: original.mediaKey,
      hairColorHex: original.hairColorHex,
      eyeColorHex: original.eyeColorHex,
      clothingColorHex: original.clothingColorHex,
      colorStrategy: CharacterColorStrategy.adaptiveContrast,
      assignedSubtitleColorHex: original.assignedSubtitleColorHex,
      confidence: 0.7,
      updatedAt: DateTime.now(),
    );
    state = [
      splitChild,
      for (final c in state)
        if (c.characterId == characterId) updatedOriginal else c,
    ];
    _save();
  }

  /// Ensure basic profile stubs exist for newly discovered subtitle speaker names.
  void ensureStubsForSpeakers(List<String> speakers, {String? mediaKey}) {
    const palette = [
      '#38BDF8',
      '#FBBF24',
      '#4ADE80',
      '#F472B6',
      '#A78BFA',
      '#FB923C',
      '#2DD4BF',
      '#F87171',
    ];
    final additions = <CharacterProfile>[];
    int colorIdx = state.length;
    for (final sp in speakers) {
      final clean = sp.trim();
      if (clean.isEmpty) continue;
      if (findBySpeaker(clean, mediaKey: mediaKey) != null) continue;
      final hex = palette[colorIdx % palette.length];
      additions.add(
        CharacterProfile(
          characterId:
              'spk_${clean.hashCode.abs()}_${DateTime.now().microsecondsSinceEpoch}',
          name: clean,
          mediaKey: mediaKey,
          assignedSubtitleColorHex: hex,
          colorStrategy: CharacterColorStrategy.custom,
          confidence: 0.65,
          updatedAt: DateTime.now(),
        ),
      );
      colorIdx++;
    }
    if (additions.isNotEmpty) {
      state = [...additions, ...state];
      _save();
    }
  }

  String exportPackJson() {
    return const JsonEncoder.withIndent('  ').convert({
      'format': 'vela_character_pack',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'characters': state.map((c) => c.toJson()).toList(),
    });
  }

  int importPackJson(String rawJson) {
    final decoded = jsonDecode(rawJson);
    final List<dynamic> list;
    if (decoded is Map && decoded['characters'] is List) {
      list = decoded['characters'] as List;
    } else if (decoded is List) {
      list = decoded;
    } else {
      throw const FormatException('ملف حزمة الشخصيات غير صالح');
    }

    int imported = 0;
    final current = List<CharacterProfile>.from(state);
    for (final item in list) {
      if (item is! Map<String, dynamic>) continue;
      final profile = CharacterProfile.fromJson(item);
      final existingIdx =
          current.indexWhere((c) => c.characterId == profile.characterId);
      if (existingIdx == -1) {
        current.insert(0, profile);
      } else if (!current[existingIdx].isLocked) {
        current[existingIdx] = profile;
      }
      imported++;
    }
    state = current;
    _save();
    return imported;
  }

  void replaceAll(List<CharacterProfile> profiles) {
    state = profiles;
    _save();
  }
}

final characterRepositoryProvider =
    StateNotifierProvider<CharacterRepositoryNotifier, List<CharacterProfile>>(
  (ref) {
    SharedPreferences? prefs;
    try {
      prefs = ref.watch(sharedPreferencesProvider);
    } catch (_) {}
    return CharacterRepositoryNotifier(prefs);
  },
);
