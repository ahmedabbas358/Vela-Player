import '../models/unified_subtitle_cue.dart';

/// Pure-Dart parser for XML Timed Text / TTML / DFXP / SMPTE-TT / IMSC1 subtitles.
class TtmlParser {
  static final RegExp _pTag = RegExp(
    r'<(?:\w+:)?p\b([^>]*)>([\s\S]*?)</(?:\w+:)?p>',
    caseSensitive: false,
  );
  static final RegExp _attrPattern = RegExp(
    r'(\w+(?::\w+)?)\s*=\s*"([^"]*)"|(\w+(?::\w+)?)\s*=\s*' "'" r"([^']*)'",
  );
  static final RegExp _brTag = RegExp(r'<(?:\w+:)?br\s*/?>', caseSensitive: false);
  static final RegExp _anyTag = RegExp(r'<[^>]+>');
  static final RegExp _numericEntity = RegExp(r'&#(x?[0-9a-fA-F]+);');

  static List<UnifiedSubtitleCue> parse(String content, {double frameRate = 25.0}) {
    final normalized = content.replaceFirst('\uFEFF', '');
    final cues = <UnifiedSubtitleCue>[];

    for (final m in _pTag.allMatches(normalized)) {
      final attrStr = m.group(1) ?? '';
      final body = m.group(2) ?? '';

      final attrs = <String, String>{};
      for (final am in _attrPattern.allMatches(attrStr)) {
        final key = (am.group(1) ?? am.group(3) ?? '').toLowerCase();
        final val = am.group(2) ?? am.group(4) ?? '';
        if (key.isNotEmpty) attrs[key] = val;
      }

      final beginMs = _parseTtmlTime(attrs['begin'], frameRate: frameRate);
      if (beginMs == null) continue;
      int? endMs = _parseTtmlTime(attrs['end'], frameRate: frameRate);
      if (endMs == null && attrs.containsKey('dur')) {
        final durMs = _parseTtmlTime(attrs['dur'], frameRate: frameRate);
        if (durMs != null) endMs = beginMs + durMs;
      }
      if (endMs == null || endMs <= beginMs) {
        endMs = beginMs + 3500;
      }

      final cleaned = _decodeXmlEntities(
        body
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

      if (cleaned.isEmpty) continue;

      final idx = cues.length + 1;
      final speaker = attrs['ttm:agent'] ?? attrs['agent'];
      cues.add(
        UnifiedSubtitleCue(
          id: 'ttml_$idx',
          index: idx,
          startMs: beginMs,
          endMs: endMs,
          text: cleaned,
          speakerName: speaker != null && speaker.isNotEmpty ? speaker : null,
          isSfxOrMusic: cleaned.startsWith('[') && cleaned.endsWith(']'),
        ),
      );
    }

    cues.sort((a, b) => a.startMs.compareTo(b.startMs));
    return cues;
  }

  static int? _parseTtmlTime(String? raw, {double frameRate = 25.0}) {
    if (raw == null) return null;
    final s = raw.trim();
    if (s.isEmpty) return null;

    // Offset times: 12.5s, 12500ms, 1.5m, 1h, 1000t
    final offset = RegExp(r'^(\d+(?:\.\d+)?)(ms|h|m|s|t)$', caseSensitive: false).firstMatch(s);
    if (offset != null) {
      final value = double.tryParse(offset.group(1)!);
      if (value == null) return null;
      return switch (offset.group(2)!.toLowerCase()) {
        'ms' => value.round(),
        's' => (value * 1000).round(),
        'm' => (value * 60000).round(),
        'h' => (value * 3600000).round(),
        't' => (value / 10000.0).round(), // default 10^7 ticks/s
        _ => null,
      };
    }

    // Clock time: hh:mm:ss.mmm or hh:mm:ss:ff
    final clock = RegExp(r'^(\d{1,2}):(\d{2}):(\d{2})(?:([.:])(\d+))?$').firstMatch(s);
    if (clock != null) {
      final h = int.parse(clock.group(1)!);
      final m = int.parse(clock.group(2)!);
      final sec = int.parse(clock.group(3)!);
      int extraMs = 0;
      final sep = clock.group(4);
      final tail = clock.group(5);
      if (tail != null && tail.isNotEmpty) {
        if (sep == '.') {
          extraMs = int.parse(tail.padRight(3, '0').substring(0, 3));
        } else {
          final frames = int.parse(tail);
          extraMs = ((frames / frameRate) * 1000.0).round();
        }
      }
      return h * 3600000 + m * 60000 + sec * 1000 + extraMs;
    }

    return null;
  }

  static String _decodeXmlEntities(String input) {
    var out = input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&nbsp;', ' ');
    out = out.replaceAllMapped(_numericEntity, (m) {
      final token = m.group(1)!;
      final code = token.startsWith('x') || token.startsWith('X')
          ? int.tryParse(token.substring(1), radix: 16)
          : int.tryParse(token);
      if (code == null || code <= 0 || code > 0x10FFFF) return '';
      return String.fromCharCode(code);
    });
    return out;
  }
}
