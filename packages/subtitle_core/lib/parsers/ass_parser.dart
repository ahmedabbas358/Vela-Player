import '../formatting/bidi_and_line_balancer.dart';
import '../formatting/rich_text_parser.dart';
import '../models/unified_subtitle_cue.dart';

/// High-performance parser for Advanced SubStation Alpha (.ass / .ssa) subtitle files.
/// Extracts `[V4+ Styles]` primary colors & alignments, character names, and preserves
/// inline styling tags (`{\i1}`, `{\b1}`, `{\c&H...&}`, `{\an8}`).
class AssParser {
  /// Parses raw ASS/SSA content into a chronologically sorted list of [UnifiedSubtitleCue].
  static List<UnifiedSubtitleCue> parse(String content) {
    if (content.isEmpty) return [];

    var cleaned = content;
    if (cleaned.startsWith('\uFEFF')) {
      cleaned = cleaned.substring(1);
    }

    final lines =
        cleaned.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    final List<UnifiedSubtitleCue> cues = [];

    String section = '';
    List<String> formatFields = [];
    List<String> styleFields = [];
    final Map<String, String> stylePrimaryColors = {};
    final Map<String, int> styleAlignments = {};
    int indexCounter = 1;

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith(';')) continue;

      if (line.startsWith('[') && line.endsWith(']')) {
        section = line.toLowerCase();
        formatFields = [];
        continue;
      }

      if (section == '[v4+ styles]' || section == '[v4 styles]') {
        if (line.startsWith('Format:')) {
          styleFields = line
              .substring('Format:'.length)
              .split(',')
              .map((f) => f.trim().toLowerCase())
              .toList();
        } else if (line.startsWith('Style:')) {
          final fields = styleFields.isNotEmpty
              ? styleFields
              : [
                  'name',
                  'fontname',
                  'fontsize',
                  'primarycolour',
                ];
          final parts = line
              .substring('Style:'.length)
              .split(',')
              .map((p) => p.trim())
              .toList();
          final nameIdx = fields.indexOf('name');
          final colorIdx = fields.indexOf('primarycolour');
          final alignIdx = fields.indexOf('alignment');
          if (nameIdx != -1 && nameIdx < parts.length) {
            final sName = parts[nameIdx].toLowerCase();
            if (colorIdx != -1 && colorIdx < parts.length) {
              final argb = RichTextParser.parseAssColorHex(parts[colorIdx]);
              if (argb != null) {
                final rgbHex = (argb & 0x00FFFFFF)
                    .toRadixString(16)
                    .padLeft(6, '0')
                    .toUpperCase();
                stylePrimaryColors[sName] = '#$rgbHex';
              }
            }
            if (alignIdx != -1 && alignIdx < parts.length) {
              final align = int.tryParse(parts[alignIdx]);
              if (align != null && align >= 1 && align <= 9) {
                styleAlignments[sName] = align;
              }
            }
          }
        }
        continue;
      }

      if (section != '[events]') continue;

      if (line.startsWith('Format:')) {
        final formatStr = line.substring('Format:'.length).trim();
        formatFields =
            formatStr.split(',').map((f) => f.trim().toLowerCase()).toList();
        continue;
      }

      if (line.startsWith('Dialogue:')) {
        final dialogueStr = line.substring('Dialogue:'.length).trim();
        final cue = _parseDialogueLine(
          dialogueStr,
          formatFields,
          indexCounter,
          stylePrimaryColors,
          styleAlignments,
        );
        if (cue != null) {
          cues.add(cue);
          indexCounter++;
        }
      }
    }

    cues.sort((a, b) => a.startMs.compareTo(b.startMs));
    return cues;
  }

  static UnifiedSubtitleCue? _parseDialogueLine(
    String dialogueStr,
    List<String> formatFields,
    int index,
    Map<String, String> stylePrimaryColors,
    Map<String, int> styleAlignments,
  ) {
    final fields = formatFields.isNotEmpty
        ? formatFields
        : [
            'layer',
            'start',
            'end',
            'style',
            'name',
            'marginl',
            'marginr',
            'marginv',
            'effect',
            'text'
          ];

    final textIndex = fields.indexOf('text');
    final startIndex = fields.indexOf('start');
    final endIndex = fields.indexOf('end');
    final nameIndex = fields.indexOf('name');
    final styleIndex = fields.indexOf('style');

    if (textIndex == -1 || startIndex == -1 || endIndex == -1) return null;

    final parts = _splitWithLimit(dialogueStr, fields.length);
    if (parts.length <= textIndex) return null;

    final startMs = _parseAssTimestamp(parts[startIndex].trim());
    final endMs = _parseAssTimestamp(parts[endIndex].trim());
    final styleName = styleIndex != -1 ? parts[styleIndex].trim() : 'default';
    final speaker = nameIndex != -1 && parts[nameIndex].trim().isNotEmpty
        ? parts[nameIndex].trim()
        : null;

    final rawText = parts[textIndex].trim();
    if (rawText.isEmpty) return null;

    // Extract inline alignment override {\anX}
    int? alignment = styleAlignments[styleName.toLowerCase()];
    final alignMatch = RegExp(r'\{\\an([1-9])\}').firstMatch(rawText);
    if (alignMatch != null) {
      alignment = int.tryParse(alignMatch.group(1)!);
    }

    final styleColorHex = stylePrimaryColors[styleName.toLowerCase()];

    // Clean text while preserving raw formatting for rich overlay rendering
    final cleanText = rawText
        .replaceAll(r'\N', '\n')
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\h', ' ')
        .replaceAll(RegExp(r'\{[^}]*\}'), '')
        .trim();

    if (cleanText.isEmpty) return null;

    return UnifiedSubtitleCue(
      id: 'ass_$index',
      index: index,
      startMs: startMs,
      endMs: endMs,
      text: cleanText,
      speakerName: speaker,
      styleKey: styleName,
      styleColorHex: styleColorHex,
      alignment: alignment,
      rawFormatting: rawText != cleanText ? rawText : null,
      isSfxOrMusic: BidiAndLineBalancer.isSfxOrMusicCue(cleanText),
    );
  }

  static List<String> _splitWithLimit(String input, int limit) {
    final result = <String>[];
    int start = 0;
    for (int i = 0; i < limit - 1; i++) {
      final commaIndex = input.indexOf(',', start);
      if (commaIndex == -1) break;
      result.add(input.substring(start, commaIndex));
      start = commaIndex + 1;
    }
    result.add(input.substring(start));
    return result;
  }

  static int _parseAssTimestamp(String timestamp) {
    final match =
        RegExp(r'(\d+):(\d{2}):(\d{2})[.](\d{2,3})').firstMatch(timestamp);
    if (match == null) return 0;

    final hours = int.parse(match.group(1)!);
    final minutes = int.parse(match.group(2)!);
    final seconds = int.parse(match.group(3)!);
    final fractionStr = match.group(4)!;

    final int ms;
    if (fractionStr.length == 2) {
      ms = int.parse(fractionStr) * 10;
    } else {
      ms = int.parse(fractionStr.padRight(3, '0').substring(0, 3));
    }

    return (hours * 3600000) + (minutes * 60000) + (seconds * 1000) + ms;
  }
}
