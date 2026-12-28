import '../models/unified_subtitle_cue.dart';

/// Pure-Dart parser for synced LRC lyrics/subtitles:
/// Supports `[mm:ss.xx]`, `[mm:ss.xxx]`, multi-timestamp lines `[00:12.00][01:02.50]Line`,
/// `[offset:+/-ms]` metadata, and enhanced inline word timestamps `<mm:ss.xx>`.
class LrcParser {
  static final RegExp _lineTimestamp = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
  static final RegExp _offsetTag = RegExp(r'^\s*\[offset\s*:\s*([+-]?\d+)\s*\]\s*$', caseSensitive: false);
  static final RegExp _wordTimestamp = RegExp(r'<\d{1,3}:\d{2}(?:[.:]\d{1,3})?>');

  static List<UnifiedSubtitleCue> parse(String content) {
    final normalized = content
        .replaceFirst('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');

    int globalOffsetMs = 0;
    final rawEntries = <({int startMs, String text})>[];

    for (final line in normalized.split('\n')) {
      final offsetMatch = _offsetTag.firstMatch(line);
      if (offsetMatch != null) {
        globalOffsetMs = int.tryParse(offsetMatch.group(1)!) ?? 0;
        continue;
      }

      final tsMatches = _lineTimestamp.allMatches(line).toList();
      if (tsMatches.isEmpty) continue;

      final stripped = line
          .replaceAll(_lineTimestamp, '')
          .replaceAll(_wordTimestamp, '')
          .trim();
      if (stripped.isEmpty) continue;

      for (final m in tsMatches) {
        final mins = int.parse(m.group(1)!);
        final secs = int.parse(m.group(2)!);
        final frac = m.group(3) ?? '0';
        final ms = int.parse(frac.padRight(3, '0').substring(0, 3));
        final startMs = (mins * 60000 + secs * 1000 + ms + globalOffsetMs).clamp(0, 0x7FFFFFFF);
        rawEntries.add((startMs: startMs, text: stripped));
      }
    }

    rawEntries.sort((a, b) => a.startMs.compareTo(b.startMs));

    final cues = <UnifiedSubtitleCue>[];
    for (int i = 0; i < rawEntries.length; i++) {
      final cur = rawEntries[i];
      int endMs = cur.startMs + 4500;
      if (i + 1 < rawEntries.length && rawEntries[i + 1].startMs > cur.startMs) {
        final delta = rawEntries[i + 1].startMs - cur.startMs;
        endMs = cur.startMs + (delta > 6000 ? 6000 : delta);
      }
      final idx = cues.length + 1;
      cues.add(
        UnifiedSubtitleCue(
          id: 'lrc_$idx',
          index: idx,
          startMs: cur.startMs,
          endMs: endMs,
          text: cur.text,
          isSfxOrMusic: true,
        ),
      );
    }

    return cues;
  }
}
