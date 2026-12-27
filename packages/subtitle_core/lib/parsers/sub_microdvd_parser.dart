import '../formatting/bidi_and_line_balancer.dart';
import '../models/unified_subtitle_cue.dart';

/// Parser for MicroDVD (.sub) frame-based subtitle files: `{startFrame}{endFrame}Line1|Line2`.
class MicroDvdSubParser {
  static final RegExp _lineRegex = RegExp(r'^\{(\d+)\}\{(\d+)\}(.+)$');

  static List<UnifiedSubtitleCue> parse(
    String content, {
    double fps = 23.976,
  }) {
    if (content.isEmpty) return [];

    var effectiveFps = fps;
    final lines = content
        .replaceAll('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');

    final cues = <UnifiedSubtitleCue>[];
    int idx = 1;

    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final m = _lineRegex.firstMatch(line);
      if (m == null) continue;

      final startFrame = int.tryParse(m.group(1)!) ?? 0;
      final endFrame = int.tryParse(m.group(2)!) ?? 0;
      var text = m.group(3)!.replaceAll('|', '\n').trim();

      // MicroDVD framerate directive `{1}{1}25.000`
      if (startFrame == 1 && endFrame == 1) {
        final fpsHint = double.tryParse(text);
        if (fpsHint != null && fpsHint >= 10 && fpsHint <= 120) {
          effectiveFps = fpsHint;
          continue;
        }
      }

      // Clean MicroDVD control tags like {y:i} {c:$0000FF}
      final cleanText = text.replaceAll(RegExp(r'\{[^}]*\}'), '').trim();
      if (cleanText.isEmpty) continue;

      final startMs = ((startFrame / effectiveFps) * 1000).round();
      final endMs = ((endFrame / effectiveFps) * 1000).round();

      cues.add(
        UnifiedSubtitleCue(
          id: 'sub_$idx',
          index: idx,
          startMs: startMs,
          endMs: endMs > startMs ? endMs : startMs + 1000,
          text: cleanText,
          rawFormatting: text != cleanText ? text : null,
          isSfxOrMusic: BidiAndLineBalancer.isSfxOrMusicCue(cleanText),
        ),
      );
      idx++;
    }

    return cues;
  }
}
