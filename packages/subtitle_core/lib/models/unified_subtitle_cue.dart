import 'dart:convert';

/// Represents a single subtitle cue inside Vela's Unified Subtitle Model.
/// All formats (SRT, ASS, SSA, VTT, SUB/MicroDVD, TTML) normalize into this representation.
class UnifiedSubtitleCue {
  final String id;
  final int index;
  final int startMs;
  final int endMs;
  final String text;
  final String? originalText;
  final String? speakerId;
  final String? speakerName;
  final String? characterId;
  final String? characterColorHex;
  final String styleKey;
  final double confidenceScore;
  final String? rawFormatting;

  /// Optional ASS/VTT alignment numpad position (1..9, e.g. 2=bottom-center, 8=top-center).
  final int? alignment;

  /// Optional explicit style primary color extracted from ASS [V4+ Styles] or inline tags.
  final String? styleColorHex;

  /// Whether this cue is purely sound effects / music (SDH).
  final bool isSfxOrMusic;

  const UnifiedSubtitleCue({
    required this.id,
    required this.index,
    required this.startMs,
    required this.endMs,
    required this.text,
    this.originalText,
    this.speakerId,
    this.speakerName,
    this.characterId,
    this.characterColorHex,
    this.styleKey = 'default',
    this.confidenceScore = 1.0,
    this.rawFormatting,
    this.alignment,
    this.styleColorHex,
    this.isSfxOrMusic = false,
  });

  int get durationMs => endMs - startMs;

  Duration get startTime => Duration(milliseconds: startMs < 0 ? 0 : startMs);
  Duration get endTime => Duration(milliseconds: endMs < 0 ? 0 : endMs);

  /// Characters per second (CPS) reading speed
  double get readingSpeedCps {
    final durSec = durationMs / 1000.0;
    if (durSec <= 0.0) return 0.0;
    return text.replaceAll('\n', ' ').trim().length / durSec;
  }

  /// Check if the cue is active at a specific player position in milliseconds
  bool isActiveAt(int positionMs) =>
      positionMs >= startMs && positionMs <= endMs;

  /// Returns a shifted copy clamped at 0ms.
  UnifiedSubtitleCue withOffsetMs(int deltaMs) {
    final nextStart = (startMs + deltaMs).clamp(0, 0x7FFFFFFF);
    final nextEnd = (endMs + deltaMs).clamp(nextStart + 100, 0x7FFFFFFF);
    return copyWith(startMs: nextStart, endMs: nextEnd);
  }

  UnifiedSubtitleCue copyWith({
    String? id,
    int? index,
    int? startMs,
    int? endMs,
    String? text,
    String? originalText,
    bool clearOriginalText = false,
    String? speakerId,
    String? speakerName,
    bool clearSpeakerName = false,
    String? characterId,
    String? characterColorHex,
    bool clearCharacterColor = false,
    String? styleKey,
    double? confidenceScore,
    String? rawFormatting,
    bool clearRawFormatting = false,
    int? alignment,
    String? styleColorHex,
    bool? isSfxOrMusic,
  }) {
    return UnifiedSubtitleCue(
      id: id ?? this.id,
      index: index ?? this.index,
      startMs: startMs ?? this.startMs,
      endMs: endMs ?? this.endMs,
      text: text ?? this.text,
      originalText:
          clearOriginalText ? null : (originalText ?? this.originalText),
      speakerId: speakerId ?? this.speakerId,
      speakerName: clearSpeakerName ? null : (speakerName ?? this.speakerName),
      characterId: characterId ?? this.characterId,
      characterColorHex: clearCharacterColor
          ? null
          : (characterColorHex ?? this.characterColorHex),
      styleKey: styleKey ?? this.styleKey,
      confidenceScore: confidenceScore ?? this.confidenceScore,
      rawFormatting:
          clearRawFormatting ? null : (rawFormatting ?? this.rawFormatting),
      alignment: alignment ?? this.alignment,
      styleColorHex: styleColorHex ?? this.styleColorHex,
      isSfxOrMusic: isSfxOrMusic ?? this.isSfxOrMusic,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'index': index,
        'startMs': startMs,
        'endMs': endMs,
        'durationMs': durationMs,
        'text': text,
        'originalText': originalText,
        'speakerId': speakerId,
        'speakerName': speakerName,
        'characterId': characterId,
        'characterColorHex': characterColorHex,
        'styleKey': styleKey,
        'readingSpeedCps': readingSpeedCps,
        'confidenceScore': confidenceScore,
        'rawFormatting': rawFormatting,
        'alignment': alignment,
        'styleColorHex': styleColorHex,
        'isSfxOrMusic': isSfxOrMusic,
      };

  factory UnifiedSubtitleCue.fromJson(Map<String, dynamic> json) {
    return UnifiedSubtitleCue(
      id: json['id'] as String? ?? 'cue_${json['index'] ?? 0}',
      index: (json['index'] as num?)?.toInt() ?? 0,
      startMs: (json['startMs'] as num?)?.toInt() ?? 0,
      endMs: (json['endMs'] as num?)?.toInt() ?? 1000,
      text: json['text'] as String? ?? '',
      originalText: json['originalText'] as String?,
      speakerId: json['speakerId'] as String?,
      speakerName: json['speakerName'] as String?,
      characterId: json['characterId'] as String?,
      characterColorHex: json['characterColorHex'] as String?,
      styleKey: json['styleKey'] as String? ?? 'default',
      confidenceScore: (json['confidenceScore'] as num?)?.toDouble() ?? 1.0,
      rawFormatting: json['rawFormatting'] as String?,
      alignment: (json['alignment'] as num?)?.toInt(),
      styleColorHex: json['styleColorHex'] as String?,
      isSfxOrMusic: json['isSfxOrMusic'] as bool? ?? false,
    );
  }

  String toJsonString() => jsonEncode(toJson());
}
