import '../formatting/bidi_and_line_balancer.dart';
import '../formatting/rich_text_parser.dart';
import '../models/unified_subtitle_cue.dart';

/// High-performance parser for SubRip (.srt) subtitle files.
/// Preserves inline tags (`<i>`, `<b>`, `<u>`, `<font color>`), handles Arabic & English
/// speaker prefixes (`[مذيع]:`, `Alice:`), UTF-8 BOM, and malformed timestamps.
class SrtParser {
  static final RegExp _timingRegex = RegExp(
    r'(\d{1,2}):(\d{1,2}):(\d{1,2})[,.](\d{1,4})\s*-->\s*(\d{1,2}):(\d{1,2}):(\d{1,2})[,.](\d{1,4})',
  );

  static final RegExp _speakerRegex = RegExp(
    r'^(?:<v\s+([^>]+)>|\[([^\[\]]{1,24})\]:?\s*|([A-Za-z0-9_\-\u0600-\u06FF ]{2,22}):\s+)(.+)$',
    dotAll: true,
  );

  static final RegExp _nonSpeakerPrefixes = RegExp(
    r'^(?:music|sfx|sound|applause|laughter|note|http|https|chapter|episode|موسيقى|ملاحظة|ضحك|تصفيق|صوت)$',
    caseSensitive: false,
  );

  static final RegExp _alignRegex = RegExp(r'\{\\an([1-9])\}');
  static final RegExp _stripBracketPrefixRegex = RegExp(r'^\[[^\]]+\]:?\s*');
  static final RegExp _stripVoicePrefixRegex = RegExp(r'^<v\s+[^>]+>');
  static final RegExp _htmlOrAssCheck = RegExp(r'[<{\\]');

  /// Parses raw SRT content string into a list of [UnifiedSubtitleCue] preserving file order.
  static List<UnifiedSubtitleCue> parse(String content) {
    if (content.isEmpty) return [];

    var cleaned = content;
    if (cleaned.startsWith('\uFEFF')) {
      cleaned = cleaned.substring(1);
    }

    final normalized = cleaned.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');
    final List<UnifiedSubtitleCue> cues = [];

    int indexCounter = 1;
    int i = 0;
    final int lineCount = lines.length;

    while (i < lineCount) {
      final line = lines[i].trim();
      if (line.isEmpty) {
        i++;
        continue;
      }

      Match? match =
          line.contains('-->') ? _timingRegex.firstMatch(line) : null;
      int timeLineIdx = i;

      if (match == null && i + 1 < lineCount) {
        final nextLine = lines[i + 1].trim();
        if (nextLine.contains('-->')) {
          match = _timingRegex.firstMatch(nextLine);
          if (match != null) {
            timeLineIdx = i + 1;
          }
        }
      }

      if (match == null) {
        i++;
        continue;
      }

      final startMs = _parseTimestamp(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
        _normalizeMillis(match.group(4)!),
      );

      final endMs = _parseTimestamp(
        int.parse(match.group(5)!),
        int.parse(match.group(6)!),
        int.parse(match.group(7)!),
        _normalizeMillis(match.group(8)!),
      );

      int? alignment;
      final textBuffer = StringBuffer();
      int textIdx = timeLineIdx + 1;
      while (textIdx < lineCount && lines[textIdx].trim().isNotEmpty) {
        if (textBuffer.isNotEmpty) textBuffer.write('\n');
        textBuffer.write(lines[textIdx].trim());
        textIdx++;
      }

      final rawText = textBuffer.toString();
      if (rawText.isEmpty) {
        i = textIdx + 1;
        continue;
      }

      final hasMarkup = _htmlOrAssCheck.hasMatch(rawText);
      if (hasMarkup && rawText.contains(r'\an')) {
        final alignMatch = _alignRegex.firstMatch(rawText);
        if (alignMatch != null) {
          alignment = int.tryParse(alignMatch.group(1)!);
        }
      }

      String workingText = rawText;
      String? speaker;

      final plainForSpeaker =
          hasMarkup ? RichTextParser.stripTags(rawText) : rawText;
      if (plainForSpeaker.contains(':') ||
          plainForSpeaker.startsWith('[') ||
          rawText.startsWith('<v ')) {
        final sm = _speakerRegex.firstMatch(plainForSpeaker);
        if (sm != null && !plainForSpeaker.startsWith('http')) {
          final candidate = (sm.group(1) ?? sm.group(2) ?? sm.group(3))?.trim();
          final rest = sm.group(4)?.trim() ?? '';
          if (candidate != null &&
              candidate.isNotEmpty &&
              rest.isNotEmpty &&
              !_nonSpeakerPrefixes.hasMatch(candidate) &&
              !candidate.contains('-->')) {
            speaker = candidate;
            if (rawText.startsWith('[$candidate]')) {
              workingText = rawText
                  .replaceFirst(_stripBracketPrefixRegex, '')
                  .trim();
            } else if (rawText.startsWith('$candidate:')) {
              workingText = rawText.substring(candidate.length + 1).trim();
            } else if (rawText.startsWith('<v ')) {
              workingText = rawText
                  .replaceFirst(_stripVoicePrefixRegex, '')
                  .replaceAll('</v>', '')
                  .trim();
            }
          }
        }
      }

      final cleanText =
          hasMarkup ? RichTextParser.stripTags(workingText) : workingText;
      if (cleanText.isEmpty) {
        i = textIdx + 1;
        continue;
      }

      final hasInlineTags = hasMarkup && workingText != cleanText;

      cues.add(
        UnifiedSubtitleCue(
          id: 'srt_$indexCounter',
          index: indexCounter,
          startMs: startMs,
          endMs: endMs,
          text: cleanText,
          speakerName: speaker,
          rawFormatting: hasInlineTags ? workingText : null,
          alignment: alignment,
          isSfxOrMusic: BidiAndLineBalancer.isSfxOrMusicCue(cleanText),
        ),
      );

      indexCounter++;
      i = textIdx + 1;
    }

    return cues;
  }

  static int _normalizeMillis(String millisStr) {
    if (millisStr.length >= 3) {
      return int.parse(millisStr.substring(0, 3));
    }
    return int.parse(millisStr.padRight(3, '0'));
  }

  static int _parseTimestamp(
      int hours, int minutes, int seconds, int milliseconds) {
    return (hours * 3600000) +
        (minutes * 60000) +
        (seconds * 1000) +
        milliseconds;
  }
}
