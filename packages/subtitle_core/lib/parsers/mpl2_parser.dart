import '../models/unified_subtitle_cue.dart';

/// Pure-Dart parser for MPL2 (.mpl) subtitles:
/// `[startDecisec][endDecisec]line1|line2` (1 unit = 100ms, `/` prefix = italic).
class Mpl2Parser {
  static final RegExp _linePattern = RegExp(r'^\s*\[(\d+)\]\s*\[(\d+)\]\s*(.+)$');

  static List<UnifiedSubtitleCue> parse(String content) {
    final normalized = content
        .replaceFirst('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');

    final cues = <UnifiedSubtitleCue>[];
    for (final line in normalized.split('\n')) {
      final m = _linePattern.firstMatch(line);
      if (m == null) continue;
      final startMs = int.parse(m.group(1)!) * 100;
      final endMs = int.parse(m.group(2)!) * 100;
      if (endMs <= startMs) continue;

      final segments = m.group(3)!.split('|').map((seg) {
        final trimmed = seg.trim();
        return trimmed.startsWith('/') ? '<i>${trimmed.substring(1)}</i>' : trimmed;
      }).where((s) => s.isNotEmpty).toList();
      if (segments.isEmpty) continue;

      final rawFormatting = segments.join('\n');
      final plainText = rawFormatting.replaceAll(RegExp(r'</?i>'), '').trim();
      if (plainText.isEmpty) continue;

      final idx = cues.length + 1;
      cues.add(
        UnifiedSubtitleCue(
          id: 'mpl2_$idx',
          index: idx,
          startMs: startMs,
          endMs: endMs,
          text: plainText,
          rawFormatting: rawFormatting != plainText ? rawFormatting : null,
        ),
      );
    }

    return cues;
  }
}
