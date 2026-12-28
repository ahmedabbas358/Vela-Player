import '../models/unified_subtitle_cue.dart';

/// Pure-Dart parser for YouTube / SubViewer (.sbv) subtitles:
/// `0:00:01.250,0:00:04.500\nLine 1\nLine 2`
class SbvParser {
  static final RegExp _timingLine = RegExp(
    r'^\s*(\d{1,2}):(\d{2}):(\d{2})[.,](\d{1,3})\s*,\s*(\d{1,2}):(\d{2}):(\d{2})[.,](\d{1,3})\s*$',
  );
  static final RegExp _speakerPrefix = RegExp(r'^([^:\n]{1,28}):\s+(.+)$', dotAll: true);
  static final RegExp _sfxOnly = RegExp(r'^[\[\(♪♫♫].*[\]\)♪♫♫]$', dotAll: true);

  static List<UnifiedSubtitleCue> parse(String content) {
    final normalized = content
        .replaceFirst('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final lines = normalized.split('\n');
    final cues = <UnifiedSubtitleCue>[];

    int i = 0;
    while (i < lines.length) {
      final match = _timingLine.firstMatch(lines[i]);
      if (match == null) {
        i++;
        continue;
      }

      final startMs = _toMs(match.group(1)!, match.group(2)!, match.group(3)!, match.group(4)!);
      final endMs = _toMs(match.group(5)!, match.group(6)!, match.group(7)!, match.group(8)!);
      i++;

      final bodyLines = <String>[];
      while (i < lines.length && lines[i].trim().isNotEmpty && !_timingLine.hasMatch(lines[i])) {
        bodyLines.add(lines[i].replaceAll('[br]', '\n').trim());
        i++;
      }

      final rawText = bodyLines.join('\n').trim();
      if (rawText.isEmpty || endMs <= startMs) continue;

      String? speaker;
      String cleanText = rawText;
      final spMatch = _speakerPrefix.firstMatch(rawText);
      if (spMatch != null && !spMatch.group(1)!.contains(' ')) {
        speaker = spMatch.group(1)!.trim();
        cleanText = spMatch.group(2)!.trim();
      }

      final idx = cues.length + 1;
      cues.add(
        UnifiedSubtitleCue(
          id: 'sbv_$idx',
          index: idx,
          startMs: startMs,
          endMs: endMs,
          text: cleanText,
          speakerName: speaker,
          isSfxOrMusic: _sfxOnly.hasMatch(cleanText.trim()),
        ),
      );
    }

    return cues;
  }

  static int _toMs(String h, String m, String s, String frac) {
    final padded = frac.padRight(3, '0').substring(0, 3);
    return int.parse(h) * 3600000 +
        int.parse(m) * 60000 +
        int.parse(s) * 1000 +
        int.parse(padded);
  }
}
