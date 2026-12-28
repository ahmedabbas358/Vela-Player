import '../models/unified_subtitle_cue.dart';

/// Pure-Dart parser for classic SAMI (.smi / .sami) HTML-like subtitles:
/// `<SYNC Start=1200><P Class=ARCC>Line 1<br>Line 2`
class SamiParser {
  static final RegExp _syncTag = RegExp(
    r'<SYNC\b[^>]*\bStart\s*=\s*"?(\d+)"?[^>]*>',
    caseSensitive: false,
  );
  static final RegExp _brTag = RegExp(r'<br\s*/?>', caseSensitive: false);
  static final RegExp _anyTag = RegExp(r'<[^>]+>');

  static List<UnifiedSubtitleCue> parse(String content) {
    final normalized = content.replaceFirst('\uFEFF', '');
    final matches = _syncTag.allMatches(normalized).toList();
    if (matches.isEmpty) return const [];

    final blocks = <({int startMs, String text})>[];
    for (int i = 0; i < matches.length; i++) {
      final startMs = int.tryParse(matches[i].group(1)!) ?? 0;
      final bodyStart = matches[i].end;
      final bodyEnd = i + 1 < matches.length ? matches[i + 1].start : normalized.length;
      final raw = normalized.substring(bodyStart, bodyEnd);

      final text = _decodeHtmlEntities(
        raw
            .replaceAll(_brTag, '\n')
            .replaceAll(_anyTag, '')
            .replaceAll('\r\n', '\n')
            .replaceAll('\r', '\n'),
      )
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .join('\n')
          .trim();

      blocks.add((startMs: startMs, text: text));
    }

    final cues = <UnifiedSubtitleCue>[];
    for (int i = 0; i < blocks.length; i++) {
      final block = blocks[i];
      if (block.text.isEmpty) continue; // `&nbsp;` clear marker
      final nextStart = i + 1 < blocks.length ? blocks[i + 1].startMs : block.startMs + 4000;
      final endMs = nextStart > block.startMs ? nextStart : block.startMs + 2500;
      final idx = cues.length + 1;
      cues.add(
        UnifiedSubtitleCue(
          id: 'sami_$idx',
          index: idx,
          startMs: block.startMs,
          endMs: endMs,
          text: block.text,
          isSfxOrMusic: block.text.startsWith('[') && block.text.endsWith(']'),
        ),
      );
    }

    return cues;
  }

  static String _decodeHtmlEntities(String input) {
    return input
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'");
  }
}
